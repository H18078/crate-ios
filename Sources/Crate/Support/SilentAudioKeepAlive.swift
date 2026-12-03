// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import Foundation
import UIKit

/// Keeps crate running with a looped silent buffer while the Settings switch
/// wants it out of front, or while pairing/installing. The session is
/// prewarmed in front; playback pauses there, keeping the session warm. Other
/// audio mixes in.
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
    private var mediaReset: NSObjectProtocol?
    private var lockObservers: [NSObjectProtocol] = []

    private var configured = false
    private var active = false
    private var watchdog: Timer?
    private var retry: Task<Void, Never>?
    private var retries = 0
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private init() {
        interruption = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in self?.interrupted(type) }
        }
        mediaReset = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.mediaServicesReset() }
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
        if (!foreground || locked), retry != nil { beginBackgroundTask() }
        update()
    }

    private func setLocked(_ locked: Bool) {
        guard self.locked != locked else { return }
        self.locked = locked
        if locked, retry != nil { beginBackgroundTask() }
        update()
    }

    // MARK: - Policy

    private var wanted: Bool { isEnabled || isPairing || isInstalling }

    private var shouldPlay: Bool {
        isPairing || isInstalling || (isEnabled && (!inFront || locked))
    }

    private func update() {
        guard wanted else {
            teardown(deactivate: true)
            return
        }
        guard prewarm() else {
            scheduleRetry()
            return
        }
        if shouldPlay {
            start()
        } else {
            teardown(deactivate: false)
        }
    }

    // MARK: - Session and engine

    @discardableResult
    private func prewarm() -> Bool {
        let session = AVAudioSession.sharedInstance()
        if !configured {
            do {
                try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
                configured = true
            } catch {
                AppLog.write("background: couldn't configure the audio session (\(error.localizedDescription))")
                return false
            }
        }
        if !active {
            do {
                try session.setActive(true)
                active = true
            } catch {
                AppLog.write("background: couldn't activate the audio session (\(error.localizedDescription))")
                return false
            }
        }
        return true
    }

    private func start() {
        guard prewarm() else {
            scheduleRetry()
            return
        }
        if engine?.isRunning == true, player?.isPlaying == true { return }
        if engine != nil || player != nil { teardown(deactivate: false) }

        let audioEngine = AVAudioEngine()
        let audioPlayer = AVAudioPlayerNode()
        audioEngine.attach(audioPlayer)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100) else {
            AppLog.write("background: couldn't make the silence buffer")
            return
        }
        buffer.frameLength = buffer.frameCapacity  // zeroed: silence
        audioEngine.connect(audioPlayer, to: audioEngine.mainMixerNode, format: format)
        do {
            try audioEngine.start()
        } catch {
            AppLog.write("background: couldn't play silence to stay running (\(error.localizedDescription))")
            active = false
            scheduleRetry()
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
        startWatchdog()
        endBackgroundTask()
        retry?.cancel()
        retry = nil
        retries = 0
        // A prewarmed session can be reclaimed without an interruption.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            Task { @MainActor in self?.checkPlayback() }
        }
    }

    /// Stops playback; with `deactivate` also releases the session.
    private func teardown(deactivate: Bool) {
        watchdog?.invalidate()
        watchdog = nil
        endBackgroundTask()
        retry?.cancel()
        retry = nil
        retries = 0
        if let configuration {
            NotificationCenter.default.removeObserver(configuration)
            self.configuration = nil
        }
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        if deactivate {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
    }

    // MARK: - Recovery

    private func startWatchdog() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkPlayback() }
        }
    }

    private func checkPlayback() {
        guard shouldPlay else { return }
        guard engine?.isRunning != true || player?.isPlaying != true else { return }
        AppLog.write("background: keep-alive stopped; restarting")
        active = false
        teardown(deactivate: false)
        update()
    }

    private func scheduleRetry() {
        guard wanted, retry == nil else { return }
        retries += 1
        let delay = min(60, 5 * pow(2, Double(retries - 1)))
        if !inFront || locked { beginBackgroundTask() }
        retry = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.retry = nil
            self.update()
        }
    }

    /// One short task for a failed start out of front; ended on success or
    /// expiration, never looped.
    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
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
            teardown(deactivate: false)
        case .ended:
            update()
        @unknown default:
            break
        }
    }

    private func engineConfigurationChanged() {
        guard wanted else { return }
        active = false
        teardown(deactivate: false)
        update()
    }

    private func mediaServicesReset() {
        configured = false
        active = false
        teardown(deactivate: false)
        guard wanted else { return }
        update()
    }
}
