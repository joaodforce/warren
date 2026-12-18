// SPDX-License-Identifier: MIT

import SwiftUI

@main
struct WarrenApp: App {
    @StateObject private var store = TunnelStore()

    var body: some Scene {
        WindowGroup {
            TunnelListView()
                .environmentObject(store)
        }
    }
}
