// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UIKit

/// crate's design tokens. Every colour, type size, spacing step and corner
/// radius in the app comes from here, so the whole interface follows the
/// light and dark appearance together.
struct Theme {
    let color = Colors()
    let type = Typography()
    let space = Spacing()
    let radius = Radius()
    let motion = Motion()

    static let standard = Theme()
}

// MARK: - Colour

/// A solid colour block in the crate palette. Text drawn on it uses `on`.
struct Tile: Sendable {
    let fill: Color
    let on: Color
}

struct Colors {
    let background: Color
    let surface: Color
    let surfaceElevated: Color
    let fill: Color

    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color
    let separator: Color

    let accent: Color
    let accentOn: Color
    let accentSoft: Color
    let secondary: Color
    let success: Color
    let warning: Color
    let danger: Color
    let info: Color
    let neutral: Color
    let statusOn: Color
    let shadow: Color
    let scrim: Color

    let tiles: [Tile]

    init() {
        background = Self.adaptive(0xF3EFE6, 0x12100D)
        surface = Self.adaptive(0xFCF9F2, 0x1C1915)
        surfaceElevated = Self.adaptive(0xFFFFFF, 0x27221D)
        fill = Self.adaptive(0xE8E1D4, 0x332E27)

        textPrimary = Self.adaptive(0x1C1915, 0xF8F3E9)
        textSecondary = Self.adaptive(0x5C554A, 0xC5BCAD)
        textTertiary = Self.adaptive(0x6B6255, 0x9B9182)
        separator = Self.adaptive(0xDDD5C7, 0x3B342C)

        accent = Self.adaptive(0xBC3F1C, 0xFF7650)
        accentOn = Self.adaptive(0xFFF9F3, 0x210B04)
        accentSoft = Self.adaptive(0xF2D5C7, 0x3B1F15)
        secondary = Self.adaptive(0x34549B, 0x8EA7FF)
        success = Self.adaptive(0x2B7549, 0x6FD69A)
        warning = Self.adaptive(0x946000, 0xF2B84B)
        danger = Self.adaptive(0xB3261B, 0xFF7B6F)
        info = Self.adaptive(0x2F5BB5, 0x8AACFF)
        neutral = Self.adaptive(0x6B6255, 0xA39785)
        statusOn = Self.adaptive(0xFFF9F3, 0x1A0A03)
        shadow = Color(uiColor: UIColor { traits in
            UIColor.black.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.45 : 0.10)
        })
        scrim = Color(uiColor: UIColor { traits in
            UIColor.black.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.55 : 0.28)
        })

        tiles = [
            Tile(fill: Self.adaptive(0xBC3F1C, 0xF16B45), on: Self.adaptive(0xFFF9F3, 0x1E0C05)),
            Tile(fill: Self.adaptive(0x34549B, 0x6B8BFF), on: Self.adaptive(0xF7F8FF, 0x0D183B)),
            Tile(fill: Self.adaptive(0x4F6B45, 0x8FB57A), on: Self.adaptive(0xF5FAF0, 0x0E2010)),
            Tile(fill: Self.adaptive(0xD99A32, 0xF0B24D), on: Self.adaptive(0x241805, 0x2A1A02)),
            Tile(fill: Self.adaptive(0x8B5E4A, 0xD8A78B), on: Self.adaptive(0xFFF6EF, 0x2C1308)),
        ]
    }

    /// A scheme colour, with the index wrapped so callers can seed it from any value.
    func tile(_ index: Int) -> Tile {
        let count = tiles.count
        return tiles[((index % count) + count) % count]
    }

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            RGB.color(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private enum RGB {
    static func color(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: alpha)
    }
}

// MARK: - Type

struct Typography {
    let hero: Font = .system(.largeTitle, design: .rounded).weight(.heavy)
    let display: Font = .system(.largeTitle, design: .rounded).weight(.bold)
    let title1: Font = .system(.title, design: .rounded).weight(.bold)
    let title2: Font = .system(.title2, design: .rounded).weight(.semibold)
    let title3: Font = .system(.title3, design: .rounded).weight(.semibold)
    let headline: Font = .system(.headline, design: .rounded).weight(.semibold)
    let button: Font = .system(.headline, design: .rounded).weight(.semibold)
    let body: Font = .body
    let callout: Font = .callout
    let subhead: Font = .subheadline
    let footnote: Font = .footnote
    let caption: Font = .caption
    let caption2: Font = .caption2
    let eyebrow: Font = .system(.caption, design: .rounded).weight(.bold)
    let numeral: Font = .system(.title2, design: .rounded).weight(.bold).monospacedDigit()
    let mono: Font = .system(.footnote, design: .monospaced)
    let monoSmall: Font = .system(.caption, design: .monospaced)
}

// MARK: - Space, radius and motion

struct Spacing {
    let xxs: CGFloat = 2
    let xs: CGFloat = 4
    let sm: CGFloat = 8
    let md: CGFloat = 12
    let lg: CGFloat = 16
    let xl: CGFloat = 24
    let xxl: CGFloat = 32
    let xxxl: CGFloat = 48
    /// The screen-edge inset; every screen shares it.
    let margin: CGFloat = 20
}

struct Radius {
    let xs: CGFloat = 10
    let sm: CGFloat = 14
    let md: CGFloat = 18
    let lg: CGFloat = 24
    let xl: CGFloat = 32
}

struct Motion {
    let snappy: Animation = .snappy(duration: 0.28, extraBounce: 0.08)
    let smooth: Animation = .smooth(duration: 0.28)
    let bouncy: Animation = .snappy(duration: 0.44, extraBounce: 0.18)
    let standard: Animation = .easeInOut(duration: 0.24)

    /// An animation, or none when the person has asked for less motion.
    func adapted(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

// MARK: - Environment

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.standard
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
