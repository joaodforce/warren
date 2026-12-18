// SPDX-License-Identifier: MIT

import SwiftUI

@main
struct WarrenApp: App {
    @StateObject private var store = TunnelStore()
    @StateObject private var commands = AppCommands()

    var body: some Scene {
        Window(Text(verbatim: "Warren"), id: "main") {
            MainView()
                .environmentObject(store)
                .environmentObject(commands)
                .frame(minWidth: 720, minHeight: 520)
                #if DEBUG
                .task {
                    if ProcessInfo.processInfo.environment["WARREN_TEST_STYLE"] == "light" { NSApp.appearance = NSAppearance(named: .aqua) }
                    if DemoTunnels.isOn { NSApp.activate() } // Screenshots need the window in front.
                    await DebugTestHook.run(store: store)
                }
                #endif
        }
        .defaultSize(width: 860, height: 640)
        .commands {
            CommandGroup(replacing: .appInfo) {
                OpenMainButton("About Warren") { commands.isShowingAbout = true }
            }
            CommandGroup(replacing: .newItem) {
                OpenMainButton("Add Tunnel…") { commands.addMode = .paste }
                    .keyboardShortcut("n")
                OpenMainButton("Import File or QR Code Image…") { commands.isImportingFile = true }
                    .keyboardShortcut("o")
            }
        }

        MenuBarExtra {
            MenuBarPanel()
                .environmentObject(store)
                .environmentObject(commands)
        } label: {
            Image(nsImage: store.tunnels.contains { $0.isConnected } ? MenuBarIcon.on : MenuBarIcon.off)
                .accessibilityLabel(Text(verbatim: "Warren"))
        }
        .menuBarExtraStyle(.window)
    }
}

/// What the menus ask the main window to show.
@MainActor
final class AppCommands: ObservableObject {
    @Published var addMode: AddTunnelView.Source?
    @Published var isImportingFile = false
    @Published var isShowingAbout = false
}

/// A menu item that needs the main window, which may be closed.
private struct OpenMainButton: View {
    let title: LocalizedStringKey
    let action: () -> Void
    @Environment(\.openWindow) private var openWindow

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(title) {
            openWindow(id: "main")
            action()
        }
    }
}
