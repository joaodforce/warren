// SPDX-License-Identifier: MIT

import SwiftUI

@main
struct WarrenApp: App {
    @StateObject private var store = TunnelStore()
    @StateObject private var tvSetup = TVSetupReceiver()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TunnelListView()
                .environmentObject(store)
                .environmentObject(tvSetup)
                .onAppear { tvSetup.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { tvSetup.start() }
                }
                .sheet(item: $tvSetup.session) { session in
                    TVSetupView(session: session, close: { tvSetup.end() })
                        .environmentObject(store)
                }
                #if DEBUG
                .task { await DebugTestHook.run(store: store) }
                .preferredColorScheme(ProcessInfo.processInfo.environment["WARREN_TEST_STYLE"] == "light" ? .light : nil)
                #endif
        }
    }
}
