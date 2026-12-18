// SPDX-License-Identifier: MIT

import SwiftUI

/// Warren's privacy promises in short, with a link to the full policy.
struct PrivacyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(PrivacyInfo.points) { point in
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: point.symbol)
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 36)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(point.title).font(.headline)
                            Text(point.text).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Link(destination: URL(string: PrivacyInfo.policyURL)!) {
                    Label("Read the Privacy Policy", systemImage: "doc.text")
                }
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .tint(Theme.accent)
        .background(Theme.background)
        .navigationTitle("Your Privacy")
    }
}

extension View {
    /// Opens the privacy screen once, the first time Warren runs on this device.
    func privacyOnFirstLaunch() -> some View { modifier(PrivacyOnFirstLaunch()) }
}

private struct PrivacyOnFirstLaunch: ViewModifier {
    @AppStorage(PrivacyInfo.seenKey) private var hasSeenPrivacy = false
    @State private var isPreviewing = false

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { isPreviewing || (!hasSeenPrivacy && PrivacyInfo.opensOnFirstLaunch) }, set: { if !$0 { close() } })) {
                NavigationStack {
                    PrivacyView()
                        .safeAreaInset(edge: .bottom) {
                            Button(action: close) {
                                Text("Continue")
                                    .font(.headline)
                                    .foregroundStyle(Theme.onGlow)
                                    .frame(maxWidth: 400, minHeight: 50)
                                    .background(Theme.glow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut(.defaultAction)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                        }
                }
                .sheetSize(width: 480, height: 560)
            }
            #if DEBUG
            .onAppear { isPreviewing = ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] == "privacy" }
            #endif
    }

    private func close() {
        hasSeenPrivacy = true
        isPreviewing = false
    }
}
