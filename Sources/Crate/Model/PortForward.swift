// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A TCP port on this iPhone that reaches a port in the guest: another app
/// connects to 127.0.0.1:hostPort, and crate's user-mode network carries it to
/// 10.0.2.15:guestPort. Applied when the VM starts.
struct PortForward: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    /// What the port is for, for the list; empty for none.
    var label = ""
    /// On this iPhone. 1024...65535: iOS apps can't bind lower.
    var hostPort: Int
    /// In the guest. 1...65535, so 80 and 22 are fine.
    var guestPort: Int
    /// Off keeps it in the list without forwarding it.
    var isEnabled = true

    /// The address to give another app on this iPhone.
    var address: String { "127.0.0.1:\(hostPort)" }
}
