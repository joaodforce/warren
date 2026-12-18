// SPDX-License-Identifier: MIT

import Foundation
import Network
import os

/// A tiny web server for adding a tunnel from a browser on the same network.
///
/// It only runs while the web setup screen is open, serves one page, and accepts one
/// kind of request: a tunnel encrypted with the code on the TV (see `SetupCode`).
@MainActor
final class WebSetupServer: ObservableObject {
    enum State: Equatable {
        case starting
        case ready(address: String)
        case timedOut
        case failed(String)
    }

    @Published private(set) var state: State = .starting
    @Published private(set) var code = SetupCode()

    /// Saves a tunnel the page sent. Throws an error to show on the page.
    var onTunnel: ((_ name: String, _ config: String, _ syncs: Bool) async throws -> Void)?

    private static let idleLimit: Duration = .seconds(10 * 60)
    private static let maximumRequestSize = 128 * 1024
    private static let maximumConnections = 16

    private let log = Logger(subsystem: "dev.joaodforce.warren", category: "web-setup")
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var idleTimer: Task<Void, Never>?
    private var isSaving = false

    /// The address with the code after the #, for the QR code. Browsers keep that part to themselves.
    var link: String? {
        guard case .ready(let address) = state else { return nil }
        return "\(address)/#\(code.display)"
    }

    /// True when the app went to the background with the page open.
    private(set) var wasInterrupted = false

    func interrupt() {
        guard listener != nil else { return }
        stop()
        wasInterrupted = true
    }

