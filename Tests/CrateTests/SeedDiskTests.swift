// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

@testable import Crate

/// What cloud-init will accept from the first-boot seed: the account's name
/// and the machine's. A name Linux refuses makes an install that never
/// finishes, so the rules are worth pinning down.
final class SeedDiskValidationTests: XCTestCase {
    func testAcceptsOrdinaryUserNames() {
        for name in ["andres", "a", "a_b", "a-b", "user1234",
                     String(repeating: "a", count: 32)] {
            XCTAssertTrue(SeedDisk.isValid(user: name), name)
        }
    }

    func testRefusesWhatLinuxWouldNotTake() {
        for name in ["", "Andres", "9lives", "-a", "a b", "root", "daemon",
                     "bin", "sys", "nobody", String(repeating: "a", count: 33)] {
            XCTAssertFalse(SeedDisk.isValid(user: name), name)
        }
    }

    func testAcceptsHostnames() {
        for name in ["crate", "a", "my-host", "a1", "x-9"] {
            XCTAssertTrue(SeedDisk.isValid(hostname: name), name)
        }
    }

    func testRefusesHostnamesThatWouldNotResolve() {
        for name in ["", "Crate", "-crate", "crate-", "a_b", "a b",
                     String(repeating: "a", count: 64)] {
            XCTAssertFalse(SeedDisk.isValid(hostname: name), name)
        }
    }

    func testTheSeedHoldsAHashAndNotThePassword() {
        let disk = SeedDisk(user: "andres", password: "hunter2", hostname: "crate",
                            timeZone: "Europe/Madrid", vendorData: nil)
        XCTAssertTrue(disk.userData.hasPrefix("#cloud-config"))
        XCTAssertTrue(disk.userData.contains("name: andres"))
        XCTAssertTrue(disk.userData.contains("hostname: crate"))
        XCTAssertFalse(disk.userData.contains("hunter2"), "the password itself never goes in")
        XCTAssertTrue(disk.userData.contains("passwd: \"$6$"), "a SHA-512 crypt hash does")
    }
}
