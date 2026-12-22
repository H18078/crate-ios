// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// One installed VM: its screenshot, what it is, how it's configured, and Start.
///
/// Tall cards stack the screenshot over the details; a card wider than it is
/// tall (landscape, or the Duo opened flat) puts them side by side.
struct MachineCard: View {
    let machine: Machine
    let onStart: () -> Void
    let onEditSettings: () -> Void
    let onDelete: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // At the accessibility text sizes the card grows to fit its text
                // (HomeScreen stops fixing its height): held to 75% of the
                // screen, the details would crush the screenshot and spill out.
                VStack(spacing: theme.space.md) {
                    screenshot
                        .aspectRatio(16 / 10, contentMode: .fit)
                    details(specs: MachineSpecs(machine: machine), wide: false)
                }
                .padding(theme.space.md)
            } else {
                sized
            }
        }
        .surface(.e2, radius: theme.radius.xl)
    }

    private var screenshot: some View {
        MachineScreenshot(machine: machine)
    }

    /// The card at the size HomeScreen gives it.
    private var sized: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > geometry.size.height * 1.25
            let layout = wide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: theme.space.lg))
                : AnyLayout(VStackLayout(spacing: theme.space.md))
            layout {
                screenshot
                    .frame(maxWidth: wide ? geometry.size.width * 0.48 : .infinity)
                if wide {
                    // Landscape on the closed Duo leaves the details about 200 pt,
                    // too short for the whole grid; it then shrinks to one row,
                    // and failing that to one line of figures.
                    ViewThatFits(in: .vertical) {
                        details(specs: MachineSpecs(machine: machine), wide: true)
                        details(specs: MachineSpecs(machine: machine, rows: 1), wide: true)
                        details(specs: MachineSpecLine(machine: machine), wide: true)
                    }
                } else {
                    details(specs: MachineSpecs(machine: machine), wide: false)
                }
            }
            .padding(theme.space.md)
        }
    }

    /// Side by side, Start sits at the bottom of the details column; stacked,
    /// the screenshot above takes all the spare height instead.
    private func details(specs: some View, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.space.md) {
            header
            specs
            if wide {
                Spacer(minLength: 0)
            }
            Button(action: onStart) {
                Label("Start", systemImage: "play.fill")
            }
            .buttonStyle(CapsuleButtonStyle(kind: .primary))
        }
    }

    /// Name and version, and the More menu. At the accessibility text sizes the
    /// version goes under the name, which shares its row only with the menu.
    @ViewBuilder
    private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: theme.space.sm) {
                HStack(alignment: .top) {
                    Text(machine.name)
                        .font(theme.type.title2)
                        .foregroundStyle(theme.color.textPrimary)
                    Spacer(minLength: 0)
                    moreMenu
                }
                Text("\(machine.versionLabel) · \(machine.distribution.family.title)")
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textSecondary)
            }
        } else {
            HStack(spacing: theme.space.md) {
                // The version beside the name when there's room, under it when not.
                ViewThatFits(in: .horizontal) {
                    VStack(alignment: .leading, spacing: theme.space.xxs) {
                        HStack(alignment: .firstTextBaseline, spacing: theme.space.xs) {
                            Text(machine.name)
                                .font(theme.type.title2)
                                .foregroundStyle(theme.color.textPrimary)
                            Text(machine.versionLabel)
                                .font(theme.type.callout)
                                .foregroundStyle(theme.color.textSecondary)
                        }
                        Text("\(machine.distribution.family.title) · \(machine.architecture)")
                            .font(theme.type.subhead)
                            .foregroundStyle(theme.color.textSecondary)
                    }
                    VStack(alignment: .leading, spacing: theme.space.xxs) {
                        Text(machine.name)
                            .font(theme.type.title2)
                            .foregroundStyle(theme.color.textPrimary)
                            .minimumScaleFactor(0.7)
                        Text("\(machine.versionLabel) · \(machine.distribution.family.title)")
                            .font(theme.type.subhead)
                            .foregroundStyle(theme.color.textSecondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                moreMenu
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button("Edit Settings…", systemImage: "slider.horizontal.3", action: onEditSettings)
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        } label: {
            Image(systemName: "ellipsis")
                .font(theme.type.headline)
                .foregroundStyle(theme.color.textPrimary)
                .frame(width: 44, height: 44)
                .glassCircle()
        }
        .tint(theme.color.textPrimary)
        // A control, not content: it stays a control's size at the largest
        // text sizes, as tab titles do.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("More")
    }
}

/// The VM's last screen, or a stand-in before it has one.
struct MachineScreenshot: View {
    let machine: Machine
    @Environment(\.theme) private var theme

    /// Its screen as it was last stopped (MachinePreview), once there is one.
    @State private var preview: UIImage?

    /// A deterministic block colour for the stand-in: the family's art, in the
    /// same palette every launch, rather than a system-blue placeholder.
    private var placeholder: Tile {
        let seed = ((machine.imageID ?? machine.distributionID) + machine.distribution.family.title)
            .unicodeScalars
            .reduce(0) { $0 + Int($1.value) }
        return theme.color.tile(seed)
    }

    var body: some View {
        // The colour sets the size and the image fills it, so a screenshot of any
        // shape crops to the card instead of resizing it.
        Rectangle()
            .fill(placeholder.fill)
            .overlay {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                } else if let name = machine.screenshot {
                    Image(name)
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: theme.space.sm) {
                        Image(systemName: "display")
                            .font(theme.type.title1)
                        Text("No screenshot yet")
                            .font(theme.type.footnote)
                    }
                    .foregroundStyle(placeholder.on)
                    .multilineTextAlignment(.center)
                    .padding(theme.space.md)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous))
            .accessibilityLabel("\(machine.name) screenshot")
            // Again each time a stop saves a new one.
            .task(id: machine.previewDate) {
                guard machine.previewDate != nil else { return }
                preview = await MachinePreview.load(GuestFiles(for: machine).preview)
            }
    }
}

