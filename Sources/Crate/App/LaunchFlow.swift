// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The way in, in the order it happens: JIT, then the install page when
/// nothing is installed, then the machine's console.
///
/// The JIT step is the original one. On a first launch, with no pairing yet,
/// the Set Up JIT flow opens by itself; once that's done, every later launch
/// turns JIT on in the background, exactly as crate always has, and the app
/// goes straight past it to whatever comes next.
struct LaunchFlow: View {
    @Environment(JITSession.self) private var jit
    @Environment(MachineStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.jitAtLaunch) private var jitAtLaunch = true
    @AppStorage(SettingsKey.jitMethod) private var jitMethod = JITMethod.standard.rawValue
    @State private var didLaunch = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
        .background { JITClaimOverlayHost(jit: jit) }
        .sheet(isPresented: Bindable(jit).showingSetup) {
            JITSetupView()
                .environment(jit)
        }
        .task { firstLaunch() }
        .onChange(of: jit.state, initial: true) { launchSettled() }
        .onChange(of: scenePhase) { if scenePhase == .active { jit.cameToFront() } }
    }

    @ViewBuilder
    private var content: some View {
        if case .checking = jit.state {
            ProgressView()
                .tint(.white)
        } else if !jit.isOn {
            jitOff
        } else if store.machines.isEmpty {
            InstallScreen(onShowHome: {})
        } else {
            TerminalScreen()
        }
    }

    /// What's behind the Set Up JIT sheet, and what's left if it's dismissed
    /// without turning JIT on. No machine starts without it: the engine has
    /// nothing to run the guest's code in.
    private var jitOff: some View {
        VStack(spacing: 14) {
            Image(systemName: "bolt.horizontal.circle")
                .font(.system(size: 52))
                .foregroundStyle(.white)
            Text("JIT Is Off")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
            Text(jit.problem ?? "crate runs the machine's code with JIT, and turning that on needs a debugger to attach to crate. Set it up once: after that crate turns it on by itself every time it opens.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Set Up JIT") { jit.showingSetup = true }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
            Button("Try Again") {
                Task {
                    await jit.turnOn(JITMethod(rawValue: jitMethod) ?? .standard, interactive: true)
                }
            }
            .foregroundStyle(.white)
        }
        .padding(32)
    }

    /// A first launch has no pairing: the original Set Up JIT flow opens by
    /// itself, rather than waiting to be found.
    private func firstLaunch() {
        if !jit.isOn, !jit.isPaired, store.machines.isEmpty { jit.showingSetup = true }
    }

    /// Once the launch's own JIT check settles and nothing is attached, JIT is
    /// turned on with the method the pairing was made with, without asking:
    /// that's what makes opening the app enough after the first time.
    private func launchSettled() {
        guard !didLaunch, jit.state != .checking else { return }
        didLaunch = true
        if !jit.isOn, jit.state == .off(.noDebugger), jitAtLaunch {
            Task {
                await jit.turnOn(JITMethod(rawValue: jitMethod) ?? .standard, interactive: false)
            }
        }
    }
}
