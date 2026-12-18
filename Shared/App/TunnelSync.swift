// SPDX-License-Identifier: MIT

import CloudKit
import Foundation
import os

/// Keeps Warren's tunnels in step with the user's iCloud private database, using
/// CKSyncEngine. Each tunnel is one `Tunnel` record in the `Tunnels` zone. The
/// record name is the tunnel's Warren ID, and the wg-quick config is stored in
/// `encryptedValues`, so it is end-to-end encrypted when the account allows.
///
/// Status: on real devices, adds and deletes have synced both ways between an
/// iPhone and an Apple TV. Offline changes and conflicts are untested.
final class TunnelSync: CKSyncEngineDelegate, @unchecked Sendable {
    static let zoneID = CKRecordZone.ID(zoneName: "Tunnels")
    static let recordType = "Tunnel"

    private enum Field {
        static let name = "name"
        static let config = "config"
    }

    private let log = Logger(subsystem: "dev.joaodforce.warren", category: "sync")
    private let container: CKContainer
    private let defaults: UserDefaults
    private let stateKey = "WarrenSyncEngineState"
    private let systemFieldsKey = "WarrenSyncSystemFields"
    private let isFirstRun: Bool
    private weak var store: TunnelStore?
    private var engine: CKSyncEngine!

    /// The last-known server fields of each record, so saves don't conflict.
    private var systemFields: [String: Data] {
        get { defaults.dictionary(forKey: systemFieldsKey) as? [String: Data] ?? [:] }
        set { defaults.set(newValue, forKey: systemFieldsKey) }
    }

    @MainActor
    init(store: TunnelStore) {
        self.store = store
        container = CKContainer(identifier: Bundle.main.warrenICloudContainer)
        // tvOS apps can't count on files outside the caches folder, so the sync
        // state lives in the App Group's user defaults on both platforms.
        defaults = UserDefaults(suiteName: Bundle.main.warrenAppGroup) ?? .standard

        let savedState = defaults.data(forKey: stateKey)
            .flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        isFirstRun = savedState == nil

        let configuration = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: savedState,
            delegate: self
        )
        engine = CKSyncEngine(configuration)
        if isFirstRun {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
        }

