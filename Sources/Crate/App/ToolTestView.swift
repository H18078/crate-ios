// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The exact call the agent will make, made by hand.
///
/// A model's tool call will be `runner.agent.bash(command)` — a command in, its
/// output back, no terminal drawn. This sheet runs that same call, so the path
/// can be proved on a device before any of the model's own code exists: if a
/// command comes back here with its output and exit status, the tool works.
struct ToolTestView: View {
    let agent: AgentChannel

    @Environment(\.dismiss) private var dismiss
    @State private var command = "uname -a; id; echo $((6 * 7))"
    @State private var output: String?
    @State private var failure: String?
    @State private var running = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Command", text: $command, axis: .vertical)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(2...6)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Command")
                } footer: {
                    Text("Runs as bash -lc in the machine, the way a tool call will.")
                }

                Section {
                    Button {
                        Task { await go() }
                    } label: {
                        HStack {
                            Text(running ? "Running…" : "Run in the Machine")
                            if running {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(running || command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let failure {
                    Section("Error") {
                        Text(failure)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.red)
                    }
                }

                if let output {
                    Section("Result") {
                        Text(output)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("Bash Tool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    @MainActor
    private func go() async {
        running = true
        failure = nil
        output = nil
        let started = Date()
        do {
            let result = try await agent.bash(command)
            output = Self.text(result, milliseconds: Int(Date().timeIntervalSince(started) * 1000))
        } catch {
            failure = String(describing: error)
        }
        running = false
    }

    /// What a tool would hand back: stdout, stderr, how it ended, how long.
    private static func text(_ result: AgentChannel.Result, milliseconds: Int) -> String {
        var text = String(decoding: result.stdout, as: UTF8.self)
        let error = String(decoding: result.stderr, as: UTF8.self)
        if !error.isEmpty { text += (text.isEmpty ? "" : "\n") + "[stderr]\n" + error }
        text += "\n[exit \(result.status) · \(milliseconds) ms"
        if result.truncated { text += " · truncated" }
        text += "]"
        return text
    }
}
