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
                .task { await DebugTestHook.run(store: store) }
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
            MenuBarContent().environmentObject(store)
        } label: {
            Image(systemName: store.tunnels.contains { $0.status == .connected } ? "lock.shield.fill" : "lock.shield")
                .accessibilityLabel(Text(verbatim: "Warren"))
        }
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

private struct MenuBarContent: View {
    @EnvironmentObject private var store: TunnelStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ForEach(store.tunnels) { tunnel in
            Toggle(tunnel.name, isOn: Binding(
                get: { tunnel.status.isActive },
                set: { _ in Task { await store.toggle(tunnel) } }
            ))
        }
        if store.tunnels.isEmpty { Text("No Tunnels") }
        Divider()
        Button("Open Warren") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Button("Quit Warren") { NSApp.terminate(nil) }
    }
}