    func start() {
        stop()
        wasInterrupted = false
        state = .starting
        code = SetupCode()
        listen(on: 8080)
        idleTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.idleLimit)
            guard !Task.isCancelled, let self else { return }
            self.stop()
            self.state = .timedOut
        }
    }

    func stop() {
        idleTimer?.cancel()
        idleTimer = nil
        listener?.cancel()
        listener = nil
        connections.values.forEach { $0.cancel() }
        connections = [:]
    }

    private func listen(on port: NWEndpoint.Port) {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters, on: port)
            self.listener = listener
            listener.stateUpdateHandler = { [weak self, weak listener] newState in
                Task { @MainActor in
                    guard let self, let listener, self.listener === listener else { return }
                    self.listenerChanged(newState, port: port)
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in self?.accept(connection) }
            }
            listener.start(queue: .main)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func listenerChanged(_ newState: NWListener.State, port: NWEndpoint.Port) {
        switch newState {
        case .ready:
            guard let ip = Self.localIPv4Address(), let port = listener?.port else {
                stop()
                state = .failed(String(localized: "This Apple TV isn't connected to a local network."))
                return
            }
            state = .ready(address: "http://\(ip):\(port.rawValue)")
        case .failed(let error), .waiting(let error):
            listener?.cancel()
            listener = nil
            if port != .any {
                listen(on: .any) // 8080 is taken: let the system pick a port.
            } else {
                state = .failed(error.localizedDescription)
            }
        default:
            break
        }
    }

    // MARK: - Requests

    private func accept(_ connection: NWConnection) {
        guard listener != nil, connections.count < Self.maximumConnections else {
            connection.cancel()
            return
        }
        let id = ObjectIdentifier(connection)
        connections[id] = connection
        connection.stateUpdateHandler = { [weak self] newState in
            switch newState {
            case .failed, .cancelled:
                Task { @MainActor in self?.connections[id] = nil }
            default:
                break
            }
        }
        connection.start(queue: .main)
        Task { [weak self, weak connection] in
            // Don't let a silent client hold a connection open. Saving can wait on the VPN prompt.
            try? await Task.sleep(for: .seconds(20))
            guard let self, let connection, self.receiving.contains(id) else { return }
            connection.cancel()
            self.receiving.remove(id)
        }
        receiving.insert(id)
        receive(on: connection, buffer: Data())
    }

    private var receiving: Set<ObjectIdentifier> = []

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self else { return }
                let buffer = buffer + (data ?? Data())
                switch HTTPRequest.parse(buffer, maximumSize: Self.maximumRequestSize) {
                case .complete(let request):
                    self.receiving.remove(ObjectIdentifier(connection))
                    await self.respond(to: request, on: connection)
                case .invalid:
                    self.receiving.remove(ObjectIdentifier(connection))
                    self.send(status: "400 Bad Request", type: "text/plain", body: Data("Bad request".utf8), on: connection)
                case .incomplete:
                    if isComplete || error != nil {
                        self.receiving.remove(ObjectIdentifier(connection))
                        connection.cancel()
                    } else {
                        self.receive(on: connection, buffer: buffer)
                    }
                }
            }
        }
    }

    private func respond(to request: HTTPRequest, on connection: NWConnection) async {
        switch (request.method, request.path) {
        case ("GET", "/"):
            guard let url = Bundle.main.url(forResource: "setup", withExtension: "html"), let page = try? Data(contentsOf: url) else {
                send(status: "500 Internal Server Error", type: "text/plain", body: Data("Missing page".utf8), on: connection)
                return
            }
            send(status: "200 OK", type: "text/html; charset=utf-8", body: page, on: connection)

        case ("POST", "/tunnel"):
            let (ok, code, message) = await addTunnel(from: request.body)
            // The page shows the code in the browser's language, and falls back to the message.
            let body = (try? JSONSerialization.data(withJSONObject: ["ok": ok, "code": code, "message": message])) ?? Data()
            send(status: ok ? "200 OK" : "422 Unprocessable Content", type: "application/json", body: body, on: connection)

        default:
            send(status: "404 Not Found", type: "text/plain", body: Data("Not found".utf8), on: connection)
        }
    }

    private func addTunnel(from body: Data) async -> (ok: Bool, code: String, message: String) {
        guard let sealed = Data(base64Encoded: body), let message = try? code.open(sealed) else {
            log.info("Rejected a tunnel that wasn't encrypted with the current code")
            return (false, "wrongCode", String(localized: "That code doesn't match the one on the TV."))
        }
        guard !isSaving, let onTunnel else { return (false, "busy", String(localized: "The TV is busy. Try again in a moment.")) }
        isSaving = true
        defer { isSaving = false }
        do {
            try await onTunnel(message.name, message.config, message.syncs ?? true)
            return (true, "added", String(localized: "Done! The tunnel is on your Apple TV."))
        } catch {
            let code: String
            switch error as? AddTunnelError {
            case .missingName: code = "missingName"
            case .duplicateName: code = "duplicateName"
            case .invalidConfig: code = "invalidConfig"
            case nil: code = "other"
            }
            return (false, code, error.localizedDescription)
        }
    }

    private func send(status: String, type: String, body: Data, on connection: NWConnection) {
        let head = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(type)",
            "Content-Length: \(body.count)",
            "Connection: close",
            "Cache-Control: no-store",
            "Referrer-Policy: no-referrer",
            "X-Content-Type-Options: nosniff",
            "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'",
        ].joined(separator: "\r\n") + "\r\n\r\n"
        connection.send(content: Data(head.utf8) + body, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
            // Give the last bytes time to leave before closing.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { connection.cancel() }
        })
    }

    /// The Wi-Fi or Ethernet address, never a VPN tunnel's.
    static func localIPv4Address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [String: String] = [:]
        for pointer in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let entry = pointer?.pointee, let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en"), entry.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(cString: host)
            if !ip.hasPrefix("169.254.") { found[name] = ip }
        }
        return found.min { $0.key < $1.key }?.value
    }
}

/// Just enough HTTP for one page and one form.
struct HTTPRequest {
    enum ParseResult {
        case complete(HTTPRequest)
        case incomplete
        case invalid
    }

    let method: String
    let path: String
    let body: Data

    static func parse(_ data: Data, maximumSize: Int) -> ParseResult {
        guard data.count <= maximumSize else { return .invalid }
        guard let headEnd = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > 16 * 1024 ? .invalid : .incomplete
        }
        guard let head = String(data: data[data.startIndex..<headEnd.lowerBound], encoding: .utf8) else { return .invalid }
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ")
        guard requestLine.count == 3, requestLine[2].hasPrefix("HTTP/1.") else { return .invalid }

        var length = 0
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return .invalid }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            switch line[..<colon].lowercased() {
            case "content-length":
                guard let number = Int(value), number >= 0, number <= maximumSize else { return .invalid }
                length = number
            case "transfer-encoding":
                return .invalid // Browsers send the form with a length.
            default:
                break
            }
        }
        let body = data[headEnd.upperBound...]
        guard body.count >= length else { return .incomplete }
        let path = requestLine[1].split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"
        return .complete(HTTPRequest(method: String(requestLine[0]), path: path, body: Data(body.prefix(length))))
    }
}
