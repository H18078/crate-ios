// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UIKit

/// Adds or edits one TCP port forward: 127.0.0.1 on this iPhone to a port in
/// the guest.
struct PortForwardEditor: View {
    let machineID: UUID
    let forward: PortForward?

    @Environment(MachineStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var label: String
    @State private var hostPort: String
    @State private var guestPort: String
    @State private var isEnabled: Bool
    @State private var saveError: String?
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case host
        case guest
        case label
    }

    init(machineID: UUID, forward: PortForward?) {
        self.machineID = machineID
        self.forward = forward
        _label = State(initialValue: forward?.label ?? "")
        _hostPort = State(initialValue: forward.map { String($0.hostPort) } ?? "")
        _guestPort = State(initialValue: forward.map { String($0.guestPort) } ?? "")
        _isEnabled = State(initialValue: forward?.isEnabled ?? true)
    }

    var body: some View {
        Form {
            Section {
                TextField("Host port", text: $hostPort)
                    .keyboardType(.numberPad)
                    .focused($focused, equals: .host)
                TextField("Guest port", text: $guestPort)
                    .keyboardType(.numberPad)
                    .focused($focused, equals: .guest)
                TextField("Name (optional)", text: $label)
                    .focused($focused, equals: .label)
                Toggle("Enabled", isOn: $isEnabled)
            } footer: {
                Text("Reach 127.0.0.1:\(hostPort.isEmpty ? "…" : hostPort) on this iPhone. "
                     + "The VM's server must listen on 0.0.0.0, not 127.0.0.1.")
            }

            if let message {
                Section {
                    Label(message, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red)
                }
            }

            if let address {
                Section {
                    Button {
                        UIPasteboard.general.string = address
                    } label: {
                        Label("Copy Address", systemImage: "doc.on.doc")
                    }
                } footer: {
                    Text("Use this in Safari or another app on this iPhone.")
                }
            }
        }
        .navigationTitle(forward == nil ? "Add Port" : "Edit Port")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(validationError != nil)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = nil }
            }
        }
        .onChange(of: hostPort) { saveError = nil }
        .onChange(of: guestPort) { saveError = nil }
    }

    private var machine: Machine? {
        store.machines.first { $0.id == machineID }
    }

    private var validationError: String? {
        guard let host = Int(hostPort) else { return "Enter a host port." }
        guard (1024...65535).contains(host) else {
            return "Host port must be between 1024 and 65535."
        }
        guard let guest = Int(guestPort) else { return "Enter a guest port." }
        guard (1...65535).contains(guest) else {
            return "Guest port must be between 1 and 65535."
        }
        guard let machine else { return "This VM is no longer installed." }
        let editing = forward?.id
        let others = (machine.portForwards ?? []).filter { candidate in
            guard let editing else { return true }
            return candidate.id != editing
        }
        if others.contains(where: { $0.hostPort == host }) {
            return "Another forward already uses 127.0.0.1:\(host)."
        }
        return nil
    }

    private var message: String? {
        saveError ?? visibleValidationError
    }

    private var visibleValidationError: String? {
        guard !hostPort.isEmpty, !guestPort.isEmpty else { return nil }
        return validationError
    }

    private var address: String? {
        guard let host = Int(hostPort), (1024...65535).contains(host) else { return nil }
        return "127.0.0.1:\(host)"
    }

    private func save() {
        guard validationError == nil,
              let host = Int(hostPort), let guest = Int(guestPort),
              let machine else { return }
        guard PortAvailability.isFree(host) else {
            saveError = "Port \(host) is already in use on this iPhone."
            return
        }
        var changed = machine
        var forwards = changed.portForwards ?? []
        var saved = forward ?? PortForward(hostPort: host, guestPort: guest)
        saved.label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.hostPort = host
        saved.guestPort = guest
        saved.isEnabled = isEnabled
        if let index = forwards.firstIndex(where: { $0.id == saved.id }) {
            forwards[index] = saved
        } else {
            forwards.append(saved)
        }
        changed.portForwards = forwards
        store.update(changed)
        dismiss()
    }
}
