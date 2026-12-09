// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CrateEngine
import SwiftUI

/// The whole app: a terminal onto one Debian machine. The image is installed
/// on the first launch, from the image repository, and the machine starts as
/// soon as JIT is on.
///
/// No desktop, no display, no keyboard or tablet: the guest's serial console
/// is the screen, and typing goes to it.
struct TerminalScreen: View {
    @Environment(JITSession.self) private var jit
    @Environment(MachineStore.self) private var store
    @Environment(MachineRunner.self) private var runner
    @Environment(Installer.self) private var installer
    @Environment(\.scenePhase) private var scenePhase

    /// The image this app installs; the repository's catalog lists it.
    static let imageID = "debian-minimal"

    /// The account cloud-init makes in the guest, and its password: shown
    /// once at the login prompt, and kept for the next launches.
    @AppStorage("owner.password") private var password = ""
    @State private var machine: Machine?
    @State private var note: String?
    @State private var hint: String?
    @State private var started = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            console
            banner
        }
        .background { JITClaimOverlayHost(jit: jit) }
        .sheet(isPresented: Bindable(jit).showingSetup) {
            JITSetupView()
                .environment(jit)
        }
        .task { await prepare() }
        .onChange(of: installer.phase) { installed() }
        .onChange(of: jit.state) { startWhenReady() }
        .onChange(of: runner.phase) { if !runner.isRunning { started = false } }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                jit.cameToFront()
                startWhenReady()
            }
        }
    }

    // MARK: - The screen

    @ViewBuilder
    private var console: some View {
        if runner.isRunning {
            ConsoleView(bridge: runner.console)
                .ignoresSafeArea(.container, edges: .bottom)
        } else {
            VStack(spacing: 14) {
                ProgressView()
                    .tint(.white)
                Text(note ?? "Starting…")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// One line over the terminal while something is happening: the install's
    /// progress, the login it will ask for, why the machine stopped.
    @ViewBuilder
    private var banner: some View {
        if let line = status {
            HStack(spacing: 10) {
                Text(line)
                    .font(.caption.monospaced())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Spacer(minLength: 0)
                if !jit.isOn {
                    Button("Turn on JIT") {
                        Task { await jit.turnOn(.standard, interactive: true) }
                    }
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .tint(.white.opacity(0.2))
                } else if case .failed = runner.phase, machine != nil {
                    Button("Start again") { startWhenReady() }
                        .font(.caption.bold())
                        .buttonStyle(.borderedProminent)
                        .tint(.white.opacity(0.2))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.55))
        }
    }

    private var status: String? {
        switch installer.phase {
        case .downloading(let done, let total):
            return "downloading the image, \(Self.percent(done, of: total))"
        case .unpacking(let done, let total):
            return "unpacking the disk, \(Self.percent(done, of: total))"
        case .finishing:
            return "finishing the install…"
        case .failed(let text):
            return text
        default:
            break
        }
        switch runner.phase {
        case .starting:
            return hint ?? "starting the machine…"
        case .running:
            return hint
        case .failed(let text), .stopped(let text):
            return text
        default:
            break
        }
        return note
    }

    private static func percent(_ done: Int64, of total: Int64) -> String {
        guard total > 0 else { return "0%" }
        return "\(Int(Double(done) / Double(total) * 100))%"
    }

    // MARK: - Getting a machine to run

    /// The image, if it isn't here yet; then the machine.
    private func prepare() async {
        if let saved = store.machines.first, GuestFiles(for: saved).missing.isEmpty {
            machine = saved
            startWhenReady()
            return
        }
        guard case .idle = installer.phase else { return }
        do {
            let catalog = try await Catalog.fetch()
            guard let image = catalog.images.first(where: { $0.id == Self.imageID })
                ?? catalog.images.first else {
                note = "The image repository lists no image to install."
                return
            }
            installer.install(image, memoryGB: 2, diskGB: 4, owner: seed(), into: store)
        } catch {
            note = error.localizedDescription
        }
    }

    private func installed() {
        switch installer.phase {
        case .done(let made):
            machine = made
            startWhenReady()
        case .failed(let text):
            note = text
        default:
            break
        }
    }

    /// Starts the machine once there is one and the code region is ready.
    /// Without JIT there is nothing to run: the banner offers to turn it on.
    private func startWhenReady() {
        guard !started, !runner.isRunning, let machine, jit.isOn, let region = jit.region else { return }
        started = true
        runner.start(machine, region: region)
        if !password.isEmpty {
            hint = "login: crate   password: \(password)"
            Task {
                try? await Task.sleep(for: .seconds(25))
                hint = nil
            }
        }
    }

    private func seed() -> SeedDisk {
        if password.isEmpty {
            password = String(format: "crate-%04d", Int.random(in: 1000...9999))
        }
        return SeedDisk(user: "crate", password: password, hostname: "crate",
                        timeZone: TimeZone.current.identifier, vendorData: nil)
    }
}
