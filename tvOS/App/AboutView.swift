// SPDX-License-Identifier: MIT

import SwiftUI

struct AboutView: View {
    let close: () -> Void
    @State private var isShowingPrivacy = false

    var body: some View {
        HStack(alignment: .center, spacing: 100) {
            VStack(alignment: .leading, spacing: 32) {
                HStack(spacing: 32) {
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "Warren").font(.title2.bold())
                        Text("Version \(AboutInfo.version)").foregroundStyle(.secondary)
                    }
                }
                Text(AboutInfo.name)
                Text(AboutInfo.purpose)
                Text(AboutInfo.promise)
                Text(AboutInfo.credits).font(.caption2).foregroundStyle(.secondary)
                Text(AboutInfo.trademark).font(.caption2).foregroundStyle(.secondary)
                Text("For feedback or bug reports, email \(AboutInfo.supportEmail).").font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 24) {
                    Button("Done", action: close)
                    Button { isShowingPrivacy = true } label: { Label("Your Privacy", systemImage: "hand.raised") }
                }
            }
            .font(.callout)
            .frame(maxWidth: 980, alignment: .leading)
            LabeledQRCode(content: AboutInfo.sourceURL, note: "Scan to see the source code and license.")
                .frame(width: 520)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Theme.background }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $isShowingPrivacy) {
            PrivacyView(buttonTitle: "Done", close: { isShowingPrivacy = false })
        }
    }
}
