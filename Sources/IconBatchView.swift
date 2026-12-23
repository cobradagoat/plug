// SPDX-License-Identifier: GPL-3.0-only
// Imported icon themes + community .aicon library.
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

struct IconImport: Identifiable {
    let id: String
    var title: String
    let png: Data

    /// Reads PNG files and .aicon/.zip archives containing `<bundleID>.png` entries.
    static func readSources(_ urls: [URL], titles: [String: String]) throws -> [IconImport] {
        var pngURLs: [URL] = []
        var tempDirs: [URL] = []
        defer { for dir in tempDirs { try? FileManager.default.removeItem(at: dir) } }
        let fm = FileManager.default
        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == "aicon" || ext == "zip" {
                let scoped = url.startAccessingSecurityScopedResource()
                let data: Data
                do {
                    data = try Data(contentsOf: url)
                } catch {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                    throw error
                }
                if scoped { url.stopAccessingSecurityScopedResource() }
                let dir = fm.temporaryDirectory.appendingPathComponent("plug-aicon-\(UUID().uuidString)", isDirectory: true)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                var err: NSString?
                guard plug_unzip_data(data, dir.path, &err) else {
                    throw IconThemeError.invalidInput("Cannot read .aicon archive · " + (err as String? ?? url.lastPathComponent))
                }
                tempDirs.append(dir)
                if let en = fm.enumerator(at: dir, includingPropertiesForKeys: nil) {
                    for case let file as URL in en where file.pathExtension.lowercased() == "png" {
                        pngURLs.append(file)
                    }
                }
            } else {
                pngURLs.append(url)
            }
        }
        return try read(pngURLs, titles: titles)
    }

    /// Downsample while the picker URL is scoped. Keep only the rendered icon in memory.
    static func read(_ urls: [URL], titles: [String: String]) throws -> [IconImport] {
        var seen = Set<String>()
        var icons: [IconImport] = []
        for url in urls {
            try Task.checkCancellation()
            let id = url.deletingPathExtension().lastPathComponent
            guard IconLayout.validBundleID(id), seen.insert(id.lowercased()).inserted else {
                throw IconThemeError.invalidInput(L("Invalid or duplicate Bundle ID") + " · " + id)
            }
            let png = try autoreleasepool {
                let scoped = url.startAccessingSecurityScopedResource()
                defer {
                    if scoped {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 512,
                ]
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      CGImageSourceGetType(source) as String? == UTType.png.identifier,
                      let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                      let data = Skins.png(from: UIImage(cgImage: cg), size: CGSize(width: 256, height: 256)) else {
                    throw IconThemeError.invalidInput(L("Cannot read PNG") + " · " + url.lastPathComponent)
                }
                return data
            }
            let title = titles[id] ?? IconThemeStore.friendlyName(for: id)
            icons.append(IconImport(id: id, title: title, png: png))
        }
        return icons
    }
}

private enum ThemeImportTab: String, CaseIterable, Identifiable {
    case imported = "Imported"
    case community = "Community"

    var id: String { rawValue }
}

