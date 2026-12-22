// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The one control on a VM's screen in full screen: a round button in a
/// corner of `area` whose menu has what the bar has. A drag moves it to
/// another corner, out of the way of what the guest's desktop has there; the
/// corner it's left in is kept for every VM.
struct MachineMenuButton<Items: View>: View {
    /// Where it goes: the safe area, or the part of it above the fold.
    let area: CGRect
    @ViewBuilder let items: () -> Items

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.menuCorner) private var corner = MenuCorner.bottomTrailing
    /// How far the finger has moved it. Back to nothing when the drag ends,
    /// or when the system cancels it (Control Center, a call), so it never
    /// stays stuck off its corner.
    @GestureState(resetTransaction: Transaction(animation: Theme.standard.motion.snappy)) private var offset = CGSize.zero

    /// The button's hit target. Its inset from the area's edges comes from the
    /// theme's spacing scale.
    private static var size: CGFloat { 44 }

    var body: some View {
        Menu {
            items()
        } label: {
            Image(systemName: "ellipsis")
                .font(theme.type.headline)
                .foregroundStyle(theme.color.textPrimary)
                .frame(width: Self.size, height: Self.size)
                .glassCircle()
                .contentShape(Circle())
        }
        .accessibilityLabel("VM Menu")
        .highPriorityGesture(move)
        .position(place(corner))
        .offset(offset)
    }

    /// The centre of the button in `corner`.
    private func place(_ corner: MenuCorner) -> CGPoint {
        let inset = theme.space.md + Self.size / 2
        return CGPoint(x: corner.isLeading ? area.minX + inset : area.maxX - inset,
                       y: corner.isTop ? area.minY + inset : area.maxY - inset)
    }

    /// Follows the finger, then settles in the corner nearest where a flick
    /// would have taken it: the corner and the offset's reset animate
    /// together, from under the finger to there.
    private var move: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($offset) { value, offset, _ in offset = value.translation }
            .onEnded { value in
                let from = place(corner)
                let to = CGPoint(x: from.x + value.predictedEndTranslation.width,
                                 y: from.y + value.predictedEndTranslation.height)
                let next = MenuCorner(isTop: to.y < area.midY, isLeading: to.x < area.midX)
                withAnimation(theme.motion.adapted(theme.motion.snappy, reduceMotion: reduceMotion)) {
                    corner = next
                }
            }
    }
}

/// Where MachineMenuButton sits, kept in SettingsKey.menuCorner.
enum MenuCorner: String {
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing

    var isTop: Bool { self == .topLeading || self == .topTrailing }
    var isLeading: Bool { self == .topLeading || self == .bottomLeading }

    init(isTop: Bool, isLeading: Bool) {
        switch (isTop, isLeading) {
        case (true, true): self = .topLeading
        case (true, false): self = .topTrailing
        case (false, true): self = .bottomLeading
        case (false, false): self = .bottomTrailing
        }
    }
}
