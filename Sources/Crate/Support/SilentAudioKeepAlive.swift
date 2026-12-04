// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import UIKit

/// Keeps crate running with a looped silent buffer. With the Settings switch
/// on, the session is only prewarmed in front; the silence plays out of front
/// or while locked. Pairing and installing play regardless. Other audio mixes.
@MainActor
final class SilentAudioKeepAlive {
    static let shared = SilentAudioKeepAlive()

    private(set) var isEnabled = false
    private(set) var isPairing = false
    private(set) var isInstalling = false

    private var inFront = true
    private var locked = false

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var interruption: NSObjectProtocol?
    private var configuration: NSObjectProtocol?
    private var lockObservers: [NSObjectProtocol] = []
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private var configured = false
    private var active = false

    private init() {
        interruption = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in self?.interrupted(type) }
        }
        lockObservers = [
            NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataWillBecomeUnavailableNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.setLocked(true) }
            },
            NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.setLocked(false) }
            },
        ]
        locked = !UIApplication.shared.isProtectedDataAvailable
    }

    // MARK: - Inputs

    func setEnabled(_ on: Bool) {
        isEnabled = on
        update()
    }

    func setPairing(_ on: Bool) {
        isPairing = on
        update()
    }

    func setInstalling(_ on: Bool) {
        isInstalling = on
        update()
    }

    func setForeground(_ foreground: Bool) {
        guard inFront != foreground else { return }
        inFront = foreground
        update()
    }

    private func setLocked(_ locked: Bool) {
        guard self.locked != locked else { return }
        self.locked = locked
        update()
    }

    // MARK: - Policy

    private var wanted: Bool { isEnabled || isPairing || isInstalling }

    private var shouldPlay: Bool {
        isPairing || isInstalling || (isEnabled && (!inFront || locked))
    }

    private func update() {
        guard wanted else {
            stop()
            return
        }
        guard prewarm() else { return }
        if shouldPlay {
            start()
        } else {
            pause()
        }
    }

    // MARK: - Session and engine

    @discardableResult
    private func prewarm() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            if !configured {
                try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
                configured = true
            }
            if !active {
                try session.setActive(true)
                active = true
            }
            return true
        } catch {
            AppLog.write("background: couldn't use the audio session (\(error.localizedDescription))")
            return false
        }
    }

    private func start() {
        guard prewarm() else { return }
        if engine?.isRunning == true, player?.isPlaying == true { return }
        beginBackgroundTask()
        defer { endBackgroundTask() }
        if engine != nil || player != nil { stopEngine() }

        let audioEngine = AVAudioEngine()
        let audioPlayer = AVAudioPlayerNode()
        audioEngine.attach(audioPlayer)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100) else {
            AppLog.write("background: couldn't make the silence buffer")
            active = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        buffer.frameLength = buffer.frameCapacity  // zeroed: silence
        audioEngine.connect(audioPlayer, to: audioEngine.mainMixerNode, format: format)
        do {
            try audioEngine.start()
        } catch {
            AppLog.write("background: couldn't play silence to stay running (\(error.localizedDescription))")
            active = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        audioPlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        audioPlayer.play()
        engine = audioEngine
        player = audioPlayer
        configuration = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.AVAudioEngineConfigurationChange, object: audioEngine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.engineConfigurationChanged() }
        }
        AppLog.write("background: playing silence to stay running")
    }

    /// Stops playback but keeps the session prewarmed for the next trip out.
    private func pause() {
        endBackgroundTask()
        stopEngine()
    }

    /// Stops playback and releases the session: nothing wants it any more.
    private func stop() {
        endBackgroundTask()
        let hadEngine = engine != nil || player != nil
        stopEngine()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        active = false
        if hadEngine {
            AppLog.write("background: stopped")
        }
    }

    private func stopEngine() {
        if let configuration {
            NotificationCenter.default.removeObserver(configuration)
            self.configuration = nil
        }
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
    }

    private func engineConfigurationChanged() {
        guard wanted else { return }
        active = false
        stopEngine()
        update()
    }

    // MARK: - Background task

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid,
              UIApplication.shared.applicationState != .active else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Silent audio") { [weak self] in
            Task { @MainActor in self?.endBackgroundTask() }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Notifications

    private func interrupted(_ type: AVAudioSession.InterruptionType) {
        switch type {
        case .began:
            active = false
            stopEngine()
            if wanted { beginBackgroundTask() }
        case .ended:
            update()
            endBackgroundTask()
        @unknown default:
            break
        }
    }
}