struct IconBatchView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: IconThemeModel
    @State private var hideOriginal = true
    @State private var tab: ThemeImportTab = .imported

    var body: some View {
        List {
            Section {
                Picker("Source", selection: $tab) {
                    ForEach(ThemeImportTab.allCases) { item in
                        Text(L(item.rawValue)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }

            if tab == .imported {
                importedSections
            } else {
                communitySections
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(L("Icon Themes"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if tab == .imported {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Apply") + " (\(model.pendingIcons.count))") {
                        let selected = model.pendingIcons
                        let hide = hideOriginal
                        model.clearPendingImport()
                        dismiss()
                        Task {
                            await model.applyBatch(selected, hideOriginal: hide)
                        }
                    }
                    .disabled(model.importReading || model.busy || model.pendingIcons.isEmpty || model.pendingIcons.contains {
                        $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    })
                }
            }
        }
        .refreshable {
            if tab == .community {
                await model.refreshCommunityThemes()
            }
        }
        .task {
            if model.communityThemes.isEmpty {
                await model.refreshCommunityThemes()
            }
        }
        .onChange(of: tab) { _, newTab in
            if newTab == .community {
                Task { await model.refreshCommunityThemes() }
            }
        }
    }

    // MARK: - Imported tab

    @ViewBuilder
    private var importedSections: some View {
        Section {
            Button(L("Select .aicon / PNG files")) {
                beginPicking()
            }
            .disabled(model.importReading)
            if model.importReading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L("Reading archive…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Toggle(L("Auto-hide original app & replace in place"), isOn: $hideOriginal)
        } footer: {
            Text(L("Select an .aicon archive or PNG files named by Bundle ID, for example com.apple.Maps.png. Review titles before applying."))
        }

        if let failure = model.importFailure {
            Section {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if !model.pendingIcons.isEmpty {
            Section(L("Icons to Apply")) {
                ForEach(Array(model.pendingIcons.enumerated()), id: \.element.id) { pair in
                    HStack(spacing: 12) {
                        IconThumb(data: pair.element.png)
                        VStack(alignment: .leading, spacing: 2) {
                            TextField(L("Title"), text: titleBinding(index: pair.offset))
                            Text(pair.element.id)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .onDelete { offsets in
                    model.pendingIcons.remove(atOffsets: offsets)
                }
            }
        } else {
            Section {
                EmptyStateRow(icon: "square.and.arrow.down",
                              title: L("No imported theme loaded"),
                              message: L("Choose an .aicon or PNG files above, or pick a theme from the Community tab."))
            }
        }
    }

    // MARK: - Community tab

    @ViewBuilder
    private var communitySections: some View {
        Section {
            if model.communityLoading && model.communityThemes.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L("Loading community themes…"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else if let error = model.communityError, model.communityThemes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(Plug.red)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Task { await model.refreshCommunityThemes() }
                    } label: {
                        Label(L("Retry"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } else if model.communityThemes.isEmpty {
                EmptyStateRow(icon: "globe",
                              title: L("No community themes yet"),
                              message: L("Themes uploaded to the icon library site will appear here."))
            } else {
                ForEach(model.communityThemes) { theme in
                    communityRow(theme)
                }
            }
        } header: {
            HStack {
                Text(L("Community Themes"))
                Spacer()
                Button {
                    Task { await model.refreshCommunityThemes() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(model.communityLoading)
                .accessibilityLabel(L("Refresh community themes"))
            }
        } footer: {
            Text(L("Fetched live from jaycetheog081-ux.github.io/iconlibrary. New themes uploaded to the website show up here automatically — no app update needed."))
        }

        if let error = model.communityError, !model.communityThemes.isEmpty {
            Section {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func communityRow(_ theme: CommunityTheme) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                if let url = IconThemeStore.libraryURL(theme.preview) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            Image(systemName: "square.grid.2x2")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Image(systemName: "square.grid.2x2")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(theme.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text("by " + ((theme.author?.isEmpty == false) ? (theme.author ?? "community") : "community"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let desc = theme.description, !desc.isEmpty {
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let count = theme.iconCount, count > 0 {
                    Text("\(count) icons · .aicon")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            if model.downloadingThemeID == theme.id {
                ProgressView()
                    .padding(.top, 8)
            } else {
                Button {
                    Task {
                        if await model.downloadCommunityTheme(theme) {
                            tab = .imported
                        }
                    }
                } label: {
                    Text(L("Get"))
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Plug.accent)
                .controlSize(.small)
                .disabled(model.downloadingThemeID != nil || model.busy)
            }
        }
        .padding(.vertical, 4)
    }

    private func titleBinding(index: Int) -> Binding<String> {
        Binding(
            get: {
                guard model.pendingIcons.indices.contains(index) else { return "" }
                return model.pendingIcons[index].title
            },
            set: { value in
                guard model.pendingIcons.indices.contains(index) else { return }
                model.pendingIcons[index].title = value
            }
        )
    }

    private func beginPicking() {
        model.importFailure = nil
        var types: [UTType] = [.item, .data]
        if let aiconType = UTType(filenameExtension: "aicon") {
            types.insert(aiconType, at: 0)
        }
        let presented = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: true) { urls in
            guard !urls.isEmpty else { return }
            model.beginImport(urls: urls)
        }
        if !presented {
            model.importFailure = "Could not open the file picker."
        }
    }
}

private struct EmptyStateRow: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}
