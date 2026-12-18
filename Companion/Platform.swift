// SPDX-License-Identifier: MIT

import SwiftUI

/// Small differences between the iPhone and Mac versions of the shared screens.
extension View {
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Gives a sheet a sensible size on the Mac, where it has none of its own.
    @ViewBuilder func sheetSize(width: CGFloat, height: CGFloat) -> some View {
        #if os(macOS)
        frame(width: width, height: height)
        #else
        self
        #endif
    }
}

/// A soft light behind the logo or status. It fades to nothing inside its own frame,
/// so a list row can't cut it off the way it cuts off a shadow.
struct Glow: ViewModifier {
    let size: CGFloat
    var isOn = true

    func body(content: Content) -> some View {
        content
            .frame(width: size * 2, height: size * 1.8)
            .background {
                RadialGradient(
                    stops: [
                        .init(color: Theme.glow.opacity(0.55), location: 0.35),
                        .init(color: Theme.glow.opacity(0.18), location: 0.65),
                        .init(color: Theme.glow.opacity(0), location: 1),
                    ],
                    center: .center, startRadius: 0, endRadius: size * 0.9
                )
                .opacity(isOn ? 1 : 0)
            }
    }
}
