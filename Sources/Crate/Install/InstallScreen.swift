// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// Pick a system image from the catalog and a memory limit, give the account
/// to make in it, then install it.
struct InstallScreen: View {
    @Environment(MachineStore.self) private var store
    @Environment(Installer.self) private var installer
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onShowHome: () -> Void
    /// Changes when the person taps the tab they are already on.
    let reselectToken: Int

    private static let topAnchor = "installTop"

    @State private var catalog = CatalogState.loading
    @State private var selectedID: String?
    @AppStorage(SettingsKey.installMemoryGB) private var memoryGB = 6
    /// The size last picked, which may not be one this image or device offers:
    /// `diskGB` is the one that's used.
    @AppStorage(SettingsKey.installDiskGB) private var pickedDiskGB = DiskSize.standard
    @State private var askingForAccount = false
    @State private var confirmingCancel = false

    /// The memory limits a VM can have, here and in its settings.
    static let memoryChoices = [2, 4, 6, 8, 10, 12]

    /// The disk sizes the slider stops at, for the selected image.
    private var diskStops: [Int] {
        DiskSize.stops(for: selected, deviceBytes: Format.totalDiskBytes())
    }

    /// The VM's disk: the size picked, or the nearest this image and device
    /// allow. A sparse file, so it takes only what the guest writes.
    private var diskGB: Int {
        DiskSize.nearest(to: pickedDiskGB, in: diskStops)
    }

    enum CatalogState {
        case loading
        case loaded([CatalogImage])
        case failed(String)
    }

    private var images: [CatalogImage] {
        if case .loaded(let images) = catalog { return images }
        return []
    }

    private var selected: CatalogImage? {
        images.first { $0.id == selectedID } ?? images.first
    }

    /// Nil when iOS doesn't say, in which case Install stays available.
    private var freeBytes: Int64? { Format.freeDiskBytes() }

    /// The disk as unpacked, and one part of the download beside it.
    private func neededBytes(_ image: CatalogImage) -> Int64 {
        image.installedBytes + (image.disk.parts.map(\.size).max() ?? 0)
    }

    private var hasRoom: Bool {
        guard let selected else { return false }
        return freeBytes.map { $0 >= neededBytes(selected) } ?? true
    }

