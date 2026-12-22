// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import os

/// The tabs as a vertical bar in a column on the right, drawn to match the one
/// the system puts in the closed Duo's status column.
struct TabRail: View {
    @Binding var selection: AppTab
    @Environment(\.theme) private var theme
    let onReselect: (AppTab) -> Void

    /// The closed Duo's column is 84 pt; the open one matches it.
    static let width: CGFloat = 84

    init(selection: Binding<AppTab>, onReselect: @escaping (AppTab) -> Void = { _ in }) {
        _selection = selection
        self.onReselect = onReselect
    }

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            VStack(spacing: theme.space.xs) {
                ForEach(AppTab.allCases) { tab in
                    let isSelected = tab == selection
                    Button {
                        if isSelected {
                            onReselect(tab)
                        } else {
                            selection = tab
                        }
                    } label: {
                        // A label under each icon, as the HIG asks of tab bars.
                        VStack(spacing: theme.space.xxs) {
                            Image(systemName: tab.systemImage)
                                .symbolVariant(isSelected ? .fill : .none)
                                .font(theme.type.title3)
                                .foregroundStyle(isSelected ? theme.color.accent : theme.color.textPrimary)
                            Text(tab.title)
                                .font(theme.type.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(theme.color.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(width: 62, height: 56)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous)
                                    .fill(theme.color.accentSoft)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(theme.space.xs)
            .glassSurface(.rect(cornerRadius: theme.radius.xl),
                          interactive: true,
                          style: theme.glassStyle)
            .padding(.bottom, theme.space.sm)
        }
        .frame(width: Self.width)
        .background(.clear)
    }
}

// MARK: - Fold signals

/// What iOS says about the device's fold, for choosing where the tabs go.
struct FoldSignals: Equatable {
    /// Whether this is a foldable at all. Stays false on every other iPhone.
    var hasHinge = false
    var isClosed = false
    /// Where the system puts vertical bars, if it does: on the Duo when closed,
    /// and when open in landscape. Nil open in portrait and on other iPhones.
    var verticalEdge: HorizontalEdge?
}

extension View {
    /// Keeps `signals` current. Does nothing before iOS 27.1, which has no Duo.
    func readFoldSignals(_ signals: Binding<FoldSignals>) -> some View {
        modifier(FoldSignalReader(signals: signals))
    }
}

private struct FoldSignalReader: ViewModifier {
    @Binding var signals: FoldSignals

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.modifier(HingeReader(signals: $signals))
        } else {
            content
        }
    }
}

@available(iOS 27.1, *)
private struct HingeReader: ViewModifier {
    @Binding var signals: FoldSignals
    @Environment(\.toolbarVerticalEdge) private var verticalEdge

    private static let log = Logger(subsystem: "com.amendez.crate", category: "layout")

    func body(content: Content) -> some View {
        content
            .onChange(of: verticalEdge, initial: true) { _, edge in
                signals.verticalEdge = edge
                Self.log.notice("vertical edge: \(String(describing: edge), privacy: .public)")
            }
            .onHingeChange { _, new in
                // A nil hinge means this view stopped getting updates (it's
                // moving), not that the device lost its hinge.
                guard let hinge = new.hinge else { return }
                signals.hasHinge = true
                signals.isClosed = hinge.status == .closed
                Self.log.notice("hinge: \(String(describing: hinge.status), privacy: .public)")
            }
    }
}
