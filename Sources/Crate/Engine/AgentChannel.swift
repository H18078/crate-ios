// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CrateEngine
import Foundation

/// The app's end of the guest's `agent` port: runs programs in the VM and
/// brings back their output and exit codes.
///
/// The transport is a virtio console port (`/dev/vport0p1` in the guest),
/// added beside the serial console. It carries bytes, not a terminal: no line
/// discipline, no echo, no prompt to recognise. `crate-agent` in the guest
/// does the fork/exec and answers in the frames below.
///
///     u8 type | u32 length | length bytes        (little-endian)
///
/// Output arrives on the guest's CPU threads, in whatever pieces the guest
/// wrote; frames are reassembled here. Writes go back the same way, and the
/// engine may take fewer bytes than offered, so what it refused waits for
/// `input_ready`.
final class AgentChannel: @unchecked Sendable {
    /// The guest's name for the port: `/sys/class/virtio-ports/` shows it,
    /// and `crate-agent agent` finds it by it.
    static let name = "agent"

    enum Stream: Sendable {
        case stdout
        case stderr
    }

    /// One piece of a program's output, as it arrives.
    struct Output: Sendable {
        var job: UInt32
        var stream: Stream
        var bytes: [UInt8]
    }

    struct Result: Sendable {
        var status: Int32
        var stdout: Data
        var stderr: Data
        /// Output past `outputLimit` was dropped: a runaway program, not a
        /// bug in the transport.
        var truncated: Bool
    }

    enum Failure: Error, CustomStringConvertible {
        /// The machine stopped, or the guest's agent closed the port.
        case closed
        /// The agent refused the request, with its reason.
        case agent(String)
        /// The guest had not opened the port in time: the agent isn't
        /// installed, or isn't running.
        case notReady

        var description: String {
            switch self {
            case .closed: "the guest's agent is not running"
            case .agent(let text): "the guest's agent: \(text)"
            case .notReady: "the guest's agent did not open its port"
            }
        }
    }

    private final class Job {
        let id: UInt32
        var stdout = Data()
        var stderr = Data()
        var truncated = false
        var continuation: CheckedContinuation<Result, Error>?
        var onOutput: (@Sendable (Output) -> Void)?

        init(id: UInt32) {
            self.id = id
        }
    }

    private let lock = NSLock()
    private var machine: OpaquePointer?
    private var console: UInt32 = 0
    private var port: UInt32 = 1
    private var pending: [UInt8] = []
    private var incoming: [UInt8] = []
    private var jobs: [UInt32: Job] = [:]
    private var nextJob: UInt32 = 1
    private var open = false

    /// The most one program's stdout and stderr together may hold before the
    /// rest is dropped.
    var outputLimit = 8 << 20

    /// A frame larger than this is a fault in the agent, not output.
    private static let maxFrame = 8 << 20

    // MARK: - For crate

    /// For crate_config_add_console_port; `self` outlives the machine.
    var callbacks: crate_console_port_callbacks {
        crate_console_port_callbacks(
            size: MemoryLayout<crate_console_port_callbacks>.size,
            context: Unmanaged.passUnretained(self).toOpaque(),
            output: { context, _, _, bytes, length in
                guard let context, let bytes else { return }
                Unmanaged<AgentChannel>.fromOpaque(context).takeUnretainedValue()
                    .received(UnsafeBufferPointer(start: bytes, count: length))
            },
            input_ready: { context, _, _ in
                guard let context else { return }
                Unmanaged<AgentChannel>.fromOpaque(context).takeUnretainedValue().pump()
            },
            state: { context, _, _, state in
                guard let context else { return }
                let channel = Unmanaged<AgentChannel>.fromOpaque(context).takeUnretainedValue()
                channel.stateChanged(open: state.rawValue == CRATE_CONSOLE_OPEN.rawValue)
            })
    }

    /// The numbers crate gave the console and its port, known once the config
    /// has them and before the machine exists.
    func assign(console: UInt32, port: UInt32) {
        lock.withLock {
            self.console = console
            self.port = port
        }
    }

    /// A new machine: the port is not open until the guest's agent opens it.
    func attach(machine: OpaquePointer) {
        lock.withLock {
            self.machine = machine
            open = false
            incoming.removeAll()
            pending.removeAll()
        }
    }

