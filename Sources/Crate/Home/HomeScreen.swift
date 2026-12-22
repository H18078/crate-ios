// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The installed VMs, one large card each, paging vertically.
struct HomeScreen: View {
    @Environment(MachineStore.self) private var store
    @Environment(MachineRunner.self) private var runner
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onStart: (Machine) -> Void
    let onInstall: () -> Void
    let onShowJIT: () -> Void
    /// Changes when the person taps the tab they are already on.
    let reselectToken: Int

    private static let topAnchor = "homeTop"

    @State private var deleting: Machine?
    @State private var editing: Machine?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Each card's height, fixed while scrolling (see fixCardHeight).
    @State private var cardHeight: CGFloat?
    @State private var cardHeightScreen: CGSize = .zero

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Group {
                    if store.machines.isEmpty {
                        emptyState
                    } else {
                        cards
                    }
                }
                .background(.clear)
                .toolbar(.hidden, for: .navigationBar)
                .confirmSheet(
                    isPresented: Binding(get: { deleting != nil },
                                         set: { if !$0 { deleting = nil } }),
                    systemImage: "trash",
                    title: "Delete \(deleting?.name ?? "VM")?",
                    message: "Its disk (\(Format.bytes(Int64((deleting?.diskUsedGB ?? 0) * 1e9)))) is removed from this iPhone. This can't be undone.",
                    confirmTitle: "Delete VM",
                    cancelTitle: "Keep VM",
                    isDestructive: true,
                    style: theme.confirmStyle
                ) {
                    // Not out from under it while it runs.
                    guard let machine = deleting else { return }
                    if runner.machineID == machine.id { runner.stop() }
                    store.delete(machine)
                }
                .sheet(item: $editing) { machine in
                    MachineSettingsSheet(machine: machine)
                }
                .onChange(of: reselectToken) {
                    withAnimation(theme.motion.adapted(theme.motion.smooth, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(Self.topAnchor, anchor: .top)
                    }
                }
            }
        }
    }

    /// A card is 75% of the visible height, measured once per screen size.
    /// Measured continuously, cards grew as the title collapsed under a scroll.
    private func fixCardHeight(for viewport: Viewport) {
        guard cardHeight == nil || viewport.screen != cardHeightScreen else { return }
        cardHeightScreen = viewport.screen
        cardHeight = (viewport.visibleHeight * 0.75).rounded()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: theme.space.lg) {
            HStack(spacing: theme.space.md) {
                HStack(spacing: theme.space.sm) {
                    Image(systemName: "shippingbox.fill")
                        .font(theme.type.headline)
                        .foregroundStyle(theme.color.accentOn)
                        .frame(width: 36, height: 36)
                        .background {
                            RoundedRectangle(cornerRadius: theme.radius.xs, style: .continuous)
                                .fill(theme.color.accent)
                        }
                    Text("crate")
                        .font(theme.type.title2)
                        .foregroundStyle(theme.color.textPrimary)
                }
                Spacer(minLength: theme.space.sm)
                Button(action: onShowJIT) {
                    JITBadge()
                }
                .buttonStyle(.plain)
                GlassButton(systemImage: "plus",
                                 label: "Install a VM",
                                 action: onInstall)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            ScreenHeader(
                eyebrow: "Crate / on device",
                title: "My VMs",
                subtitle: subtitle
            )
        }
        .padding(.top, theme.space.sm)
    }

    private var subtitle: String {
        let count = store.machines.count
        let installed = count == 1 ? "1 virtual machine installed on this iPhone"
                                   : "\(count) virtual machines installed on this iPhone"
        if let id = runner.machineID,
           let running = store.machines.first(where: { $0.id == id }) {
            return "\(running.name) is running · \(installed)"
        }
        return installed
    }

    private var cards: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.space.lg) {
                header.id(Self.topAnchor)
                LazyVStack(spacing: theme.space.lg) {
                    ForEach(store.machines) { machine in
                        MachineCard(
                            machine: machine,
                            onStart: { onStart(machine) },
                            onEditSettings: { editing = machine },
                            onDelete: { deleting = machine })
                        // At the accessibility text sizes a card grows to fit its text.
                        .frame(height: typeSize.isAccessibilitySize ? nil : cardHeight)
                    }
                }
                .scrollTargetLayout()
            }
            .padding(.horizontal, theme.space.margin)
            .padding(.bottom, theme.space.lg)
        }
        .scrollTargetBehavior(.viewAligned)
        .onGeometryChange(for: Viewport.self) { proxy in
            Viewport(proxy)
        } action: { viewport in
            fixCardHeight(for: viewport)
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.space.xl) {
                header.id(Self.topAnchor)
                OutcomeScreen(
                    outcome: .empty,
                    title: "No VMs yet",
                    message: "Install Debian or Arch Linux to get started. It downloads once, then runs right on this iPhone.",
                    primaryTitle: "Install a VM",
                    primaryAction: onInstall,
                    eyebrow: "Start here",
                    style: theme.outcomeStyle
                )
                .frame(maxWidth: .infinity)
                .surface(.e2, radius: theme.radius.xl)
            }
            .padding(.horizontal, theme.space.margin)
            .padding(.bottom, theme.space.xxl)
        }
    }
}

/// The scroll view's visible height, and the size of the whole screen area it
/// sits in. Scrolling collapses the large title, which grows the visible
/// height and shrinks the top inset by the same amount, so the whole stays put
/// until the screen really changes: rotation, or the Duo folding.
private struct Viewport: Equatable {
    let visibleHeight: CGFloat
    let screen: CGSize

    init(_ proxy: GeometryProxy) {
        visibleHeight = proxy.size.height
        let insets = proxy.safeAreaInsets
        screen = CGSize(width: proxy.size.width,
                        height: proxy.size.height + insets.top + insets.bottom)
    }
}

/// Whether this launch has JIT: a green dot and "JIT" when it does, gray when
/// it doesn't, a spinner while it's being checked or turned on. Color is never
/// the only sign: the label says it too.
struct JITBadge: View {
    @Environment(JITSession.self) private var jit
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .subheadline) private var dotSize = 8

    var body: some View {
        HStack(spacing: theme.space.sm) {
            if jit.isTurningOn || jit.state == .checking {
                ProgressView()
                    .controlSize(.mini)
                    .tint(theme.color.textPrimary)
            } else {
                Circle()
                    .fill(jit.isOn ? theme.color.success : theme.color.textTertiary)
                    .frame(width: dotSize, height: dotSize)
            }
            Text("JIT")
                .font(theme.type.subhead.weight(.semibold))
                .foregroundStyle(jit.isOn ? theme.color.textPrimary : theme.color.textSecondary)
        }
        .padding(.horizontal, theme.space.md)
        .frame(minHeight: 44)
        .glassSurface(.capsule, interactive: false, style: theme.glassStyle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(jit.isOn ? "JIT is on" : jit.isTurningOn ? "Turning JIT on" : "JIT is off")
        .accessibilityHint("Shows JIT settings")
    }
}
