// SPDX-License-Identifier: MIT

import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        Image("Logo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                            .shadow(color: Theme.glow.opacity(0.35), radius: 24)
                            .accessibilityHidden(true)
                        Text(verbatim: "Warren").font(.largeTitle.bold())
                        Text("Version \(AboutInfo.version)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)

                Section {
                    Text(AboutInfo.name)
                    Text(AboutInfo.purpose)
                    Text(AboutInfo.promise)
                }
                .listRowBackground(Theme.card)

                Section {
                    Link(destination: URL(string: AboutInfo.sourceURL)!) {
                        Label("Source Code on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: URL(string: AboutInfo.licenseURL)!) {
                        Label("MIT License", systemImage: "doc.text")
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AboutInfo.credits)
                        Text(AboutInfo.trademark)
                    }
                }
                .listRowBackground(Theme.card)
            }
            .tint(Theme.accent)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