/// The VM's configuration as a grid of small tiles.
struct MachineSpecs: View {
    let machine: Machine
    /// One row is CPUs, memory and disk; two add desktop, display and last used.
    var rows = 2

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    /// Three across, or two at the accessibility text sizes, where three
    /// columns would truncate every value.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: theme.space.md, alignment: .leading),
              count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: theme.space.sm) {
            SpecTile(title: "CPUs", systemImage: "cpu", value: "\(machine.cpuCount) cores")
            SpecTile(title: "Memory", systemImage: "memorychip", value: "\(machine.memoryGB) GB")
            SpecTile(title: "Disk", systemImage: "internaldrive",
                     value: "\(machine.diskUsedGB.formatted(.number.precision(.fractionLength(1)))) of \(machine.diskGB) GB")
            if rows > 1 {
                SpecTile(title: "Desktop", systemImage: "macwindow", value: machine.desktop)
                SpecTile(title: "Display", systemImage: "display", value: machine.display)
                SpecTile(title: "Last used", systemImage: "clock", value: Format.relative(machine.lastStarted))
            }
        }
    }
}

/// The figures on one line, for a card too short for ``MachineSpecs``.
struct MachineSpecLine: View {
    let machine: Machine
    @Environment(\.theme) private var theme

    var body: some View {
        Text("\(Image(systemName: "cpu")) \(machine.cpuCount)   \(Image(systemName: "memorychip")) \(machine.memoryGB) GB   \(Image(systemName: "internaldrive")) \(machine.diskGB) GB   \(Image(systemName: "macwindow")) \(machine.desktop)")
            .font(theme.type.footnote)
            .foregroundStyle(theme.color.textSecondary)
            .lineLimit(2)
    }
}

struct SpecTile: View {
    let title: String
    let systemImage: String
    let value: String

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.space.xs) {
            // Just the icon when the tile is too narrow for its title.
            ViewThatFits(in: .horizontal) {
                Label(title, systemImage: systemImage)
                Image(systemName: systemImage)
            }
            .font(theme.type.caption)
            .foregroundStyle(theme.color.textSecondary)
            .lineLimit(1)
            Text(value)
                .font(theme.type.footnote.weight(.semibold))
                .foregroundStyle(theme.color.textPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.75)
        }
        .padding(theme.space.sm + theme.space.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.color.fill,
                    in: RoundedRectangle(cornerRadius: theme.radius.sm, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
