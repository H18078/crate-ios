// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

enum Elevation: Equatable {
    case e1, e2, e3

    var shadow: (radius: CGFloat, y: CGFloat) {
        switch self {
        case .e1: (10, 4)
        case .e2: (18, 9)
        case .e3: (28, 16)
        }
    }

    var borderOpacity: Double {
        switch self {
        case .e1: 0.5
        case .e2, .e3: 0.72
        }
    }
}

private struct SurfaceModifier: ViewModifier {
    @Environment(\.theme) private var theme
    let level: Elevation
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(level == .e1 ? theme.color.surface : theme.color.surfaceElevated, in: shape)
            .overlay {
                shape.strokeBorder(theme.color.separator.opacity(level.borderOpacity), lineWidth: 1)
            }
            .shadow(color: theme.color.shadow,
                    radius: level.shadow.radius,
                    x: 0,
                    y: level.shadow.y)
    }
}

private struct CardModifier: ViewModifier {
    @Environment(\.theme) private var theme
    let level: Elevation
    let radius: CGFloat?
    let padding: CGFloat?

    func body(content: Content) -> some View {
        content
            .padding(padding ?? theme.space.lg)
            .surface(level, radius: radius ?? theme.radius.lg)
    }
}

private struct GlassCircleModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.glassSurface(.circle, interactive: true, style: theme.glassStyle)
    }
}

extension View {
    /// A card-like surface with no content padding.
    func surface(_ level: Elevation = .e1, radius: CGFloat) -> some View {
        modifier(SurfaceModifier(level: level, radius: radius))
    }

    /// A padded surface for cards and grouped settings sections.
    func card(_ level: Elevation = .e1,
                   radius: CGFloat? = nil,
                   padding: CGFloat? = nil) -> some View {
        modifier(CardModifier(level: level,
                                   radius: radius,
                                   padding: padding))
    }

    /// The floating glass circle used by toolbar and card icon controls.
    func glassCircle() -> some View {
        modifier(GlassCircleModifier())
    }
}

/// A titled group of controls with optional supporting copy, in the same
/// shape everywhere so settings, install and JIT pages read as one system.
struct SectionCard<Content: View>: View {
    @Environment(\.theme) private var theme
    private let title: String?
    private let systemImage: String?
    private let footer: String?
    private let content: () -> Content

    init(_ title: String? = nil,
         systemImage: String? = nil,
         footer: String? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.footer = footer
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.space.sm) {
            if let title {
                HStack(spacing: theme.space.xs) {
                    if let systemImage {
                        Image(systemName: systemImage)
                    }
                    Text(title.uppercased())
                        .tracking(0.7)
                }
                .font(theme.type.eyebrow)
                .foregroundStyle(theme.color.textSecondary)
                .padding(.horizontal, theme.space.xs)
                .accessibilityAddTraits(.isHeader)
            }

            VStack(alignment: .leading, spacing: theme.space.md) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(theme.space.lg)
            .surface(.e1, radius: theme.radius.lg)

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(theme.type.footnote)
                    .foregroundStyle(theme.color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, theme.space.xs)
            }
        }
    }
}

/// The one-point rule used inside cards and lists.
struct Hairline: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.color.separator.opacity(0.8))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
