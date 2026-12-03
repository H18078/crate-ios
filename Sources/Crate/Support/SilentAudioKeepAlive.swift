// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation

/// Plays silence through an audio session so iOS keeps crate running when it
/// isn't in front: `UIBackgroundModes` has `audio`, and an app that is playing
/// is not suspended.
///
/// Three things ask for it: Settings' "Keep Running in Background", JIT
/// pairing, and an image install. It plays while any of them does; more than
/// one can ask at once. The audio is a zeroed buffer on a loop, mixed with
/// whatever else is playing, so nothing is heard.
@MainActor
final class SilentAudioKeepAlive {
    static let shared = SilentAudioKeepAlive()

    /// Settings > Background: on for as long as the switch is. The switch is
    /// the persisted value (@AppStorage); this is the runtime copy RootView
    /// applies at launch and whenever it changes.
    private(set) var isEnabled = false
    /// JIT pairing: on from advertising until pairing ends or crate is back in
    /// front.
    private(set) var isPairing = false
    /// An image install: on from Install until it finishes, fails or is
    /// cancelled.
    private(set) var isInstalling = false

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var interruption: NSObjectProtocol?

    private init() {
        // A call or Siri stops the engine, and it doesn't start again by
        // itself. Start a fresh one when iOS says the interruption is over, if
        // anyone still wants the silence.
        interruption = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in self?.interrupted(type) }
        }
    }

    /// Settings > Background. Also called when crate comes back in front, to
    /// start a stopped engine again.
    func setEnabled(_ on: Bool) {
        isEnabled = on
        update()
    }

    /// JIT pairing, which needs the silence whether the switch is on or not.
    func setPairing(_ on: Bool) {
        isPairing = on
        update()
    }

    /// An image install, which keeps downloading and unpacking whether the
    /// switch is on or not.
    func setInstalling(_ on: Bool) {
        isInstalling = on
        update()
    }

    /// The silence plays while any of them asks for it.
    private func update() {
        if isEnabled || isPairing || isInstalling {
            start()
        } else {
            stop()
        }
    }

    private func start() {
        if engine?.isRunning == true { return }
        // An engine that stopped (a route change, say) doesn't start again by
        // itself, so take it down and make a new one.
        if engine != nil { teardown() }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            AppLog.write("background: couldn't use the audio session (\(error.localizedDescription))")
            return
        }
        let audioEngine = AVAudioEngine()
        let audioPlayer = AVAudioPlayerNode()
        audioEngine.attach(audioPlayer)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100) else {
            AppLog.write("background: couldn't make the silence buffer")
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        buffer.frameLength = buffer.frameCapacity  // zeroed: silence
        audioEngine.connect(audioPlayer, to: audioEngine.mainMixerNode, format: format)
        do {
            try audioEngine.start()
        } catch {
            AppLog.write("background: couldn't play silence to stay running (\(error.localizedDescription))")
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        audioPlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        audioPlayer.play()
        engine = audioEngine
        player = audioPlayer
        AppLog.write("background: playing silence to stay running")
    }

    private func stop() {
        guard engine != nil || player != nil else { return }
        teardown()
        AppLog.write("background: stopped")
    }

    private func teardown() {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func interrupted(_ type: AVAudioSession.InterruptionType) {
        switch type {
        case .began:
            player?.stop()
            engine?.stop()
            player = nil
            engine = nil
        case .ended:
            update()
        @unknown default:
            break
        }
    }
}
