// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// A VM, full screen. With JIT on it boots in crate and shows its console, a
/// terminal on the serial port. Without JIT it offers to turn it on.
///
/// While the VM runs, the console takes the whole display: no bar, no status
/// bar, and one floating button (MachineMenuButton) whose menu has what the bar
/// has. Its menu leaves full screen for the bar, whose overflow menu goes back;
/// each start opens full screen again.
struct MachineScreen: View {
    let machine: Machine

    @Environment(MachineStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(JITSession.self) private var jit
    @Environment(MachineRunner.self) private var runner
    @AppStorage(SettingsKey.jitMethod) private var jitMethod = JITMethod.standard.rawValue

    @State private var confirmingStop = false
    /// Full screen rather than the bar, while the VM runs (`isFullScreen`).
    @State private var fullScreen = true
    /// `boot` has run once for this screen.
    @State private var bootAttempted = false
    /// How many times the hinge has opened or closed further.
    @State private var folds = 0
    /// iPhone Duo is open: its inner display is the one in use.
    @State private var isOpen = false
    /// For ConsoleView: raised once each fold into the laptop posture.
    @State private var keyboardRequests = 0
    /// Folded like a laptop, as the console last saw: the console then runs on
    /// under the keyboard, for its key row below the fold (ConsoleHost).
    @State private var foldedLikeLaptop = false
    @State private var keyboardRaisedAtFold: Int?
    /// Debug builds pretending JIT is on have no code region to run in: they
    /// walk through a pretend boot instead.
    @State private var pretendRunning = false

    private var isThisMachine: Bool { runner.machineID == machine.id }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if isFullScreen { menuButton }
                }
                .background(Color.black.ignoresSafeArea())
                .modifier(MachineTitle(title: "\(machine.name) \(machine.version)"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .toolbar(isFullScreen ? .hidden : .automatic, for: .navigationBar)
                .statusBarHidden(isFullScreen)
                // The home indicator fades after a moment, as over a video.
                .persistentSystemOverlays(isFullScreen ? .hidden : .automatic)
                .confirmationDialog("Stop \(machine.name)?", isPresented: $confirmingStop,
                                    titleVisibility: .visible) {
                    Button("Stop VM", role: .destructive) { stop() }
                } message: {
                    Text("Anything not saved in \(machine.name) is lost.")
                }
        }
        .preferredColorScheme(.dark)
        // A VM that stopped, from here or by its guest shutting down, goes
        // back to Home. One that failed stays, to say what went wrong. One
        // whose guest restarted starts again here (MachineRunner).
        .onChange(of: runner.phase) { _, phase in
            guard isThisMachine else { return }
            if case .stopped = phase { dismiss() }
        }
        .modifier(FollowsHinge(folds: $folds, isOpen: $isOpen))
        .task(id: jit.isOn) { boot() }
        .sheet(isPresented: Bindable(jit).showingSetup) {
            JITSetupView()
                .environment(jit)
                .preferredColorScheme(nil)
        }
    }

    private var isRunning: Bool {
        (isThisMachine && runner.isRunning) || pretendRunning
    }

    /// Full screen applies while the VM runs, and once it has stopped, on the
    /// way back to Home, so the bar doesn't flash in as the screen goes. The
    /// screens for JIT being off and for a failure keep the bar, with Close.
    private var isFullScreen: Bool { fullScreen && (isRunning || hasStopped || isAboutToBoot) }

    /// The screen is opening with JIT on and hasn't booted yet (`boot` runs
    /// once it's up): full screen already, so the bar doesn't flash in as it
    /// slides up.
    private var isAboutToBoot: Bool { jit.isOn && !bootAttempted }

    private var hasStopped: Bool {
        guard isThisMachine, case .stopped = runner.phase else { return false }
        return true
    }