    private var hasInstallControls: Bool {
        selected != nil || installer.phase != .idle
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: theme.space.xl) {
                        ScreenHeader(
                            eyebrow: "Crate / new machine",
                            title: "Install VMs",
                            subtitle: "Pick a Linux image, give it memory and a disk, then make the account you'll sign in with."
                        )
                        .id(Self.topAnchor)

                        imagesSection
                            .disabled(installer.isBusy)

                        memorySection
                            .disabled(installer.isBusy)

                        diskSection
                            .disabled(installer.isBusy)

                        // At accessibility text sizes a pinned bar would cover half
                        // the screen, so the install controls scroll with the page.
                        if typeSize.isAccessibilitySize, hasInstallControls {
                            SectionCard("Install", systemImage: "arrow.down.circle") {
                                installControls
                            }
                        }
                    }
                    .padding(.horizontal, theme.space.margin)
                    .padding(.top, theme.space.sm)
                    .padding(.bottom, theme.space.xxl)
                }
                .background(.clear)
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .bottom) {
                    if !typeSize.isAccessibilitySize, hasInstallControls {
                        VStack(spacing: 0) {
                            Hairline()
                            installControls
                                .padding(.horizontal, theme.space.margin)
                                .padding(.top, theme.space.md)
                                .padding(.bottom, theme.space.sm)
                        }
                        .background(theme.color.surface)
                    }
                }
                .task { await loadCatalog() }
                .refreshable { await loadCatalog() }
                .onChange(of: selectedID) {
                    // A finished install belongs to the image it was for.
                    if case .done = installer.phase { installer.reset() }
                }
                .sheet(isPresented: $askingForAccount) {
                    if let selected {
                        AccountSheet(image: selected) { owner in
                            askingForAccount = false
                            installer.install(selected, memoryGB: memoryGB, diskGB: diskGB, owner: owner, into: store)
                        }
                    }
                }
                .confirmSheet(
                    isPresented: $confirmingCancel,
                    systemImage: "stop.circle",
                    title: cancelTitle,
                    message: "What's downloaded so far is discarded.",
                    confirmTitle: "Stop Installing",
                    cancelTitle: "Keep Installing",
                    isDestructive: true,
                    style: theme.confirmStyle
                ) {
                    installer.cancel()
                }
                .onChange(of: reselectToken) {
                    withAnimation(theme.motion.adapted(theme.motion.smooth, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(Self.topAnchor, anchor: .top)
                    }
                }
            }
        }
    }

    // MARK: - Catalog

    @ViewBuilder
    private var imagesSection: some View {
        SectionCard("Linux", systemImage: "shippingbox") {
            switch catalog {
            case .loading:
                VStack(spacing: theme.space.md) {
                    ForEach(0..<3, id: \.self) { _ in
                        SkeletonLoader(shape: .rounded(theme.radius.md), style: theme.skeletonStyle)
                            .frame(height: 64)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading images")

            case .failed(let message):
                VStack(alignment: .leading, spacing: theme.space.md) {
                    Text(message)
                        .font(theme.type.subhead)
                        .foregroundStyle(theme.color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Try Again") { Task { await loadCatalog() } }
                        .buttonStyle(CapsuleButtonStyle(kind: .secondary, fullWidth: false))
                }

            case .loaded(let images):
                VStack(spacing: theme.space.sm) {
                    ForEach(images) { image in
                        CatalogRow(
                            image: image,
                            isSelected: image.id == selected?.id,
                            isInstalled: store.isInstalled(image)
                        ) {
                            selectedID = image.id
                        }
                    }
                }
            }
        }
    }

    private func loadCatalog() async {
        if case .loaded = catalog {} else { catalog = .loading }
        do {
            let fetched = try await Catalog.fetch()
            catalog = .loaded(fetched.images)
        } catch {
            if case .loaded = catalog { return }
            catalog = .failed(error.localizedDescription)
        }
    }

    // MARK: - Memory

    private var memorySection: some View {
        SectionCard("Memory Limit", systemImage: "memorychip", footer: memoryFooter) {
            GlassSegments(
                options: Self.memoryChoices,
                selection: $memoryGB,
                height: 44,
                style: theme.segmentsStyle,
                label: { gb in "\(gb) GB" }
            )
        }
    }

    private var memoryFooter: String {
        var text = "The most memory the VM may use. You can change it later in the VM's settings."
        if let limit = MemoryReport().limit, UInt64(memoryGB) << 30 > limit {
            text += " crate can only claim \(Format.memory(limit)) on this \(UIDevice.current.localizedModel), so the VM gets less."
        }
        return text
    }

    // MARK: - Disk size

    private var diskSection: some View {
        SectionCard("Disk Size", systemImage: "internaldrive", footer: diskFooter) {
            InfoRow(label: "Disk", value: "\(diskGB) GB")

            if diskStops.count > 1 {
                Hairline()
                diskSlider
            }
        }
    }

    /// A slider over the stops, between the smallest and largest the image and
    /// device offer.
    private var diskSlider: some View {
        let stops = diskStops
        return Slider(value: diskStopIndex(in: stops), in: 0...Double(stops.count - 1), step: 1) {
            Text("Disk Size")
        } minimumValueLabel: {
            Text("\(stops[0]) GB")
        } maximumValueLabel: {
            Text("\(stops[stops.count - 1]) GB")
        }
        .tint(theme.color.accent)
        .font(theme.type.footnote)
        .foregroundStyle(theme.color.textSecondary)
        .accessibilityValue("\(diskGB) GB")
    }

    private func diskStopIndex(in stops: [Int]) -> Binding<Double> {
        Binding(
            get: { Double(stops.firstIndex(of: diskGB) ?? 0) },
            set: { pickedDiskGB = stops[min(stops.count - 1, max(0, Int($0.rounded())))] })
    }

    /// The free space isn't given as a number here: the disk's size is binary
    /// GB, as memory's is, and the Install bar's free space decimal, as the
    /// Settings app's is, so a number here would disagree with one or the other.
    private var diskFooter: String {
        let device = UIDevice.current.localizedModel
        var text = "The most the VM can store. It's set now and can't be changed once the VM is installed. "
            + "It takes up space on this \(device) as the VM writes, plus up to about "
            + "\(Format.memory(DiskSize.setAside(diskGB))) that Linux sets aside as it starts using a disk this size."
        if let free = freeBytes, Int64(diskGB) << 30 > free {
            text += " That's more than this \(device) has free: "
                + "if the \(device) fills up first, the VM can't save anything more."
        }
        return text
    }

    private var cancelTitle: String {
        "Stop Installing \(installer.image?.name ?? "")?"
    }

    // MARK: - Install controls

    @ViewBuilder
    private var installControls: some View {
        VStack(alignment: .leading, spacing: theme.space.md) {
            switch installer.phase {
            case .idle:
                if let selected {
                    VStack(spacing: theme.space.sm) {
                        Button {
                            askingForAccount = true
                        } label: {
                            Label("Install \(selected.name)", systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(CapsuleButtonStyle(kind: .primary))
                        .disabled(!hasRoom)

                        Text(spaceNeeded(selected))
                            .font(theme.type.footnote)
                            .foregroundStyle(theme.color.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

            case .downloading(let done, let total):
                progress(title: "Downloading \(installer.image?.name ?? "")…",
                         value: total > 0 ? Double(done) / Double(total) : 0,
                         detail: "\(Format.bytes(done)) of \(Format.bytes(total)) · Keep crate open until it's done.",
                         cancellable: true)

            case .unpacking(let done, let total):
                progress(title: "Unpacking \(installer.image?.name ?? "")…",
                         value: total > 0 ? Double(done) / Double(total) : 0,
                         detail: "\(Format.bytes(done)) of \(Format.bytes(total)) · Keep crate open until it's done.",
                         cancellable: true)

            case .finishing:
                progress(title: "Installing \(installer.image?.name ?? "")…", value: nil,
                         detail: "Checking the disk and setting up your account", cancellable: false)

            case .done(let machine):
                doneControls(machine)

            case .failed(let message):
                failedControls(message)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func doneControls(_ machine: Machine) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: theme.space.md) {
                HStack(alignment: .top, spacing: theme.space.md) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(theme.type.title2)
                        .foregroundStyle(theme.color.success)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: theme.space.xxs) {
                        Text("\(machine.name) is installed")
                            .font(theme.type.headline)
                            .foregroundStyle(theme.color.textPrimary)
                        Text("Its first start sets up your account.")
                            .font(theme.type.footnote)
                            .foregroundStyle(theme.color.textSecondary)
                    }
                }
                Button("Go to Home") {
                    installer.reset()
                    onShowHome()
                }
                .buttonStyle(CapsuleButtonStyle(kind: .primary))
            }
        } else {
            HStack(spacing: theme.space.md) {
                Image(systemName: "checkmark.seal.fill")
                    .font(theme.type.title2)
                    .foregroundStyle(theme.color.success)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: theme.space.xxs) {
                    Text("\(machine.name) is installed")
                        .font(theme.type.headline)
                        .foregroundStyle(theme.color.textPrimary)
                    Text("Its first start sets up your account.")
                        .font(theme.type.footnote)
                        .foregroundStyle(theme.color.textSecondary)
                }
                Spacer(minLength: theme.space.sm)
                Button("Go to Home") {
                    installer.reset()
                    onShowHome()
                }
                .buttonStyle(CapsuleButtonStyle(kind: .primary, fullWidth: false))
            }
        }
    }

    @ViewBuilder
    private func failedControls(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: theme.space.md) {
            HStack(alignment: .top, spacing: theme.space.md) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(theme.type.title2)
                    .foregroundStyle(theme.color.warning)
                    .accessibilityHidden(true)
                Text(message)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("OK") { installer.reset() }
                .buttonStyle(CapsuleButtonStyle(kind: .secondary, fullWidth: typeSize.isAccessibilitySize))
        }
    }

    private func progress(title: String, value: Double?, detail: String, cancellable: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.space.sm) {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.sm) {
                Text(title)
                    .font(theme.type.headline)
                    .foregroundStyle(theme.color.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: theme.space.sm)
                if cancellable {
                    Button {
                        confirmingCancel = true
                    } label: {
                        Text("Cancel")
                            .font(theme.type.subhead.weight(.semibold))
                            .foregroundStyle(theme.color.danger)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if let value {
                ProgressView(value: value)
                    .tint(theme.color.accent)
            } else {
                ProgressView()
                    .tint(theme.color.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(detail)
                .font(theme.type.footnote)
                .foregroundStyle(theme.color.textSecondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func spaceNeeded(_ image: CatalogImage) -> String {
        let needed = neededBytes(image)
        guard let free = freeBytes else {
            return "Downloads \(Format.bytes(image.downloadBytes)) · needs \(Format.bytes(needed)) of storage"
        }
        if free < needed {
            return "Free up \(Format.bytes(needed - free)) to install \(image.name)."
        }
        return "Downloads \(Format.bytes(image.downloadBytes)) · needs \(Format.bytes(needed)) · \(Format.bytes(free)) available"
    }
}

/// The disk sizes a new VM can have, in GB (binary, as the memory limit's are).
enum DiskSize {
    /// Finer where a few GB matter, coarser where they don't.
    static let allStops = [16, 24, 32, 48, 64, 96, 128, 192, 256, 384, 512, 768, 1024]
    static let standard = 32
    /// Room for the guest to write beyond the image's own filesystem, at least.
    static let headroomGB = 8

    /// The stops for `image`: from its filesystem plus some room, up to the
    /// device's whole capacity. The disk is sparse, so more than is free now
    /// is allowed, but not more than the device could ever hold.
    static func stops(for image: CatalogImage?, deviceBytes: Int64?) -> [Int] {
        let gib = Int64(1) << 30
        let imageGB = image.map { Int(($0.disk.size + gib - 1) / gib) } ?? 0
        let smallest = allStops.first { $0 >= imageGB + headroomGB } ?? allStops[allStops.count - 1]
        let largest = deviceBytes.map { Int($0 / gib) } ?? Int.max
        let stops = allStops.filter { $0 >= smallest && $0 <= largest }
        return stops.isEmpty ? [smallest] : stops
    }

    /// What Linux writes across a new ext4 disk of `gb` once it's grown to
    /// it: zeroed inode tables, 256 bytes for every 16 KiB, a 64th of the
    /// disk. crate's disk can't be told to leave zeros unwritten, so they take
    /// real space on the device. btrfs (Omarchy) writes none of it.
    static func setAside(_ gb: Int) -> UInt64 {
        (UInt64(gb) << 30) / 64
    }

    /// The stop nearest `picked`: a size picked for one image may not be
    /// offered for another.
    static func nearest(to picked: Int, in stops: [Int]) -> Int {
        stops.min { abs($0 - picked) < abs($1 - picked) } ?? standard
    }
}

/// The account to make in the VM, asked for before installing: the user name
/// and password to sign in with, and the computer's name.
struct AccountSheet: View {
    let image: CatalogImage
    let onInstall: (SeedDisk) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var user = ""
    @State private var password = ""
    @State private var hostname = ""
    /// The password in the clear: with no second field to type it again in,
    /// it's how a typo gets caught.
    @State private var showsPassword = false
    @FocusState private var passwordFocused: Bool

    private var userValid: Bool { SeedDisk.isValid(user: user) }
    private var hostnameValid: Bool { SeedDisk.isValid(hostname: hostname) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.space.xl) {
                HStack {
                    Spacer()
                    GlassButton(systemImage: "xmark", label: "Cancel") { dismiss() }
                }

                ScreenHeader(
                    eyebrow: "New machine",
                    title: "Install \(image.name)",
                    subtitle: "Set up the account you'll sign in with and the name this machine goes by on the network."
                )

                SectionCard("Your Account", systemImage: "person.crop.circle") {
                    FormField(
                        "User Name",
                        text: $user,
                        help: "What you sign in to \(image.name) with. crate keeps only a hash of the password.",
                        validation: .live,
                        validate: { value in
                            guard !value.isEmpty else { return nil }
                            return SeedDisk.isValid(user: value)
                                ? nil
                                : "Lowercase letters, numbers, \"-\" and \"_\", starting with a letter."
                        },
                        textContentType: .username,
                        style: theme.formFieldStyle
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    Hairline()

                    passwordField
                }

                SectionCard("Computer Name", systemImage: "desktopcomputer") {
                    FormField(
                        "Computer Name",
                        text: $hostname,
                        help: "The name \(image.name) goes by on the network.",
                        validation: .live,
                        validate: { value in
                            guard !value.isEmpty else { return nil }
                            return SeedDisk.isValid(hostname: value)
                                ? nil
                                : "Lowercase letters, numbers and \"-\"."
                        },
                        style: theme.formFieldStyle
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }
            }
            .padding(.horizontal, theme.space.margin)
            .padding(.top, theme.space.lg)
            .padding(.bottom, theme.space.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(theme.color.background)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Hairline()
                Button("Install") {
                    onInstall(SeedDisk(user: user, password: password, hostname: hostname,
                                       timeZone: TimeZone.current.identifier,
                                       vendorData: image.vendorData))
                }
                .buttonStyle(CapsuleButtonStyle(kind: .primary))
                .disabled(!userValid || password.isEmpty || !hostnameValid)
                .padding(.horizontal, theme.space.margin)
                .padding(.top, theme.space.md)
                .padding(.bottom, theme.space.sm)
            }
            .background(theme.color.surface)
        }
        .presentationBackground(theme.color.background)
        .presentationCornerRadius(theme.radius.xl)
        .onAppear {
            if hostname.isEmpty { hostname = image.distributionID }
        }
    }

    /// The password field, and the eye that shows or hides what's in it.
    /// Swapping the field drops the keyboard, so focus is put back.
    private var passwordField: some View {
        VStack(alignment: .leading, spacing: theme.space.sm) {
            Text("PASSWORD")
                .font(theme.type.eyebrow)
                .tracking(0.8)
                .foregroundStyle(theme.color.textSecondary)

            HStack(spacing: theme.space.sm) {
                Group {
                    if showsPassword {
                        TextField("Password", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("Password", text: $password)
                    }
                }
                .font(theme.type.body)
                .foregroundStyle(theme.color.textPrimary)
                .tint(theme.color.accent)
                .textContentType(.newPassword)
                .focused($passwordFocused)
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    let wasFocused = passwordFocused
                    showsPassword.toggle()
                    if wasFocused { DispatchQueue.main.async { passwordFocused = true } }
                } label: {
                    Image(systemName: showsPassword ? "eye.slash" : "eye")
                        .font(theme.type.subhead)
                        .foregroundStyle(theme.color.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showsPassword ? "Hide Password" : "Show Password")
            }
            .padding(.leading, theme.space.lg)
            .padding(.trailing, theme.space.xs)
            .frame(minHeight: 56)
            .glassSurface(.rect(cornerRadius: theme.radius.md),
                          interactive: true,
                          style: theme.glassStyle)
        }
    }
}

/// One downloadable image: its name with the version beside it, and a check
/// when selected. At the accessibility text sizes the version goes under the
/// name.
struct CatalogRow: View {
    let image: CatalogImage
    let isSelected: Bool
    let isInstalled: Bool
    let onSelect: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: theme.space.md) {
                iconTile

                text

                Spacer(minLength: theme.space.sm)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(theme.type.title3)
                    .foregroundStyle(isSelected ? theme.color.accent : theme.color.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, theme.space.sm)
            .padding(.horizontal, theme.space.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? theme.color.accentSoft : Color.clear,
                in: RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous)
            )
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous)
                        .strokeBorder(theme.color.accent.opacity(0.45), lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var iconTile: some View {
        let seed = image.name.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let tile = theme.color.tile(seed)
        return ZStack {
            RoundedRectangle(cornerRadius: theme.radius.sm, style: .continuous)
                .fill(tile.fill)
            Image(systemName: "terminal.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 22, height: 22)
                .foregroundStyle(tile.on)
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: theme.space.xxs) {
            let nameAndVersion = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.space.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: theme.space.xs))
            nameAndVersion {
                Text(image.name)
                    .font(theme.type.headline)
                    .foregroundStyle(theme.color.textPrimary)
                    .layoutPriority(1)
                Text(image.version)
                    .font(theme.type.subhead)
                    .foregroundStyle(theme.color.textSecondary)
                    .monospacedDigit()
            }
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)

            Text(details)
                .font(theme.type.subhead)
                .foregroundStyle(theme.color.textSecondary)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
        }
    }

    /// "KDE Plasma · 1.5 GB", and "· Installed" once there's a copy on Home.
    private var details: String {
        var parts = [image.desktop, Format.bytes(image.downloadBytes)]
        if isInstalled { parts.append("Installed") }
        return parts.joined(separator: " · ")
    }
}
