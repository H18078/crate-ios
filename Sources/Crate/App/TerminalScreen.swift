// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The machine's serial console, filling the screen.
///
/// Everything before this — JIT, installing — has already happened: when this
/// is shown there is a machine on disk and a code region to run it in.
struct TerminalScreen: View {
    @Environment(JITSession.self) private var jit
    @Environment(MachineStore.self) private var store
    @Environment(MachineRunner.self) private var runner

    @State private var machine: Machine?
    @State private var started = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            console
            statusLine
        }
        .task {
            machine = store.machines.first
            startWhenReady()
        }
        .onChange(of: jit.state) { startWhenReady() }
        .onChange(of: runner.phase) {
            if !runner.isRunning { started = false }
        }
    }

    @ViewBuilder
    private var console: some View {
        if runner.isRunning {
            ConsoleView(bridge: runner.console)
                .ignoresSafeArea(.container, edges: .bottom)
        } else {
            ProgressView()
                .tint(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Only what's wrong goes over the console; when it's running and nothing
    /// is, the screen is the guest's.
    @ViewBuilder
    private var statusLine: some View {
        if let line = status {
            HStack(spacing: 8) {
                Text(line)
                    .font(.caption.monospaced())
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                if case .failed = runner.phase {
                    Button("Start Again") { startWhenReady() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.55))
        }
    }

    private var status: String? {
        switch runner.phase {
        case .starting: return "starting the machine…"
        case .failed(let text), .stopped(let text): return text
        case .idle, .running: return nil
        }
    }

    private func startWhenReady() {
        guard !started, !runner.isRunning, let machine else { return }
        guard jit.isOn, let region = jit.region else { return }
        started = true
        runner.start(machine, region: region)
    }
}