    /// The machine is going away: nothing can be run on it again.
    func detach() {
        let waiting = lock.withLock { () -> [Job] in
            machine = nil
            pending.removeAll()
            incoming.removeAll()
            open = false
            let waiting = Array(jobs.values)
            jobs.removeAll()
            return waiting
        }
        for job in waiting {
            job.continuation?.resume(throwing: Failure.closed)
            job.continuation = nil
        }
    }

    /// Whether the guest's agent has the port open.
    var isOpen: Bool {
        lock.withLock { open }
    }

    // MARK: - Running something

    /// Waits until the guest's agent opens the port, up to `timeout`.
    ///
    /// Polling is enough: this happens once per tool call, not per byte.
    func waitUntilOpen(timeout: Duration = .seconds(30)) async throws {
        if isOpen { return }
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
            if isOpen { return }
        }
        throw Failure.notReady
    }

    /// Runs a program in the guest and waits for it to end.
    ///
    /// `onOutput` is called as output arrives, on the guest's CPU thread: hop
    /// to your own queue before doing anything slow with it.
    func run(_ argv: [String], cwd: String = "/root", stdin: Data? = nil,
             mergeStderr: Bool = false,
             onOutput: (@Sendable (Output) -> Void)? = nil) async throws -> Result {
        guard !argv.isEmpty else { throw Failure.agent("no program to run") }
        try await waitUntilOpen()
        let id = lock.withLock { () -> UInt32 in
            let id = nextJob
            nextJob = nextJob == .max ? 1 : nextJob + 1
            return id
        }
        let job = Job(id: id)
        job.onOutput = onOutput

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                job.continuation = continuation
                lock.withLock { jobs[id] = job }
                write(Self.execFrame(id: id, argv: argv, cwd: cwd, mergeStderr: mergeStderr))
                if let stdin, !stdin.isEmpty {
                    write(Self.stdinFrame(id: id, bytes: [UInt8](stdin)))
                }
                if Task.isCancelled {
                    write(Self.cancelFrame(id: id, signal: 0))
                }
            }
        } onCancel: {
            self.cancel(id)
        }
    }

    /// `bash -lc`, the usual shape for a tool: a login PATH, one command line.
    func bash(_ command: String, cwd: String = "/root", stdin: Data? = nil,
              onOutput: (@Sendable (Output) -> Void)? = nil) async throws -> Result {
        try await run(["/bin/bash", "-lc", command], cwd: cwd, stdin: stdin, onOutput: onOutput)
    }

    /// Signals a running program. 0 asks for `SIGTERM`, and `SIGKILL` two
    /// seconds later.
    func cancel(_ id: UInt32, signal: UInt8 = 0) {
        write(Self.cancelFrame(id: id, signal: signal))
    }

    // MARK: - Frames

    private func write(_ frame: [UInt8]) {
        lock.withLock {
            pending.append(contentsOf: frame)
            pumpLocked()
        }
    }

    private func pump() {
        lock.withLock { pumpLocked() }
    }

    /// Offers what is pending to the engine, which may take only part of it.
    private func pumpLocked() {
        guard !pending.isEmpty, let machine else { return }
        let taken = pending.withUnsafeBufferPointer { bytes -> Int in
            guard let base = bytes.baseAddress else { return 0 }
            return crate_console_write_port(machine, console, port, base, bytes.count)
        }
        if taken > 0 {
            pending.removeFirst(taken)
        }
    }

    private static func frame(_ type: UInt8, _ payload: [UInt8]) -> [UInt8] {
        let length = UInt32(payload.count)
        var out = [UInt8](repeating: 0, count: 5 + payload.count)
        out[0] = type
        out[1] = UInt8(truncatingIfNeeded: length)
        out[2] = UInt8(truncatingIfNeeded: length >> 8)
        out[3] = UInt8(truncatingIfNeeded: length >> 16)
        out[4] = UInt8(truncatingIfNeeded: length >> 24)
        out.replaceSubrange(5..<out.count, with: payload)
        return out
    }

    private static func execFrame(id: UInt32, argv: [String], cwd: String,
                                  mergeStderr: Bool) -> [UInt8] {
        var payload = [UInt8]()
        append(id, to: &payload)
        payload.append(mergeStderr ? 1 : 0)
        payload.append(contentsOf: cwd.utf8)
        payload.append(0)
        for argument in argv {
            payload.append(contentsOf: argument.utf8)
            payload.append(0)
        }
        payload.append(0)
        return frame(kExec, payload)
    }

    private static func stdinFrame(id: UInt32, bytes: [UInt8]) -> [UInt8] {
        var payload = [UInt8]()
        append(id, to: &payload)
        payload.append(contentsOf: bytes)
        return frame(kStdin, payload)
    }

    private static func cancelFrame(id: UInt32, signal: UInt8) -> [UInt8] {
        var payload = [UInt8]()
        append(id, to: &payload)
        payload.append(signal)
        return frame(kCancel, payload)
    }

    private static func append(_ value: UInt32, to bytes: inout [UInt8]) {
        bytes.append(UInt8(truncatingIfNeeded: value))
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        bytes.append(UInt8(truncatingIfNeeded: value >> 16))
        bytes.append(UInt8(truncatingIfNeeded: value >> 24))
    }

    // Frame types, from guest/crate-agent.c.
    private static let kOut: UInt8 = 0x4f      // 'O' stdout
    private static let kErr: UInt8 = 0x53      // 'S' stderr
    private static let kExit: UInt8 = 0x58     // 'X'
    private static let kError: UInt8 = 0x52    // 'R'
    private static let kExec: UInt8 = 0x45     // 'E'
    private static let kStdin: UInt8 = 0x49    // 'I'
    private static let kCancel: UInt8 = 0x43   // 'C'

    // MARK: - What the guest sent

    private func received(_ bytes: UnsafeBufferPointer<UInt8>) {
        var finished: [(CheckedContinuation<Result, Error>, Result)] = []
        var refused: [(CheckedContinuation<Result, Error>, Error)] = []
        var deliveries: [(@Sendable (Output) -> Void, Output)] = []

        lock.withLock {
            incoming.append(contentsOf: bytes)
            while incoming.count >= 5 {
                let length = Int(incoming[1]) | Int(incoming[2]) << 8
                    | Int(incoming[3]) << 16 | Int(incoming[4]) << 24
                guard length <= Self.maxFrame else {
                    // The stream lost its framing; nothing after this parses.
                    incoming.removeAll()
                    break
                }
                guard incoming.count >= 5 + length else { break }
                let type = incoming[0]
                let payload = Array(incoming[5..<5 + length])
                incoming.removeFirst(5 + length)

                switch type {
                case Self.kOut, Self.kErr:
                    guard payload.count >= 4 else { continue }
                    let id = Self.uint32(payload, 0)
                    guard let job = jobs[id] else { continue }
                    let body = Array(payload[4...])
                    if job.stdout.count + job.stderr.count + body.count > outputLimit {
                        job.truncated = true
                        continue
                    }
                    if type == Self.kOut {
                        job.stdout.append(contentsOf: body)
                    } else {
                        job.stderr.append(contentsOf: body)
                    }
                    if let deliver = job.onOutput {
                        deliveries.append((deliver, Output(job: id,
                                                           stream: type == Self.kOut ? .stdout : .stderr,
                                                           bytes: body)))
                    }
                case Self.kExit:
                    guard payload.count >= 8, let job = jobs[Self.uint32(payload, 0)],
                          let continuation = job.continuation else { continue }
                    let status = Int32(bitPattern: Self.uint32(payload, 4))
                    jobs.removeValue(forKey: job.id)
                    job.continuation = nil
                    finished.append((continuation, Result(status: status, stdout: job.stdout,
                                                          stderr: job.stderr, truncated: job.truncated)))
                case Self.kError:
                    guard payload.count >= 4 else { continue }
                    let id = Self.uint32(payload, 0)
                    let text = String(decoding: payload[4...], as: UTF8.self)
                    guard let job = jobs[id], let continuation = job.continuation else { continue }
                    jobs.removeValue(forKey: id)
                    job.continuation = nil
                    refused.append((continuation, Failure.agent(text)))
                default:
                    continue
                }
            }
        }

        for (continuation, result) in finished {
            continuation.resume(returning: result)
        }
        for (continuation, error) in refused {
            continuation.resume(throwing: error)
        }
        for (deliver, output) in deliveries {
            deliver(output)
        }
    }

    private func stateChanged(open now: Bool) {
        let failed = lock.withLock { () -> [Job] in
            open = now
            guard !now else { return [] }
            let failed = Array(jobs.values)
            jobs.removeAll()
            return failed
        }
        for job in failed {
            job.continuation?.resume(throwing: Failure.closed)
            job.continuation = nil
        }
    }

    private static func uint32(_ bytes: [UInt8], _ at: Int) -> UInt32 {
        UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8
            | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24
    }
}
