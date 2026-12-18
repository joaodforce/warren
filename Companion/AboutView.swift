// SPDX-License-Identifier: MIT

import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 4) {
                        Image("Logo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                            .accessibilityHidden(true)
                            .modifier(Glow(size: 112))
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
                    NavigationLink {
                        PrivacyView()
                    } label: {
                        Label("Your Privacy", systemImage: "hand.raised")
                    }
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
                        Text("For feedback or bug reports, email [support@joaodforce.com](mailto:support@joaodforce.com).")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .listRowBackground(Theme.card)
            }
            .formStyle(.grouped)
            .tint(Theme.accent)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("About")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .sheetSize(width: 480, height: 640)
    }
}
