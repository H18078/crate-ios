// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// SwiftPieces pieces take their colours through a style value. These
/// mappings are the single place crate's tokens turn into each piece's style.
extension Theme {
    var glassStyle: GlassSurface.Style {
        GlassSurface.Style(tintAmount: 0.58,
                           specular: 0.7,
                           shadow: 0.10,
                           pressedScale: 0.96,
                           disabledOpacity: 0.45,
                           solidFill: color.surfaceElevated)
    }

    var switchStyle: LiquidSwitch.Style {
        LiquidSwitch.Style(onTint: color.accent,
                           thumb: color.surfaceElevated,
                           onThumb: color.accentOn,
                           symbol: color.accent,
                           label: color.textPrimary,
                           font: type.body.weight(.medium),
                           disabledOpacity: 0.45,
                           sounds: true)
    }

    var selectStyle: SelectMenu.Style {
        SelectMenu.Style(accent: color.surfaceElevated,
                         onAccent: color.textPrimary,
                         label: color.textPrimary,
                         secondaryLabel: color.textSecondary,
                         divider: color.separator,
                         check: color.accent)
    }

    var segmentsStyle: GlassSegmentsStyle {
        GlassSegmentsStyle(track: color.fill,
                           ink: color.textSecondary,
                           selectedInk: color.textPrimary,
                           indicatorTint: nil,
                           indicatorSurface: color.surfaceElevated,
                           font: type.subhead.weight(.medium),
                           disabledOpacity: 0.45,
                           sounds: true)
    }

    var commitStyle: CommitButton.Style {
        CommitButton.Style(fill: color.accent,
                           ink: color.accentOn,
                           successFill: color.success,
                           errorFill: color.danger,
                           disabledFill: color.fill,
                           disabledInk: color.textTertiary,
                           height: 56,
                           font: type.button,
                           arc: color.accent)
    }

    var confirmStyle: ConfirmSheet.Style {
        ConfirmSheet.Style(surface: color.surfaceElevated,
                           label: color.textPrimary,
                           secondaryLabel: color.textSecondary,
                           onLabel: color.accentOn,
                           quiet: color.fill,
                           ink: color.accentOn,
                           tile: color.accent,
                           destructiveTile: color.danger,
                           destructive: color.danger,
                           success: color.success,
                           cornerRadius: radius.xl)
    }

    var outcomeStyle: OutcomeScreen.Style {
        OutcomeScreen.Style(success: color.success,
                            failure: color.danger,
                            empty: color.accentSoft,
                            ink: color.accentOn,
                            signal: color.accent,
                            signalInk: color.accentOn,
                            text: color.textPrimary,
                            muted: color.textSecondary,
                            raised: .clear,
                            highlight: color.accent)
    }

    var skeletonStyle: SkeletonLoader.Style {
        SkeletonLoader.Style(fill: color.fill,
                             highlight: color.surfaceElevated,
                             opaqueFill: color.fill,
                             period: 1.6,
                             failedOpacity: 0.5)
    }

    var formFieldStyle: FormField.Style {
        FormField.Style(field: .clear,
                        label: color.textPrimary,
                        secondaryLabel: color.textSecondary,
                        focusRing: color.accent,
                        caret: color.accent,
                        error: color.danger,
                        success: color.success,
                        ink: color.accentOn,
                        height: 56,
                        cornerRadius: radius.md)
    }

    var secureEntryStyle: SecureEntry.Style {
        SecureEntry.Style(field: .clear,
                          label: color.textPrimary,
                          secondaryLabel: color.textSecondary,
                          button: .clear,
                          ink: color.accentOn,
                          caret: color.accent,
                          strength: [color.danger, color.warning, color.secondary, color.success],
                          success: color.success,
                          error: color.danger,
                          height: 56,
                          cornerRadius: radius.md)
    }

    var choiceStyle: ChoiceGroup.Style {
        ChoiceGroup.Style(accent: color.accent,
                          check: color.accentOn,
                          control: color.fill,
                          label: color.textPrimary,
                          secondaryLabel: color.textSecondary,
                          divider: color.separator,
                          pressed: color.accentSoft,
                          cornerRadius: radius.md)
    }

    var statusStyle: StatusMorph.Style {
        StatusMorph.Style(success: color.success,
                          failure: color.danger,
                          ink: color.accentOn,
                          stroke: color.surfaceElevated,
                          track: color.fill,
                          muted: color.textTertiary,
                          text: color.textPrimary)
    }

    var floatingDockStyle: FloatingDock.Style {
        FloatingDock.Style(surface: color.surfaceElevated,
                           indicator: color.accent,
                           selectedInk: color.accent,
                           inactive: color.textSecondary,
                           badge: color.accent,
                           usesGlass: true)
    }

    var stepTrailStyle: StepTrail.Style {
        StepTrail.Style(accent: color.accent,
                        accentInk: color.accentOn,
                        label: color.textPrimary,
                        secondaryLabel: color.textSecondary,
                        height: 34,
                        maximumTitleWidth: 160)
    }

    var toastAppearance: Toast.Appearance {
        Toast.Appearance(surface: color.surfaceElevated,
                         label: color.textPrimary,
                         secondaryLabel: color.textSecondary,
                         ink: color.accentOn,
                         info: color.info,
                         success: color.success,
                         warning: color.warning,
                         error: color.danger,
                         action: color.accent,
                         timer: color.textTertiary,
                         cornerRadius: radius.lg)
    }

    var noticeStyle: NoticeStack.Style {
        NoticeStack.Style(label: color.textPrimary,
                          secondaryLabel: color.textSecondary,
                          accent: color.accent,
                          accentInk: color.accentOn,
                          cornerRadius: radius.md,
                          spacing: space.md,
                          close: color.textTertiary)
    }
}
