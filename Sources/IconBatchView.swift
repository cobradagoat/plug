// SPDX-License-Identifier: GPL-3.0-only
// Preview PNGs named after bundle identifiers before applying a theme.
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

struct IconBatchView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: IconThemeModel
    @State private var reading = false
    @State private var icons: [IconImport] = []
    @State private var hideOriginal = true
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(L("Select .aicon / PNG files")) {
                        beginPicking()
                    }
                    .disabled(reading)
                    if reading {
                        ProgressView()
                    }
                    Toggle(L("Auto-hide original app & replace in place"), isOn: $hideOriginal)
                } footer: {
                    Text(L("Select an .aicon archive or PNG files named by Bundle ID, for example com.apple.Maps.png. Review titles before applying."))
                }
                if let failure {
                    Text(failure).foregroundStyle(.red)
                }
                ForEach($icons) { $icon in
                    HStack {
                        IconThumb(data: icon.png)
                        VStack(alignment: .leading) {
                            TextField(L("Title"), text: $icon.title)
                            Text(icon.id).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    icons.remove(atOffsets: offsets)
                }
            }
            .navigationTitle(L("Import icon theme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Apply") + " (\(icons.count))") {
                        let selected = icons
                        let hide = hideOriginal
                        dismiss()
                        Task {
                            await model.applyBatch(selected, hideOriginal: hide)
                        }
                    }
                    .disabled(reading || model.busy || icons.isEmpty || icons.contains {
                        $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    })
                }
            }
        }
    }
    private func beginPicking() {
        failure = nil
        var titles: [String: String] = [:]
        for record in model.records {
            titles[record.bundleID] = record.title
        }
        let existing = titles
        var types: [UTType] = [.item, .data]
        if let aiconType = UTType(filenameExtension: "aicon") {
            types.insert(aiconType, at: 0)
        }
        let presented = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: true) { urls in
            guard !urls.isEmpty else { return }
            reading = true
            icons = []
            failure = nil
            Task {
                defer { reading = false }
                do {
                    icons = try await Task.detached(priority: .userInitiated) {
                        try IconImport.readSources(urls, titles: existing)
                    }.value
                } catch {
                    failure = error.localizedDescription
                }
            }
        }
        if !presented {
            failure = "Could not open the file picker."
        }
    }

}
