// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

@main
struct CrateApp: App {
    @State private var store = MachineStore()
    @State private var jit: JITSession
    /// crate runs one VM per process: this is the one.
    @State private var runner = MachineRunner()
    @State private var installer = Installer()

    init() {
        AppLog.begin()
        MemoryLog.watchWarnings()
        let memory = MemoryReport()
        AppLog.write("memory: physical \(memory.physical), limit \(memory.limit.map(String.init) ?? "n/a"), "
                     + "available \(memory.available.map(String.init) ?? "n/a"), footprint \(memory.footprint) bytes")
        // First, while a debugger that will leave once it has authorized the
        // code region is still attached.
        let jit = JITSession()
        jit.start()
        _jit = State(initialValue: jit)
    }

    var body: some Scene {
        WindowGroup {
            LaunchFlow()
                .environment(store)
                .environment(jit)
                .environment(runner)
                .environment(installer)
                .task { CrateRuntime.attach(store: store, jit: jit, runner: runner) }
        }
    }
}
