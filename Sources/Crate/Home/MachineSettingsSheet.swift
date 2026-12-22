// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// One VM's settings, from its card's menu: its memory, whether its Vulkan
/// uses the GPU, and on iPhone Duo how its screen sits.
struct MachineSettingsSheet: View {
    let machine: Machine

    @Environment(MachineStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hasHinge) private var hasHinge
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.space.xl) {
                    HStack(alignment: .top, spacing: theme.space.md) {
                        ScreenHeader(
                            eyebrow: "VM settings",
                            title: machine.name,
                            subtitle: "Memory, graphics and display"
                        )
                        Button("Done") { dismiss() }
                            .font(theme.type.headline)
                            .foregroundStyle(theme.color.textPrimary)
                            .padding(.horizontal, theme.space.lg)
                            .frame(minHeight: 44)
                            .glassSurface(.capsule,
                                          interactive: true,
                                          style: theme.glassStyle)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    SectionCard("Memory limit",
                                     systemImage: "memorychip",
                                     footer: memoryFooter) {
                        GlassSegments(options: memoryChoices,
                                      selection: memoryGB,
                                      height: 44,
                                      style: theme.segmentsStyle,
                                      label: { "\($0) GB" })
                    }

                    SectionCard("Graphics",
                                     systemImage: "cube.transparent",
                                     footer: venusFooter) {
                        LiquidSwitch("Vulkan on the GPU",
                                     isOn: venus,
                                     symbol: "cube.transparent",
                                     style: theme.switchStyle)
                    }

                    if hasHinge {
                        SectionCard(
                            "Display",
                            systemImage: "rectangle.inset.filled",
                            footer: "With iPhone Duo open in landscape, the desktop runs under the toolbar to the edge of the screen, the toolbar's buttons over it. Off, it stops beside them."
                        ) {
                            LiquidSwitch("Full Width in Landscape",
                                         isOn: fullWidth,
                                         symbol: "rectangle.inset.filled",
                                         style: theme.switchStyle)
                        }
                    }
                }
                .padding(.horizontal, theme.space.margin)
                .padding(.top, theme.space.lg)
                .padding(.bottom, theme.space.xxl)
            }
            .background { Backdrop() }
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(theme.radius.xl)
        .presentationBackground(theme.color.background)
    }

    // MARK: - Memory

    /// What Install offers, and the VM's own if it's something else.
    private var memoryChoices: [Int] {
        Set(InstallScreen.memoryChoices + [current.memoryGB]).sorted()
    }

    /// The guest learns its memory as it boots, so a change waits for the next
    /// start: a running VM keeps what it started with.
    private var memoryFooter: String {
        var text = "The most memory the VM may use. A change applies the next time the VM starts."
        if let limit = MemoryReport().limit, UInt64(current.memoryGB) << 30 > limit {
            text += " crate can only claim \(Format.memory(limit)) on this \(UIDevice.current.localizedModel), so the VM gets less."
        }
        return text
    }

    private var memoryGB: Binding<Int> {
        Binding(
            get: { current.memoryGB },
            set: { gb in
                var changed = current
                changed.memoryGB = gb
                store.update(changed)
            })
    }

    // MARK: - Graphics

    private var venusFooter: String {
        var text = "Vulkan apps in the VM, such as games and Blender, draw on the GPU. Off, they draw on the CPU, much more slowly. The desktop uses the GPU either way. A change applies the next time the VM starts."
        if !Machine.venusByDefault(imageID: current.imageID) {
            text += " It starts off for Debian 13, whose Vulkan can't show a window this way."
        }
        return text
    }

    private var venus: Binding<Bool> {
        Binding(
            get: { current.usesVenus },
            set: { on in
                var changed = current
                changed.venus = on
                store.update(changed)
            })
    }

    // MARK: - Display

    /// Saved as it changes, from the store's copy: the sheet's own may be stale.
    private var fullWidth: Binding<Bool> {
        Binding(
            get: { current.isFullWidthInLandscape },
            set: { on in
                var changed = current
                changed.fullWidthInLandscape = on
                store.update(changed)
            })
    }

    private var current: Machine {
        store.machines.first { $0.id == machine.id } ?? machine
    }
}
