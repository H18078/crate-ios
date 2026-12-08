// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

@testable import Crate

/// The frames the agent port speaks: a five-byte header and, after it, the
/// job's number and its arguments. The guest's `crate-agent` parses these
/// bytes, so their layout is a contract, not an implementation detail.
final class AgentChannelTests: XCTestCase {
    /// The payload, checking on the way that the header says how long it is.
    private func payload(_ frame: [UInt8]) -> [UInt8] {
        let length = Int(frame[1]) | Int(frame[2]) << 8
            | Int(frame[3]) << 16 | Int(frame[4]) << 24
        XCTAssertEqual(length, frame.count - 5, "the header's length is the payload's")
        return Array(frame[5...])
    }

    func testExecCarriesTheJobFlagsDirectoryAndArguments() {
        let frame = AgentChannel.execFrame(
            id: 7, argv: ["/bin/bash", "-lc", "echo hi"], cwd: "/root", mergeStderr: false)
        XCTAssertEqual(frame[0], UInt8(ascii: "E"))
        let payload = payload(frame)
        XCTAssertEqual(Array(payload[0..<4]), [7, 0, 0, 0], "the job, little-endian")
        XCTAssertEqual(payload[4], 0, "stderr kept apart")
        XCTAssertEqual(
            String(decoding: payload[5...], as: UTF8.self),
            "/root\u{0}/bin/bash\u{0}-lc\u{0}echo hi\u{0}\u{0}",
            "cwd, the arguments, then the empty string that ends them")
    }

    func testExecMarksMergedStderr() {
        let frame = AgentChannel.execFrame(id: 1, argv: ["ls"], cwd: "", mergeStderr: true)
        XCTAssertEqual(payload(frame)[4], 1)
    }

    func testStdinCarriesItsJob() {
        let frame = AgentChannel.stdinFrame(id: 258, bytes: Array("hello".utf8))
        XCTAssertEqual(frame[0], UInt8(ascii: "I"))
        let payload = payload(frame)
        XCTAssertEqual(Array(payload[0..<4]), [2, 1, 0, 0], "258 in little-endian")
        XCTAssertEqual(String(decoding: payload[4...], as: UTF8.self), "hello")
    }

    func testCancelCarriesTheSignal() {
        let frame = AgentChannel.cancelFrame(id: 1, signal: 9)
        XCTAssertEqual(frame[0], UInt8(ascii: "C"))
        XCTAssertEqual(payload(frame), [1, 0, 0, 0, 9])
    }

    func testAStdinFrameOfNoBytesStillNamesItsJob() {
        // The job's number is part of every stdin frame, so even an empty one
        // is the header, four bytes of job, and nothing else.
        let frame = AgentChannel.stdinFrame(id: 0, bytes: [])
        XCTAssertEqual(frame.count, 9)
        XCTAssertEqual(payload(frame), [0, 0, 0, 0])
    }
}
