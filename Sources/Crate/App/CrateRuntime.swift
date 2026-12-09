// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The running app's long-lived pieces, for the places that have no SwiftUI
/// environment to read them from: an App Intent runs outside the view tree,
/// but the machine it wants to talk to lives in the app's process.
@MainActor
enum CrateRuntime {
    static weak var store: MachineStore?
    static weak var jit: JITSession?
    static weak var runner: MachineRunner?

    static func attach(store: MachineStore, jit: JITSession, runner: MachineRunner) {
        self.store = store
        self.jit = jit
        self.runner = runner
    }
}
