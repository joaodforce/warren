// SPDX-License-Identifier: MIT

import SwiftUI

@main
struct WarrenApp: App {
    @StateObject private var store = TunnelStore()

    var body: some Scene {
        WindowGroup {
            TunnelListView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                #if DEBUG
                .task { await DebugTestHook.run(store: store) }
                #endif
        }
    }
}