        Task { await refreshAccountStatus() }
    }

    // MARK: - Called by the store

    /// After the first launch with sync, upload the tunnels that were already on this device.
    func uploadAllIfFirstRun(ids: [UUID]) {
        guard isFirstRun else { return }
        engine.state.add(pendingRecordZoneChanges: ids.map { .saveRecord(Self.recordID(for: $0)) })
    }

    func tunnelSaved(_ id: UUID) {
        engine.state.add(pendingRecordZoneChanges: [.saveRecord(Self.recordID(for: id))])
    }

    func tunnelDeleted(_ id: UUID) {
        engine.state.add(pendingRecordZoneChanges: [.deleteRecord(Self.recordID(for: id))])
    }

    static func recordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    // MARK: - CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            if let data = try? JSONEncoder().encode(update.stateSerialization) {
                defaults.set(data, forKey: stateKey)
            }

        case .accountChange(let change):
            await handleAccountChange(change, syncEngine: syncEngine)

        case .fetchedDatabaseChanges(let changes):
            // If the zone was deleted (for example the user reset iCloud data),
            // keep the local tunnels and upload them again into a new zone.
            if changes.deletions.contains(where: { $0.zoneID == Self.zoneID }) {
                systemFields = [:]
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
                await queueAllLocalTunnels(syncEngine: syncEngine)
            }

        case .fetchedRecordZoneChanges(let changes):
            for modification in changes.modifications {
                await applyFetched(modification.record)
            }
            for deletion in changes.deletions {
                remember(nil, for: deletion.recordID)
                // A tunnel that's waiting to upload was changed here since, for example by turning
                // its sync off and on again. The deletion is older news, so the upload wins.
                if syncEngine.state.pendingRecordZoneChanges.contains(.saveRecord(deletion.recordID)) {
                    log.notice("Ignoring the deletion of a tunnel that's waiting to upload")
                    continue
                }
                if let id = UUID(uuidString: deletion.recordID.recordName) {
                    await store?.applyRemoteDeletion(id: id)
                }
            }

        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords {
                remember(record, for: record.recordID)
            }
            for deletedID in sent.deletedRecordIDs {
                remember(nil, for: deletedID)
            }
            for failure in sent.failedRecordSaves {
                handleFailedSave(failure, syncEngine: syncEngine)
            }

        case .sentDatabaseChanges, .willFetchChanges, .willFetchRecordZoneChanges,
             .didFetchRecordZoneChanges, .didFetchChanges, .willSendChanges, .didSendChanges:
            break

        @unknown default:
            log.info("Unknown sync event: \(String(describing: event), privacy: .public)")
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        guard !pending.isEmpty else { return nil }

        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { [weak self] recordID in
            guard let self,
                  let id = UUID(uuidString: recordID.recordName),
                  let snapshot = await self.store?.snapshot(of: id) else {
                // The tunnel is gone locally, so there's nothing to save.
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
                return nil
            }
            let record = self.cachedRecord(for: recordID) ?? CKRecord(recordType: Self.recordType, recordID: recordID)
            record[Field.name] = snapshot.name
            record.encryptedValues[Field.config] = snapshot.wgQuickConfig
            return record
        }
    }

    // MARK: - Helpers

    private func applyFetched(_ record: CKRecord) async {
        guard record.recordType == Self.recordType,
              let id = UUID(uuidString: record.recordID.recordName),
              let name = record[Field.name] as? String,
              let config = record.encryptedValues[Field.config] as? String else {
            log.error("Skipping an unreadable tunnel record \(record.recordID.recordName, privacy: .public)")
            return
        }
        remember(record, for: record.recordID)
        await store?.applyRemote(id: id, name: name, wgQuickConfig: config)
    }

    private func handleFailedSave(_ failure: CKSyncEngine.Event.SentRecordZoneChanges.FailedRecordSave, syncEngine: CKSyncEngine) {
        let recordID = failure.record.recordID
        switch failure.error.code {
        case .serverRecordChanged:
            // Someone else saved first. Take their server fields and save ours on top:
            // the last edit wins, which is fine for tunnel profiles.
            if let serverRecord = failure.error.serverRecord {
                remember(serverRecord, for: recordID)
            }
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .zoneNotFound:
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            remember(nil, for: recordID)
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .unknownItem:
            // The record was deleted on the server: save it again as a new record.
            remember(nil, for: recordID)
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .networkFailure, .networkUnavailable, .serviceUnavailable, .requestRateLimited, .zoneBusy, .notAuthenticated, .operationCancelled:
            // CKSyncEngine retries these by itself.
            break

        default:
            log.error("Couldn't save tunnel \(recordID.recordName, privacy: .public): \(failure.error.localizedDescription, privacy: .public)")
        }
    }

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange, syncEngine: CKSyncEngine) async {
        switch change.changeType {
        case .signIn:
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            await queueAllLocalTunnels(syncEngine: syncEngine)
        case .signOut, .switchAccounts:
            // Keep the tunnels on this device, but forget the old account's records.
            systemFields = [:]
        @unknown default:
            break
        }
        await refreshAccountStatus()
    }

    private func queueAllLocalTunnels(syncEngine: CKSyncEngine) async {
        let ids = await store?.tunnels.map(\.id) ?? []
        syncEngine.state.add(pendingRecordZoneChanges: ids.map { .saveRecord(Self.recordID(for: $0)) })
    }

    private func refreshAccountStatus() async {
        let status: String
        switch try? await container.accountStatus() {
        case .available: status = String(localized: "Syncing with iCloud")
        case .noAccount: status = String(localized: "Sign in to iCloud to sync tunnels")
        case .restricted, .temporarilyUnavailable: status = String(localized: "iCloud is unavailable right now")
        default: status = String(localized: "iCloud sync is off")
        }
        await store?.setICloudStatus(status)
    }

    private func cachedRecord(for recordID: CKRecord.ID) -> CKRecord? {
        guard let data = systemFields[recordID.recordName],
              let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }

    private func remember(_ record: CKRecord?, for recordID: CKRecord.ID) {
        var fields = systemFields
        if let record {
            let coder = NSKeyedArchiver(requiringSecureCoding: true)
            record.encodeSystemFields(with: coder)
            coder.finishEncoding()
            fields[recordID.recordName] = coder.encodedData
        } else {
            fields.removeValue(forKey: recordID.recordName)
        }
        systemFields = fields
    }
}
