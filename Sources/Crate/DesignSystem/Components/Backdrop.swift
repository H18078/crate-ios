// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The quiet drafting-paper field behind every crate screen. It is one
/// surface with a dotted grid and no ambient motion, so text stays readable.
struct Backdrop: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.color.background
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let spacing: CGFloat = 26
                let radius: CGFloat = 1.15
                var y = spacing / 2
                while y < size.height + spacing {
                    var x = spacing / 2
                    while x < size.width + spacing {
                        let rect = CGRect(x: x - radius, y: y - radius,
                                          width: radius * 2, height: radius * 2)
                        context.fill(Path(ellipseIn: rect),
                                     with: .color(theme.color.textTertiary.opacity(0.20)))
                        x += spacing
                    }
                    y += spacing
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// Places the shared backdrop behind a screen's content.
    func backdrop() -> some View {
        background { Backdrop() }
    }
}
