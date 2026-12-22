// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// JIT, memory, graphics, logs and the licenses.
struct SettingsScreen: View {
    @Environment(JITSession.self) private var jit
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let reselectToken: Int

    private enum SettingsRoute: Hashable {
        case acknowledgements
    }

    private static let topAnchor = "settingsTop"

    @AppStorage(SettingsKey.jitMethod) private var jitMethod = JITMethod.standard.rawValue
    @AppStorage(SettingsKey.jitAtLaunch) private var jitAtLaunch = true
    @AppStorage(SettingsKey.codeRegionMB) private var codeRegionMB = CodeRegion.standard
    @AppStorage(SettingsKey.logsEnabled) private var logsEnabled = true
    @AppStorage(SettingsKey.logsTrackMemory) private var trackMemory = true
    @AppStorage(SettingsKey.vulkanDriver) private var vulkanDriver = VulkanDriver.kosmicKrisp.rawValue

    @State private var memory = MemoryReport()
    @State private var logURL: URL?
    @State private var path = NavigationPath()
    @ScaledMetric(relativeTo: .body) private var statusDotSize = 9

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: theme.space.xl) {
                        ScreenHeader(
                            eyebrow: "Crate / device",
                            title: "Settings",
                            subtitle: "Tune JIT, memory, graphics and logs for this iPhone."
                        )
                        .id(Self.topAnchor)
                        jitSection
                        memorySection
                        graphicsSection
                        logsSection
                        aboutSection
                    }
                    .padding(.horizontal, theme.space.margin)
                    .padding(.top, theme.space.sm)
                    .padding(.bottom, theme.space.xxl)
                }
                .background(.clear)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: SettingsRoute.self) { route in
                    switch route {
                    case .acknowledgements:
                        AcknowledgementsScreen()
                    }
                }
                .task { await refreshMemory() }
                .onAppear { logURL = logsEnabled ? LogExport.prepare() : nil }
                .onChange(of: reselectToken) {
                    withAnimation(theme.motion.adapted(theme.motion.smooth, reduceMotion: reduceMotion)) {
                        path = NavigationPath()
                        proxy.scrollTo(Self.topAnchor, anchor: .top)
                    }
                }
            }
        }
    }

    // MARK: - JIT

    private var jitSection: some View {
        SectionCard("JIT", systemImage: "bolt.fill", footer: jitFooter) {
            statusRow

            Hairline()

            if !jit.isOn {
                Button {
                    Task { await jit.turnOn(JITMethod(rawValue: jitMethod) ?? .standard) }
                } label: {
                    HStack {
                        Label("Turn On JIT", systemImage: "bolt.fill")
                        if jit.isTurningOn {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .buttonStyle(CapsuleButtonStyle(kind: .primary))
                .disabled(jit.isTurningOn || jit.state == .checking || jit.state == .off(.notEligible))

                Hairline()
            }

            SelectMenu("Method",
                       selection: methodSelection,
                       options: JITMethod.allCases.map(\.title),
                       style: theme.selectStyle)

            if selectedMethod == .builtInStikJIT {
                Hairline()
                setupRow
            }

            Hairline()

            LiquidSwitch("Turn on JIT when crate opens",
                         isOn: $jitAtLaunch,
                         symbol: "power",
                         style: theme.switchStyle)

            Hairline()

            SelectMenu("Code region",
                       selection: $codeRegionMB,
                       options: CodeRegion.choices,
                       style: theme.selectStyle,
                       label: { "\($0) MB" })
        }
    }

    private var statusRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.space.md) {
            Image(systemName: "waveform.path.ecg")
                .font(theme.type.subhead)
                .foregroundStyle(theme.color.textSecondary)
                .frame(width: 22)
            Text("Status")
                .font(theme.type.body)
                .foregroundStyle(theme.color.textPrimary)
            Spacer(minLength: theme.space.md)
            HStack(alignment: .firstTextBaseline, spacing: theme.space.sm) {
                Circle()
                    .fill(statusColor)
                    .frame(width: statusDotSize, height: statusDotSize)
                    .accessibilityHidden(true)
                Text(statusText)
                    .font(theme.type.body.weight(.medium))
                    .foregroundStyle(theme.color.textSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var setupRow: some View {
        Button {
            jit.showingSetup = true
        } label: {
            HStack(spacing: theme.space.md) {
                Image(systemName: "checklist")
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textSecondary)
                    .frame(width: 22)
                Text("Set Up JIT")
                    .font(theme.type.body)
                    .foregroundStyle(theme.color.textPrimary)
                Spacer(minLength: theme.space.md)
                Text(jit.isPaired ? "Paired" : "Not Set Up")
                    .font(theme.type.subhead.weight(.medium))
                    .foregroundStyle(theme.color.textSecondary)
                Image(systemName: "chevron.right")
                    .font(theme.type.caption.weight(.bold))
                    .foregroundStyle(theme.color.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the JIT setup walkthrough")
    }

    private var methodSelection: Binding<String> {
        Binding(
            get: { selectedMethod.title },
            set: { title in
                guard let method = JITMethod.allCases.first(where: { $0.title == title }) else { return }
                jitMethod = method.rawValue
            })
    }

    private var statusText: String {
        switch jit.state {
        case .checking: "Checking…"
        case .on(let mb): "On, \(mb) MB code region"
        case .off where jit.isOn: "Pretending On"
        case .off: "Off"
        case .failed: "Didn't Work"
        }
    }

    private var statusColor: Color {
        switch jit.state {
        case .on: theme.color.success
        case .failed: theme.color.warning
        case .off where jit.isOn: theme.color.success
        case .checking, .off: theme.color.textTertiary
        }
    }

    private var selectedMethod: JITMethod {
        JITMethod(rawValue: jitMethod) ?? .standard
    }

    private var jitFooter: String {
        var parts: [String] = []
        if let problem = jit.problem { parts.append(problem) }
        switch selectedMethod {
        case .builtInStikJIT:
            parts.append("Built-in StikJIT needs this iPhone paired with crate and LocalDevVPN connected. Set Up JIT walks through both.")
        case .stikDebug:
            parts.append("StikDebug opens, asks you to confirm, then brings you back to crate.")
        }
        parts.append("crate needs JIT to run a VM. The code region is the memory set aside for translated code, claimed once per launch, so a change applies the next time crate opens.")
        return parts.joined(separator: "\n\n")
    }

    // MARK: - Memory

    private var memorySection: some View {
        SectionCard("Memory", systemImage: "memorychip", footer: memoryFooter) {
            InfoRow(label: "Increased limit",
                         value: memory.hasIncreasedLimit ? "Yes" : "No")
            Hairline()
            InfoRow(label: "Memory limit",
                         value: memory.limit.map { Format.memory($0) } ?? "Not reported")
            Hairline()
            InfoRow(label: "Available memory",
                         value: memory.available.map { Format.memory($0, decimals: 2) } ?? "Not reported")
            Hairline()
            InfoRow(label: "Total memory",
                         value: Format.memory(memory.physical))
        }
    }

    private var memoryFooter: String {
        if memory.available == nil {
            return "The Simulator has no memory limit, so iOS reports nothing here. On an iPhone these come from iOS and update every few seconds."
        }
        return "A VM's memory comes out of the available memory, up to the limit iOS sets. The increased-memory-limit entitlement raises the limit."
    }

    /// Re-reads the figures every few seconds while Settings is on screen.
    private func refreshMemory() async {
        while !Task.isCancelled {
            withAnimation { memory = MemoryReport() }
            try? await Task.sleep(for: .seconds(3))
        }
    }

    // MARK: - Graphics

    /// KosmicKrisp, unless this build lacks it or the GPU can't run it.
    private var graphicsSection: some View {
        let inBuild = VulkanDriver.kosmicKrispPath != nil
        let available = inBuild && VulkanDriver.gpuRunsKosmicKrisp
        return SectionCard("Graphics", systemImage: "cube.transparent", footer: graphicsFooter) {
            if available {
                SelectMenu("Vulkan driver",
                           selection: driverSelection,
                           options: VulkanDriver.allCases.map(\.name),
                           style: theme.selectStyle)
            } else {
                InfoRow(label: "Vulkan driver", value: VulkanDriver.moltenVK.name)
            }
        }
    }

    private var driverSelection: Binding<String> {
        Binding(
            get: { VulkanDriver(rawValue: vulkanDriver)?.name ?? VulkanDriver.moltenVK.name },
            set: { name in
                guard let driver = VulkanDriver.allCases.first(where: { $0.name == name }) else { return }
                vulkanDriver = driver.rawValue
            })
    }

    private var graphicsFooter: String {
        let inBuild = VulkanDriver.kosmicKrispPath != nil
        let available = inBuild && VulkanDriver.gpuRunsKosmicKrisp
        return available
            ? "What runs the VMs' Vulkan apps on the GPU. KosmicKrisp runs more of them, Blender among them, and hands their frames straight to the desktop. MoltenVK is there in case an app misbehaves on KosmicKrisp. A change applies the next time crate opens."
            : inBuild
            ? "The VMs' Vulkan apps run on MoltenVK: KosmicKrisp needs a GPU with Metal 4."
            : "The VMs' Vulkan apps run on MoltenVK: this build of crate doesn't include KosmicKrisp."
    }

    // MARK: - Logs

    private var logsSection: some View {
        SectionCard("Logs", systemImage: "doc.text", footer: logsFooter) {
            LiquidSwitch("Collect Logs",
                         isOn: $logsEnabled,
                         symbol: "doc.text",
                         style: theme.switchStyle)
                .onChange(of: logsEnabled) { _, on in
                    AppLog.setEnabled(on)
                    logURL = on ? LogExport.prepare() : nil
                }

            Hairline()

            LiquidSwitch("Track Memory Use",
                         isOn: $trackMemory,
                         symbol: "memorychip",
                         style: theme.switchStyle)
                .disabled(!logsEnabled)

            if let logURL {
                Hairline()
                ShareLink(item: logURL) {
                    Label("Export Logs", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(CapsuleButtonStyle(kind: .secondary))
            }
        }
    }

    private var logsFooter: String {
        guard logsEnabled else {
            return "crate isn't logging, and has deleted its logs."
        }
        var text = "crate logs what it and the VM engine do, this launch and the last, so "
            + "Export Logs can share them for a bug report."
        if trackMemory {
            text += " Track Memory Use adds crate's memory use every \(MemoryLog.interval) seconds "
                + "while a VM runs, about 40 KB an hour, so the log shows if iOS closed crate for using too much."
        }
        return text
    }

    // MARK: - About

    private var aboutSection: some View {
        SectionCard("About", systemImage: "info.circle",
                         footer: "crate is open source under the MPL-2.0, and carries code from other projects under their own licenses.") {
            NavigationLink(value: SettingsRoute.acknowledgements) {
                HStack(spacing: theme.space.md) {
                    Image(systemName: "doc.text")
                        .font(theme.type.subhead)
                        .foregroundStyle(theme.color.textSecondary)
                        .frame(width: 22)
                    Text("Acknowledgements")
                        .font(theme.type.body)
                        .foregroundStyle(theme.color.textPrimary)
                    Spacer(minLength: theme.space.md)
                    Image(systemName: "chevron.right")
                        .font(theme.type.caption.weight(.bold))
                        .foregroundStyle(theme.color.textTertiary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
