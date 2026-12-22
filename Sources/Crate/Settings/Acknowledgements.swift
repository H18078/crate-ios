// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// One license text and who it covers: crate itself, or the components of
/// THIRD_PARTY_NOTICES.md that share it word for word.
struct Acknowledgement: Identifiable {
    let id: Int
    let names: [String]
    let text: String

    /// crate's own license, then every text from the notices, both bundled
    /// with the app (Scripts/third-party-notices.py writes the notices).
    static let all: [Acknowledgement] = {
        var entries: [Acknowledgement] = []
        if let license = bundled("LICENSE", ext: nil) {
            entries.append(Acknowledgement(id: 0, names: ["crate (MPL-2.0)"], text: license))
        }
        guard let notices = bundled("THIRD_PARTY_NOTICES", ext: "md"),
              let start = notices.range(of: "\n## License texts\n") else { return entries }
        // Each text is a "### names" heading (separated by "; "), then the text
        // in a ```` fence; headings inside a fence belong to the text.
        var names: [String] = []
        var lines: [Substring] = []
        var inText = false
        for line in notices[start.upperBound...].split(separator: "\n", omittingEmptySubsequences: false) {
            if inText {
                if line == "````" {
                    inText = false
                    entries.append(Acknowledgement(id: entries.count, names: names,
                                                   text: lines.joined(separator: "\n")))
                    lines = []
                } else {
                    lines.append(line)
                }
            } else if line.hasPrefix("### ") {
                names = line.dropFirst(4).components(separatedBy: "; ")
            } else if line.hasPrefix("````") {
                inText = true
            }
        }
        return entries
    }()

    private static func bundled(_ name: String, ext: String?) -> String? {
        Bundle.main.url(forResource: name, withExtension: ext)
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}

/// Settings > Acknowledgements: the licenses of crate and of everything it
/// carries from other projects.
struct AcknowledgementsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var search = ""

    private var shown: [Acknowledgement] {
        guard !search.isEmpty else { return Acknowledgement.all }
        return Acknowledgement.all.filter { entry in
            entry.names.contains { $0.localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.space.xl) {
                HStack {
                    GlassButton(systemImage: "chevron.left", label: "Back") { dismiss() }
                    Spacer()
                }

                ScreenHeader(
                    eyebrow: "Crate / licenses",
                    title: "Acknowledgements",
                    subtitle: "crate is MPL-2.0. It carries code from these projects, each under its own license."
                )

                FormField(
                    "Search projects",
                    text: $search,
                    prompt: "Name or license",
                    leading: Image(systemName: "magnifyingglass"),
                    submitLabel: .search,
                    style: theme.formFieldStyle
                )

                if shown.isEmpty {
                    emptySearch
                } else {
                    LazyVStack(spacing: theme.space.md) {
                        ForEach(shown) { entry in
                            NavigationLink {
                                LicenseText(entry: entry)
                            } label: {
                                row(entry)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, theme.space.margin)
            .padding(.top, theme.space.sm)
            .padding(.bottom, theme.space.xxl)
        }
        .background { Backdrop() }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func row(_ entry: Acknowledgement) -> some View {
        HStack(spacing: theme.space.md) {
            Image(systemName: "doc.text")
                .font(theme.type.headline)
                .foregroundStyle(theme.color.accent)
                .frame(width: 34, height: 34)
                .background(theme.color.accentSoft, in: RoundedRectangle(cornerRadius: theme.radius.xs, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: theme.space.xxs) {
                Text(entry.names.joined(separator: "; "))
                    .font(theme.type.headline)
                    .foregroundStyle(theme.color.textPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                Text(entry.names.count == 1 ? "License text" : "\(entry.names.count) license texts")
                    .font(theme.type.footnote)
                    .foregroundStyle(theme.color.textSecondary)
            }

            Spacer(minLength: theme.space.sm)

            Image(systemName: "chevron.right")
                .font(theme.type.caption.weight(.semibold))
                .foregroundStyle(theme.color.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(theme.space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(.e1, radius: theme.radius.lg)
        .contentShape(RoundedRectangle(cornerRadius: theme.radius.lg, style: .continuous))
    }

    private var emptySearch: some View {
        VStack(spacing: theme.space.md) {
            Image(systemName: "magnifyingglass")
                .font(theme.type.title1)
                .foregroundStyle(theme.color.textSecondary)
                .accessibilityHidden(true)
            Text("No matching projects")
                .font(theme.type.headline)
                .foregroundStyle(theme.color.textPrimary)
            Text("Nothing matches “\(search)”.")
                .font(theme.type.subhead)
                .foregroundStyle(theme.color.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(theme.space.xl)
        .surface(.e1, radius: theme.radius.lg)
        .accessibilityElement(children: .combine)
    }
}

private struct LicenseText: View {
    let entry: Acknowledgement

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    private var title: String {
        entry.names.count > 1
            ? "\(entry.names[0]) and \(entry.names.count - 1) more"
            : entry.names[0]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.space.xl) {
                HStack {
                    GlassButton(systemImage: "chevron.left", label: "Back") { dismiss() }
                    Spacer()
                }

                ScreenHeader(eyebrow: "License", title: title)

                if entry.names.count > 1 {
                    Text(entry.names.joined(separator: "; "))
                        .font(theme.type.subhead)
                        .foregroundStyle(theme.color.textSecondary)
                        .textSelection(.enabled)
                }

                Hairline()

                Text(entry.text)
                    .font(theme.type.monoSmall)
                    .foregroundStyle(theme.color.textPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.space.margin)
            .padding(.top, theme.space.sm)
            .padding(.bottom, theme.space.xxl)
        }
        .background { theme.color.background.ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
    }
}
