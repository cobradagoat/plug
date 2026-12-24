// SPDX-License-Identifier: GPL-3.0-only
// Imported icon themes + community .aicon library.
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

struct IconImport: Identifiable {
    let id = UUID()
    var bundleID: String
    var title: String
    let png: Data

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "tif", "tiff", "bmp", "gif"
    ]

    private static func scopedData(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    private static func isArchiveData(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let b = [UInt8](data.prefix(4))
        return (b[0] == 0x50 && b[1] == 0x4b && (b[2] == 0x03 || b[2] == 0x05 || b[2] == 0x07))
    }

    private static func isImageData(_ data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        let b = [UInt8](data.prefix(12))
        if b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47 { return true } // PNG
        if b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff { return true } // JPEG
        if b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46 { return true } // GIF
        if b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 &&
           b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50 { return true } // WebP
        return false
    }

    private static func displayTitle(from filenameStem: String) -> String {
        let cleaned = filenameStem
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? L("Custom Icon") : cleaned
    }

    /// Reads image files and .aicon/.zip archives. Archive detection uses magic
    /// bytes as well as extension so files copied by iOS without a preserved
    /// extension still import. Bundle-ID filenames are mapped automatically;
    /// any other image is imported with an empty bundleID so the review screen
    /// can ask the user which app it targets.
    static func readSources(_ urls: [URL], titles: [String: String]) throws -> [IconImport] {
        var imageURLs: [URL] = []
        var tempDirs: [URL] = []
        defer { for dir in tempDirs { try? FileManager.default.removeItem(at: dir) } }
        let fm = FileManager.default
        for url in urls {
            let data: Data
            do {
                data = try scopedData(url)
            } catch {
                throw IconThemeError.invalidInput("Cannot open \(url.lastPathComponent) · \(error.localizedDescription)")
            }
            if isArchiveData(data) {
                let dir = fm.temporaryDirectory.appendingPathComponent("plug-aicon-\(UUID().uuidString)", isDirectory: true)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                tempDirs.append(dir)
                var err: NSString?
                guard plug_unzip_data(data, dir.path, &err) else {
                    throw IconThemeError.invalidInput("Cannot read .aicon archive · " + (err as String? ?? url.lastPathComponent))
                }
                var found: [URL] = []
                if let en = fm.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey]) {
                    for case let file as URL in en {
                        let name = file.lastPathComponent
                        if name.hasPrefix(".") || file.pathComponents.contains("__MACOSX") { continue }
                        guard imageExtensions.contains(file.pathExtension.lowercased()) else { continue }
                        let values = try? file.resourceValues(forKeys: [.isRegularFileKey])
                        if values?.isRegularFile == false { continue }
                        found.append(file)
                    }
                }
                guard !found.isEmpty else {
                    throw IconThemeError.invalidInput("No images found in \(url.lastPathComponent). Expected a ZIP containing <bundleID>.png files (or image files you will assign to apps).")
                }
                imageURLs.append(contentsOf: found)
            } else if imageExtensions.contains(url.pathExtension.lowercased()) || isImageData(data) {
                imageURLs.append(url)
            } else {
                throw IconThemeError.invalidInput("Not an .aicon archive or image · " + url.lastPathComponent)
            }
        }
        return try read(imageURLs, titles: titles)
    }

    /// Downsamples while the source URL / extracted temp file is still available.
    /// Accepts any ImageIO-decodable image (PNG, JPEG, WebP, HEIC) and keeps only
    /// a 256x256 PNG in memory.
    static func read(_ urls: [URL], titles: [String: String]) throws -> [IconImport] {
        var seen = Set<String>()
        var icons: [IconImport] = []
        var firstError: Error?
        for url in urls {
            try Task.checkCancellation()
            let stem = url.deletingPathExtension().lastPathComponent
            let validID = IconLayout.validBundleID(stem)
            if validID && seen.contains(stem.lowercased()) { continue }
            let png: Data
            do {
                png = try autoreleasepool {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let options: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 512,
                    ]
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                          CGImageSourceGetCount(source) > 0,
                          let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                          let data = Skins.png(from: UIImage(cgImage: cg), size: CGSize(width: 256, height: 256)) else {
                        throw IconThemeError.invalidInput(L("Cannot read image") + " · " + url.lastPathComponent)
                    }
                    return data
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if firstError == nil { firstError = error }
                continue
            }
            let bundleID = validID ? stem : ""
            let title: String
            if validID {
                title = titles[bundleID] ?? IconThemeStore.friendlyName(for: bundleID)
            } else {
                title = displayTitle(from: stem)
            }
            icons.append(IconImport(bundleID: bundleID, title: title, png: png))
            if validID { seen.insert(stem.lowercased()) }
        }
        guard !icons.isEmpty else {
            throw firstError ?? IconThemeError.invalidInput(L("No readable images found"))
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
    let initialURL: URL?
    @State private var didHandleInitial = false
    @State private var hideOriginal = true
    @State private var tab: ThemeImportTab = .imported

    init(initialURL: URL? = nil) {
        self.initialURL = initialURL
    }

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
        .plugScreenBackground()
        .navigationTitle(L("Icon Themes"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if tab == .imported && model.pendingIcons.count > 1 {
                ToolbarItem(placement: .navigationBarLeading) {
                    EditButton()
                }
            }
            if tab == .imported {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Apply") + " (\(model.pendingIcons.count))") {
                        let selected = model.pendingIcons.map { icon -> IconImport in
                            var copy = icon
                            copy.bundleID = icon.bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                            copy.title = icon.title.trimmingCharacters(in: .whitespacesAndNewlines)
                            return copy
                        }
                        let hide = hideOriginal
                        model.clearPendingImport()
                        dismiss()
                        Task {
                            await model.applyBatch(selected, hideOriginal: hide)
                        }
                    }
                    .disabled(!canApplyPending)
                }
            }
        }
        .refreshable {
            if tab == .community {
                await model.refreshCommunityThemes()
            }
        }
        .task {
            if let initialURL, !didHandleInitial {
                didHandleInitial = true
                tab = .imported
                model.beginImport(urls: [initialURL])
            }
            if model.homeApps.isEmpty {
                await model.refreshApps()
            }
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
            Text(L("Select an .aicon/ZIP archive or images. Files named by Bundle ID (for example com.apple.Maps.png) map automatically; any other image can be assigned to an app in the review list below."))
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
            if model.pendingIcons.contains(where: { !IconLayout.validBundleID($0.bundleID) }) {
                Section {
                    Button {
                        Task { await model.autoMatchPendingToInstalledApps() }
                    } label: {
                        Label(L("Auto-match target apps from Home Screen"), systemImage: "wand.and.stars")
                    }
                } footer: {
                    Text(L("Fills empty Bundle IDs by matching icon titles to installed Home Screen app names."))
                }
            }
            Section {
                ForEach(Array(model.pendingIcons.enumerated()), id: \.element.id) { pair in
                    pendingRow(index: pair.offset)
                }
                .onDelete { offsets in
                    model.pendingIcons.remove(atOffsets: offsets)
                }
                .onMove { source, destination in
                    model.pendingIcons.move(fromOffsets: source, toOffset: destination)
                }
            } header: {
                Text(L("Icons to Apply"))
            } footer: {
                Text(canApplyPending ? L("Review titles and target apps, then tap Apply.") : L("Every icon needs a display title and a valid target Bundle ID before you can apply."))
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
        .contextMenu {
            Link(destination: URL(string: "https://github.com/jaycetheog081-ux/iconlibrary/issues/new?title=Broken%20theme")!) {
                Label("Report Broken Theme", systemImage: "exclamationmark.bubble")
            }
        }
    }

    private var canApplyPending: Bool {
        guard !model.importReading, !model.busy, !model.pendingIcons.isEmpty else { return false }
        var seen = Set<String>()
        for icon in model.pendingIcons {
            let id = icon.bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard IconLayout.validBundleID(id), seen.insert(id.lowercased()).inserted else { return false }
            if icon.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        }
        return true
    }

    private func pendingRow(index: Int) -> some View {
        let icon = model.pendingIcons.indices.contains(index)
            ? model.pendingIcons[index]
            : IconImport(bundleID: "", title: "", png: Data())
        let validID = IconLayout.validBundleID(icon.bundleID.trimmingCharacters(in: .whitespacesAndNewlines))
        return HStack(alignment: .top, spacing: 12) {
            IconThumb(data: icon.png)
            VStack(alignment: .leading, spacing: 6) {
                TextField(L("Title"), text: titleBinding(index: index))
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 8) {
                    TextField(L("Bundle ID (e.g. com.apple.Maps)"), text: bundleBinding(index: index))
                        .font(.caption.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(validID ? Color.secondary : Plug.red)
                    if model.homeApps.isEmpty {
                        Button(L("Apps")) {
                            Task { await model.refreshApps() }
                        }
                        .font(.caption2.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    } else {
                        Menu {
                            ForEach(model.homeApps) { app in
                                Button(app.displayName + " · " + app.bundleID) {
                                    chooseApp(app, index: index)
                                }
                            }
                        } label: {
                            Image(systemName: "list.bullet.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L("Choose target app"))
                    }
                }
                if !validID {
                    Text(L("Choose a target app or enter its Bundle ID."))
                        .font(.caption2)
                        .foregroundStyle(Plug.red)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func chooseApp(_ app: HomeScreenApp, index: Int) {
        guard model.pendingIcons.indices.contains(index) else { return }
        let old = model.pendingIcons[index]
        let genericTitle = old.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !IconLayout.validBundleID(old.bundleID)
            || old.title == IconThemeStore.friendlyName(for: old.bundleID)
        if genericTitle {
            model.pendingIcons[index].title = app.displayName
        }
        model.pendingIcons[index].bundleID = app.bundleID
    }

    private func bundleBinding(index: Int) -> Binding<String> {
        Binding(
            get: {
                guard model.pendingIcons.indices.contains(index) else { return "" }
                return model.pendingIcons[index].bundleID
            },
            set: { value in
                guard model.pendingIcons.indices.contains(index) else { return }
                model.pendingIcons[index].bundleID = value
            }
        )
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
