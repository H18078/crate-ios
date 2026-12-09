// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents

/// The model-facing half of the app: one command in the machine, what it
/// printed back.
///
/// Shortcuts, Siri and anything that can run an App Intent call this. The
/// machine is the app's own — its JIT, its disk, its console — so the app
/// comes forward when it runs, and the command goes through the same agent
/// channel the console does: `bash -lc`, in the guest, with its output
/// returned rather than drawn.
struct RunInCrateIntent: AppIntent {
    static let title: LocalizedStringResource = "Run in Crate"
    static let description = IntentDescription(
        "Runs a shell command in Crate's Linux machine and returns what it printed.",
        resultValueName: "Output")
    /// The machine lives in the app's process, so the app comes forward: JIT
    /// and a running VM belong to that process, and can't be had without it.
    static let openAppWhenRun = true

    @Parameter(title: "Command", description: "The shell command to run, as bash -lc.")
    var command: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let runner = CrateRuntime.runner else { throw CrateIntentError.notReady }
        // Opening the app starts the machine; give it the boot.
        let deadline = ContinuousClock.now + .seconds(90)
        while !runner.isRunning, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(250))
        }
        guard runner.isRunning else { throw CrateIntentError.notReady }
        do {
            return .result(value: Self.text(try await runner.agent.bash(command)))
        } catch {
            throw CrateIntentError.failed(String(describing: error))
        }
    }

    /// stdout, then stderr if there was any, then how it ended.
    private static func text(_ result: AgentChannel.Result) -> String {
        var text = String(decoding: result.stdout, as: UTF8.self)
        let error = String(decoding: result.stderr, as: UTF8.self)
        if !error.isEmpty { text += (text.isEmpty ? "" : "\n") + error }
        if result.status != 0 { text += "\n[exit \(result.status)]" }
        if result.truncated { text += "\n[output truncated]" }
        return text
    }
}

enum CrateIntentError: LocalizedError {
    /// No machine yet, or one that hasn't been started this launch.
    case notReady
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notReady:
            "Crate's machine isn't running. Open Crate (with JIT on) and try again."
        case .failed(let text):
            text
        }
    }
}

struct CrateShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RunInCrateIntent(),
            phrases: ["Run \(\.$command) in \(.applicationName)"],
            shortTitle: "Run in Crate",
            systemImageName: "terminal")
    }
}
