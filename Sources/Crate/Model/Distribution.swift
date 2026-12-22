// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// The kind of operating system a VM runs. Only Linux installs today; the other
/// two are here so the UI has somewhere to put them when they arrive.
enum OSFamily: String, Codable, CaseIterable, Identifiable {
    case linux
    case macOS
    case windows

    var id: Self { self }

    var title: String {
        switch self {
        case .linux: "Linux"
        case .macOS: "macOS"
        case .windows: "Windows"
        }
    }
}

/// An operating system Crate knows how to install: what it is called. A
/// ``Machine`` is one installed copy of one of these.
struct Distribution: Identifiable, Hashable {
    let id: String
    let name: String
    let family: OSFamily

    static let debian = Distribution(id: "debian", name: "Debian", family: .linux)
    static let ubuntu = Distribution(id: "ubuntu", name: "Ubuntu", family: .linux)
    static let arch = Distribution(id: "arch", name: "Arch Linux", family: .linux)
    static let omarchy = Distribution(id: "omarchy", name: "Omarchy", family: .linux)

    static let all: [Distribution] = [.debian, .ubuntu, .arch, .omarchy]

    static func named(_ id: String) -> Distribution {
        all.first { $0.id == id } ?? .debian
    }
}
