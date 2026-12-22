// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

enum ButtonKind: Equatable {
    case primary
    case secondary
    case quiet
    case danger
}

/// The filled action button used for a screen's one primary action and for
/// secondary actions that still deserve a full-width target.
struct CapsuleButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: ButtonKind
    var fullWidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(theme.type.button)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 52)
            .padding(.horizontal, theme.space.lg)
            .background(background, in: Capsule(style: .continuous))
            .overlay {
                if kind == .secondary {
                    Capsule(style: .continuous)
                        .strokeBorder(theme.color.separator.opacity(0.8), lineWidth: 1)
                }
            }
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.48)
            .animation(theme.motion.adapted(theme.motion.snappy, reduceMotion: reduceMotion),
                       value: configuration.isPressed)
    }

    private var background: Color {
        switch kind {
        case .primary: theme.color.accent
        case .secondary: theme.color.surfaceElevated
        case .quiet: theme.color.fill
        case .danger: theme.color.danger
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary, .danger: theme.color.accentOn
        case .secondary, .quiet: theme.color.textPrimary
        }
    }
}

/// A single-line section row whose value is read, not edited.
struct InfoRow: View {
    @Environment(\.theme) private var theme
    let label: String
    let value: String
    var systemImage: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.space.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textSecondary)
                    .frame(width: 22)
            }
            Text(label)
                .font(theme.type.body)
                .foregroundStyle(theme.color.textPrimary)
            Spacer(minLength: theme.space.md)
            Text(value)
                .font(theme.type.body.weight(.medium))
                .foregroundStyle(theme.color.textSecondary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

/// A labelled row with a trailing control, matching `InfoRow`'s rhythm.
struct ControlRow<Content: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    let systemImage: String?
    private let content: () -> Content

    init(_ title: String, systemImage: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        HStack(alignment: .center, spacing: theme.space.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textSecondary)
                    .frame(width: 22)
            }
            Text(title)
                .font(theme.type.body)
                .foregroundStyle(theme.color.textPrimary)
            Spacer(minLength: theme.space.sm)
            content()
        }
        .frame(minHeight: 44)
    }
}

/// A screen title block: a small tracked eyebrow, a display title and a
/// sentence of context. Headings are exposed as headings to VoiceOver.
struct ScreenHeader: View {
    @Environment(\.theme) private var theme
    let eyebrow: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: theme.space.sm) {
            Text(eyebrow.uppercased())
                .font(theme.type.eyebrow)
                .tracking(1.1)
                .foregroundStyle(theme.color.accent)
            Text(title)
                .font(theme.type.hero)
                .foregroundStyle(theme.color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum BadgeTone {
    case accent, success, warning, danger, neutral, info
}

/// A small status chip. The symbol and the words carry the meaning, so colour
/// is never the only signal.
struct Badge: View {
    @Environment(\.theme) private var theme
    let text: String
    var systemImage: String? = nil
    var tone: BadgeTone = .neutral

    var body: some View {
        HStack(spacing: theme.space.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(theme.type.caption.weight(.bold))
            }
            Text(text)
                .font(theme.type.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, theme.space.sm)
        .padding(.vertical, theme.space.xs)
        .background(tint.opacity(0.13), in: Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(tint.opacity(0.22), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var tint: Color {
        switch tone {
        case .accent: theme.color.accent
        case .success: theme.color.success
        case .warning: theme.color.warning
        case .danger: theme.color.danger
        case .neutral: theme.color.textSecondary
        case .info: theme.color.info
        }
    }
}

/// The circular glass control used for toolbar actions that have no title.
struct GlassButton: View {
    @Environment(\.theme) private var theme
    let systemImage: String
    let label: String
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(theme.type.headline)
                .foregroundStyle(theme.color.textPrimary)
                .frame(width: size, height: size)
                .glassCircle()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
