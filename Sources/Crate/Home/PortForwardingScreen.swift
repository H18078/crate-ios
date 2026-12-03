// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UIKit

/// One VM's TCP port forwards: 127.0.0.1 on this iPhone to a port in the guest.
/// Applied when the VM starts.
struct PortForwardingScreen: View {
    let machineID: UUID

    @Environment(MachineStore.self) private var store
    @AppStorage(SettingsKey.keepRunningInBackground) private var keepRunningInBackground = false

    private var machine: Machine? {
        store.machines.first { $0.id == machineID }
    }

    private var forwards: [PortForward] {
        machine?.portForwards ?? []
    }

    var body: some View {
        Form {
            if !keepRunningInBackground {
                backgroundWarning
            }

            if forwards.isEmpty {
                emptySection
            } else {
                portsSection
            }
        }
        .navigationTitle("Port Forwarding")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    PortForwardEditor(machineID: machineID, forward: nil)
                } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }

    private var backgroundWarning: some View {
        Section {
            Label("Background access is off", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            Text("Ports are reachable only while crate is in front. To use them from Safari, "
                 + "turn on Keep Running in Background in Settings > Background.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var emptySection: some View {
        Section {
            VStack(spacing: 8) {
                Image(systemName: "network")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("No Port Forwards")
                    .font(.headline)
                Text("Add one to reach a server in the VM from this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .listRowBackground(Color.clear)
        }
    }

    private var portsSection: some View {
        Section {
            ForEach(forwards) { forward in
                NavigationLink {
                    PortForwardEditor(machineID: machineID, forward: forward)
                } label: {
                    row(forward)
                }
                .swipeActions(edge: .leading) {
                    Button("Copy", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = forward.address
                    }
                    .tint(.blue)
                }
            }
            .onDelete(perform: delete)
        } footer: {
            Text("The server in the VM must listen on 0.0.0.0 or 10.0.2.15, not 127.0.0.1. "
                 + "Changes apply when the VM starts.")
        }
    }

    private func row(_ forward: PortForward) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(forward.label.isEmpty
                     ? "\(forward.hostPort) → \(forward.guestPort)"
                     : forward.label)
                if !forward.isEnabled {
                    Text("Off")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Text("\(forward.address) → guest:\(forward.guestPort)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .opacity(forward.isEnabled ? 1 : 0.55)
    }

    private func delete(_ offsets: IndexSet) {
        guard var changed = machine else { return }
        changed.portForwards?.remove(atOffsets: offsets)
        store.update(changed)
    }
}
