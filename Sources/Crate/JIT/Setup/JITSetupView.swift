// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UniformTypeIdentifiers

/// "Set Up JIT": the steps Built-in StikJIT needs, each with its status and
/// the action that gets it, then Turn On JIT.
struct JITSetupView: View {
    @Environment(JITSession.self) private var jit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme

    @State private var setup = JITSetup()
    @State private var importing = false
    @State private var confirmingForget = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.space.xl) {
                    HStack {
                        Spacer()
                        GlassButton(systemImage: "xmark", label: "Done") { dismiss() }
                    }

                    ScreenHeader(
                        eyebrow: "Built-in StikJIT",
                        title: "Set Up JIT",
                        subtitle: "Pair this iPhone, connect LocalDevVPN, and prepare Apple's developer disk image. crate needs these to turn JIT on."
                    )

                    pairingSection
                    vpnSection
                    diskImageSection

                    Button {
                        dismiss()
                        Task { await jit.turnOn(.builtInStikJIT) }
                    } label: {
                        Label("Turn On JIT", systemImage: "bolt.fill")
                    }
                    .buttonStyle(CapsuleButtonStyle(kind: .primary))
                    // One helper at a time: not while Prepare Now runs.
                    .disabled(!setup.isReady || setup.preparation == .working)
                    .padding(.top, theme.space.xs)
                }
                .padding(.horizontal, theme.space.margin)
                .padding(.top, theme.space.sm)
                .padding(.bottom, theme.space.xxl)
            }
            .background(theme.color.background)
            .toolbar(.hidden, for: .navigationBar)
            .confirmSheet(
                isPresented: $confirmingForget,
                systemImage: "link.badge.minus",
                title: "Forget this iPhone's pairing?",
                message: "Built-in StikJIT can't turn JIT on until crate is paired again. StikDebug doesn't use this pairing.",
                confirmTitle: "Forget Pairing",
                isDestructive: true,
                style: theme.confirmStyle
            ) {
                setup.forgetPairing()
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList, .data, .item]) {
                setup.importFile($0)
            }
            .task { await setup.checkTunnel() }
            .onChange(of: scenePhase) {
                AppLog.write("jit: setup: crate is \(scenePhase == .active ? "in front" : scenePhase == .background ? "in the background" : "inactive")")
                // Back from LocalDevVPN or Settings.
                if scenePhase == .active {
                    setup.returnedToFront()
                    Task { await setup.checkTunnel() }
                }
            }
            .onDisappear {
                setup.cancelPairing()
                jit.pairingChanged()
            }
        }
        .presentationBackground(theme.color.background)
    }

    // MARK: - 1. Pairing

    private var pairingSection: some View {
        SectionCard("1. Pair", systemImage: "link", footer: pairingFooter) {
            StepStatus(title: "This iPhone", done: setup.hasPairingFile,
                       status: setup.hasPairingFile ? "Paired" : "Not Paired")

            pairingControls

            Hairline()

            Button("Use a Pairing File Instead", systemImage: "doc.badge.plus") { importing = true }
                .buttonStyle(CapsuleButtonStyle(kind: .secondary))

            if setup.hasPairingFile && setup.pairing == .idle {
                Button("Forget Pairing", systemImage: "link.badge.minus") {
                    confirmingForget = true
                }
                .buttonStyle(CapsuleButtonStyle(kind: .danger))
            }

            if let importError = setup.importError {
                Text(importError)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var pairingControls: some View {
        switch setup.pairing {
        case .idle:
            if setup.canPairOnDevice {
                Button(setup.hasPairingFile ? "Pair Again" : "Pair This iPhone", systemImage: "link") {
                    setup.startPairing()
                }
                .buttonStyle(CapsuleButtonStyle(kind: setup.hasPairingFile ? .secondary : .primary))
            }

        case .starting:
            Hairline()
            HStack(spacing: theme.space.md) {
                Text("Getting ready to pair…")
                    .font(theme.type.body)
                    .foregroundStyle(theme.color.textPrimary)
                Spacer(minLength: theme.space.sm)
                ProgressView()
                    .tint(theme.color.accent)
            }
            .frame(minHeight: 44)

        case .showing(let code, _):
            Hairline()
            pairingInProgress(code: code)

        case .failed(let message):
            Hairline()
            Text(message)
                .font(theme.type.subhead)
                .foregroundStyle(theme.color.warning)
                .fixedSize(horizontal: false, vertical: true)
            Button("Try Again", systemImage: "arrow.clockwise") { setup.startPairing() }
                .buttonStyle(CapsuleButtonStyle(kind: .secondary))
        }
    }

    /// The code card, which is also what floats over Settings, kept small,
    /// with Open Settings right under it.
    @ViewBuilder
    private func pairingInProgress(code: String) -> some View {
        VStack(spacing: theme.space.md) {
            PairingCodeView(pictureInPicture: setup.pictureInPicture)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxHeight: 110)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel("Pairing code \(code.map(String.init).joined(separator: " "))")

            Button {
                setup.openSettings()
            } label: {
                Label("Open Settings", systemImage: "gear")
            }
            .buttonStyle(CapsuleButtonStyle(kind: .primary))

            Button("Cancel Pairing") { setup.cancelPairing() }
                .buttonStyle(CapsuleButtonStyle(kind: .quiet))
        }
    }

    private var pairingFooter: String {
        switch setup.pairing {
        case .showing(let code, true):
            return "Settings is asking for the code. Type \(PairingCodePictureInPicture.spaced(code)) there, then come back."
        case .showing:
            return "In Settings, go to Privacy & Security, then Developer Mode, tap Pair with crate, and type this code. It stays on screen over Settings."
        default:
            return setup.canPairOnDevice
                ? "crate pairs with this iPhone itself, so no computer is needed. A pairing file from StikDebug, idevice_pair or iloader works too."
                : "Pairing on the iPhone needs iOS 27. Make a pairing file on a computer with idevice_pair or iloader, then pick it here."
        }
    }

    // MARK: - 2. LocalDevVPN

    private var vpnSection: some View {
        SectionCard("2. Connect", systemImage: "network", footer: vpnFooter) {
            StepStatus(title: "LocalDevVPN", done: setup.tunnel == .up, status: tunnelStatus)

            if setup.tunnel != .up {
                Hairline()
                Button(LocalDevVPN.isInstalled ? "Connect LocalDevVPN" : "Get LocalDevVPN",
                       systemImage: "network.badge.shield.half.filled") {
                    setup.connectVPN()
                }
                .buttonStyle(CapsuleButtonStyle(kind: .primary))
            }

            Hairline()

            Button("Check Again", systemImage: "arrow.clockwise") {
                Task { await setup.checkTunnel() }
            }
            .buttonStyle(CapsuleButtonStyle(kind: .secondary))
            .disabled(setup.tunnel == nil)
        }
    }

    private var vpnFooter: String {
        setup.tunnel == .localNetworkDenied
            ? "crate needs Local Network access to reach LocalDevVPN. Turn it on in Settings > Privacy & Security > Local Network."
            : "LocalDevVPN, free on the App Store, lets crate reach this iPhone's own debugging service. Without Wi-Fi, turn on cellular data, connect it, then turn on Airplane Mode."
    }

    private var tunnelStatus: String {
        switch setup.tunnel {
        case nil: "Checking…"
        case .up: "Connected"
        case .localNetworkDenied: "Local Network Off"
        case .down: "Not Connected"
        }
    }

    // MARK: - 3. Disk image

    private var diskImageSection: some View {
        SectionCard("3. Prepare", systemImage: "externaldrive", footer: prepareFooter) {
            switch setup.preparation {
            case .idle:
                StepStatus(title: "Developer Disk Image", done: false, status: "Not Checked")
                Button("Prepare Now", systemImage: "externaldrive.badge.checkmark") { setup.prepare() }
                    .buttonStyle(CapsuleButtonStyle(kind: .primary))
                    // One helper at a time: not while JIT is being turned on,
                    // at launch say, which mounts the disk image itself.
                    .disabled(!setup.isReady || jit.isTurningOn)

            case .working:
                HStack(spacing: theme.space.md) {
                    Text("Developer Disk Image")
                        .font(theme.type.body)
                        .foregroundStyle(theme.color.textPrimary)
                    Spacer(minLength: theme.space.sm)
                    ProgressView()
                        .tint(theme.color.accent)
                }
                .frame(minHeight: 44)

            case .ready:
                StepStatus(title: "Developer Disk Image", done: true, status: "Ready")

            case .failed(let message):
                StepStatus(title: "Developer Disk Image", done: false, status: "Didn't Work")
                Text(message)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.warning)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try Again", systemImage: "arrow.clockwise") { setup.prepare() }
                    .buttonStyle(CapsuleButtonStyle(kind: .secondary))
                    .disabled(!setup.isReady || jit.isTurningOn)
            }
        }
    }

    private var prepareFooter: String {
        "Apple's developer disk image, which turning JIT on mounts by itself. It downloads once and stays mounted until the iPhone restarts. If it keeps failing, restart the iPhone."
    }
}

/// A step's name and where it stands, with a check once it's done.
private struct StepStatus: View {
    let title: String
    let done: Bool
    let status: String

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.space.md) {
            Text(title)
                .font(theme.type.body)
                .foregroundStyle(theme.color.textPrimary)
            Spacer(minLength: theme.space.md)
            HStack(alignment: .firstTextBaseline, spacing: theme.space.xs) {
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(theme.type.subhead)
                        .foregroundStyle(theme.color.success)
                        .accessibilityHidden(true)
                }
                Text(status)
                    .font(theme.type.subhead.weight(.medium))
                    .foregroundStyle(done ? theme.color.success : theme.color.textSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
