// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// One installed VM: a distribution at a version, and the hardware it is given.
///
/// crate runs it as a terminal, so there is no desktop, display or screenshot
/// in it: the console on the serial port is the whole interface.
struct Machine: Identifiable, Codable, Hashable {
    var id = UUID()
    var distributionID: String
    var version: String
    var codename: String?
    var cpuCount: Int
    var memoryGB: Int
    var diskGB: Int
    var diskUsedGB: Double
    var architecture = "arm64"
    var lastStarted: Date?
    /// The catalog image it was installed from ("debian-terminal"); nil for a
    /// VM put on the iPhone by hand.
    var imageID: String?
    /// The kernel command line its image boots with; nil for one put on by
    /// hand, which gets MachineRunner's own.
    var cmdline: String?
    /// TCP ports on this iPhone that reach ports in the guest; nil, from before
    /// there were forwards, is none.
    var portForwards: [PortForward]? = nil

    var distribution: Distribution { .named(distributionID) }
    var name: String { distribution.name }

    /// "13.2" or "13.2 Trixie".
    var versionLabel: String {
        [version, codename].compactMap { $0 }.joined(separator: " ")
    }
}

// MARK: - Sample data

// For previewing the UI (`--samples`): they have no files, and the next
// launch without `--samples` takes them out of the list again.
extension Machine {
    static let sampleDebian = Machine(
        distributionID: "debian", version: "13.2", codename: "Trixie",
        cpuCount: 4, memoryGB: 6, diskGB: 32, diskUsedGB: 7.4,
        lastStarted: Date(timeIntervalSinceNow: -3 * 3600))

    static let sampleUbuntu = Machine(
        distributionID: "ubuntu", version: "24.04", codename: "Noble",
        cpuCount: 4, memoryGB: 4, diskGB: 32, diskUsedGB: 9.1,
        lastStarted: Date(timeIntervalSinceNow: -2 * 86400))

    static let samples = [sampleDebian, sampleUbuntu]
}
