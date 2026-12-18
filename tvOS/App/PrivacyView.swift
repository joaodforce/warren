// SPDX-License-Identifier: MIT

import SwiftUI

/// Warren's privacy promises in short, with a QR code for the full policy.
struct PrivacyView: View {
    let buttonTitle: LocalizedStringKey
    let close: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 100) {
            VStack(alignment: .leading, spacing: 36) {
                Text("Your Privacy").font(.title2.bold())
                ForEach(PrivacyInfo.points) { point in
                    HStack(alignment: .top, spacing: 32) {
                        Image(systemName: point.symbol)
                            .font(.title3)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 64)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(point.title).font(.headline)
                            Text(point.text).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Button(buttonTitle, action: close)
            }
            .font(.callout)
            .frame(maxWidth: 980, alignment: .leading)
            LabeledQRCode(content: PrivacyInfo.policyURL, note: "Scan to read the privacy policy.")
                .frame(width: 520)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Theme.background }
        .preferredColorScheme(.dark)
    }
}