    /// The system's toolbar, so it goes where iOS puts bars: along the top on
    /// most iPhones, down the side on iPhone Duo's outer display and its inner
    /// one in landscape. Stop (confirmed, since the VM loses whatever its guest
    /// hasn't saved) or Close comes first, as navigation does; the rest is in
    /// the overflow menu. Going back to full screen is always in it.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isRunning {
            ToolbarItem(placement: .cancellationAction) {
                Button("Stop", systemImage: "stop.fill") { confirmingStop = true }
            }
            if #available(iOS 27.0, *) {
                ToolbarOverflowMenu { fullScreenButton }
            } else {
                ToolbarItem(placement: .secondaryAction) { fullScreenButton }
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
        }
    }

    private var fullScreenButton: some View {
        Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
            withAnimation { fullScreen = true }
        }
    }

    /// Full screen's one control, in a corner of the safe area or, with
    /// iPhone Duo folded like a laptop, of the part of it above the fold,
    /// where the console is.
    private var menuButton: some View {
        GeometryReader { proxy in
            let open = Self.aboveFold(in: proxy, after: folds)
            MachineMenuButton(area: open ?? CGRect(origin: .zero, size: proxy.size)) {
                menuItems
            }
        }
    }

    /// What the bar has, in full screen's menu. A menu from a button near the
    /// bottom lists them upwards, so Stop is furthest from the finger there.
    @ViewBuilder
    private var menuItems: some View {
        Button("Exit Full Screen", systemImage: "arrow.down.right.and.arrow.up.left") {
            withAnimation { fullScreen = false }
        }
        Divider()
        Button("Stop VM", systemImage: "stop.fill", role: .destructive) { confirmingStop = true }
    }

    @ViewBuilder
    private var content: some View {
        if !jit.isOn {
            centered { needsJIT }
        } else if jit.region == nil {
            if pretendRunning {
                console
            } else {
                pretendBoot
            }
        } else if isThisMachine {
            switch runner.phase {
            case .idle, .starting, .running:
                console
            case .stopped:
                // Back to Home (onChange of the phase).
                Color.black
            case .failed(let message):
                centered { failed(message) }
            }
        } else if runner.isRunning {
            centered {
                Text("Another VM is running. Stop it first: crate runs one VM at a time.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        } else {
            centered { ProgressView().controlSize(.large) }
        }
    }

    /// The console. With iPhone Duo folded like a laptop it sits above the
    /// fold, and the keyboard comes up below it as the iPhone folds; put
    /// away, it stays away until the next fold.
    private var console: some View {
        GeometryReader { proxy in
            let open = Self.aboveFold(in: proxy, after: folds)
            ConsoleView(bridge: runner.console, keyboardRequests: keyboardRequests,
                        openHeight: open?.height,
                        keysTop: Self.laptopFold(in: proxy, after: folds)?.maxY)
                .onChange(of: open, initial: true) { _, open in
                    foldedLikeLaptop = open != nil
                    Self.log(open, in: proxy.size)
                    if open != nil, keyboardRaisedAtFold != folds {
                        keyboardRaisedAtFold = folds
                        keyboardRequests += 1
                    }
                }
        }
        .ignoresSafeArea(.keyboard, edges: foldedLikeLaptop ? .bottom : [])
    }

    /// With iPhone Duo half open like a laptop (the fold across the view),
    /// the part above the fold, where the console goes, the keyboard below.
    /// Nil otherwise, including half open like a book: then it spans the fold,
    /// the smaller change. `folds` is read so this is asked again each time the
    /// hinge moves.
    private static func aboveFold(in proxy: GeometryProxy, after folds: Int) -> CGRect? {
        // With the keyboard up the view may already end above it.
        laptopFold(in: proxy, after: folds).map {
            CGRect(x: 0, y: 0, width: proxy.size.width, height: min($0.minY, proxy.size.height))
        }
    }

    /// The fold itself, across the view, with iPhone Duo half open like a
    /// laptop; nil otherwise.
    private static func laptopFold(in proxy: GeometryProxy, after folds: Int) -> CGRect? {
        guard #available(iOS 27.1, *) else { return nil }
        for fold in proxy.reservedRegions(kind: .division) where fold.isActive {
            let frame = fold.frame
            if frame.width > frame.height, frame.minY > proxy.size.height / 4 {
                return frame
            }
        }
        return nil
    }

    /// The fold, for the log: the simulator can't fold, so a fold on the
    /// device is checked from there.
    private static func log(_ open: CGRect?, in size: CGSize) {
        AppLog.write(open.map { "fold: \(Int($0.height)) of \(Int(size.height)) pt above it" }
                     ?? "fold: none across, \(Int(size.width))x\(Int(size.height)) pt")
    }

    private func centered(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(24)
            .frame(maxWidth: 380)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var needsJIT: some View {
        VStack(spacing: 14) {
            Image(systemName: "bolt.slash.fill")
                .font(.system(size: 44))
                .foregroundStyle(.yellow)
            Text("JIT Is Off")
                .font(.title2.bold())
            Text("crate needs JIT to run \(machine.name). Turn it on, then the VM starts.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                Task { await jit.turnOn(JITMethod(rawValue: jitMethod) ?? .standard) }
            } label: {
                if jit.isTurningOn {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    Label("Turn On JIT", systemImage: "bolt.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(jit.isTurningOn)
        }
        .padding(24)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    /// What went wrong, if the VM failed, with Start Again.
    private func failed(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                fullScreen = true
                boot()
            } label: {
                Label("Start Again", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
        }
    }

    /// Debug builds pretending JIT is on: a pretend boot, then the console.
    private var pretendBoot: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text("Starting \(machine.name)…")
                .font(.headline)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func boot() {
        guard jit.isOn else { return }
        bootAttempted = true
        guard let region = jit.region else {
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                #if DEBUG
                runner.console.pretend("\r\nDebian GNU/Linux 13 debian ttyAMA0\r\n\r\ndebian login: ")
                #endif
                withAnimation { pretendRunning = true }
            }
            return
        }
        // Already running this VM (the screen reopened), or another one.
        guard !runner.isRunning else { return }
        runner.start(machine, region: region)
        store.markStarted(machine)
    }

    /// The console is the whole VM: nothing else to save before stopping.
    private func stop() {
        if pretendRunning {
            pretendRunning = false
            dismiss()
            return
        }
        runner.stop()
    }
}

/// Follows iPhone Duo's hinge: counts its changes, so what reads the reserved
/// regions is asked again as the fold comes and goes, and says whether it's
/// open.
private struct FollowsHinge: ViewModifier {
    @Binding var folds: Int
    @Binding var isOpen: Bool

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.modifier(HingeReader(folds: $folds, isOpen: $isOpen))
        } else {
            content
        }
    }
}

@available(iOS 27.1, *)
private struct HingeReader: ViewModifier {
    @Binding var folds: Int
    @Binding var isOpen: Bool
    @State private var status: DeviceHinge.Status?

    func body(content: Content) -> some View {
        content.onHingeChange { _, new in
            // No hinge means this view stopped getting updates as it moves,
            // not that the hinge went: compared with the last one there was.
            guard let hinge = new.hinge, hinge.status != status else { return }
            status = hinge.status
            isOpen = hinge.status != .closed
            AppLog.write("hinge: \(hinge.status)")
            folds += 1
        }
    }
}

/// The VM's name as the title, except where iOS puts the bars down the side,
/// on iPhone Duo: a title there is a strip of its own across the top, height
/// the console needs more.
private struct MachineTitle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.modifier(TitleUnlessBarsVertical(title: title))
        } else {
            content.navigationTitle(title)
        }
    }
}

@available(iOS 27.1, *)
private struct TitleUnlessBarsVertical: ViewModifier {
    let title: String
    @Environment(\.toolbarVerticalEdge) private var verticalEdge

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .toolbar(removing: verticalEdge == nil ? nil : .title)
    }
}
