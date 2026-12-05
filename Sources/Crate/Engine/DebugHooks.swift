// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG
import Foundation

/// Debug builds only: a running VM driven from a Mac, which can read and write
/// the app's container (devicectl) but can't type. Every second it looks in
/// `Library/Caches/debug/`:
///
/// - `command.txt`: its text is typed into the serial console.
///
/// Each request file is removed once it's done.
@MainActor
final class DebugHooks {
    nonisolated static let folder = URL.cachesDirectory.appendingPathComponent("debug")
    private var timer: Timer?

    func start(console: ConsoleBridge) {
        stop()
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Self.poll(console: console)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private nonisolated static func poll(console: ConsoleBridge) {
        let files = FileManager.default
        let command = folder.appendingPathComponent("command.txt")
        if let text = try? Data(contentsOf: command) {
            try? files.removeItem(at: command)
            console.send(ArraySlice(text))
        }
    }
}
#endif
