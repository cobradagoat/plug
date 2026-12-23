import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Stores imported `.tendies` packs inside the app's Documents directory so
/// they survive picker cleanup and temporarily cached URLs.
final class TendiesStaging {
    static let shared = TendiesStaging()

    private let fm = FileManager.default
    let directory: URL

    private init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        directory = docs.appendingPathComponent("Plug/Tendies", isDirectory: true)
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func files() -> [URL] {
        let urls = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return urls.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    @discardableResult
    func add(_ source: URL) -> URL? {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        var name = source.lastPathComponent
        if name.isEmpty { name = "Wallpaper-\(UUID().uuidString).tendies" }
        let dest = directory.appendingPathComponent(name)
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            do {
                try fm.copyItem(at: source, to: dest)
            } catch {
                let data = try Data(contentsOf: source)
                try data.write(to: dest, options: .atomic)
            }
            return dest
        } catch {
            return nil
        }
    }

    @discardableResult
    func store(data: Data, fileName: String) -> URL? {
        var name = fileName
        if name.isEmpty { name = "Wallpaper-\(UUID().uuidString).tendies" }
        let dest = directory.appendingPathComponent(name)
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try data.write(to: dest, options: .atomic)
            return dest
        } catch {
            return nil
        }
    }

    func remove(_ url: URL) {
        try? fm.removeItem(at: url)
    }

    func removeAll() {
        for url in files() { try? fm.removeItem(at: url) }
    }
}

struct LiveWallpaperView: View {
    let initialURL: URL?
    @State private var didHandleInitial = false
    @State private var staged: [URL] = []
    @State private var installed: [PosterStore.InstalledWallpaper] = []
    @State private var busy = false
    @State private var busyTitle = ""
    @State private var alertMessage: String?
    @State private var offerOpenPosterBoard = false
    @State private var showRemoveAllConfirm = false
    @State private var showClearStagedConfirm = false

    init(initialURL: URL? = nil) {
        self.initialURL = initialURL
    }

    var body: some View {
        List {
            getSection
            stagedSection
            applySection
            if !installed.isEmpty { installedSection }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Live Wallpapers")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            reload()
            if let initialURL, !didHandleInitial {
                didHandleInitial = true
                if TendiesStaging.shared.add(initialURL) == nil {
                    alertMessage = "Could not copy the shared .tendies file."
                    offerOpenPosterBoard = false
                }
                reload()
            }
        }
        .overlay {
            if busy {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(busyTitle).font(.footnote)
                    }
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .alert("Live Wallpapers", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil; offerOpenPosterBoard = false } }
        )) {
            if offerOpenPosterBoard {
                Button("Open PosterBoard") {
                    alertMessage = nil
                    offerOpenPosterBoard = false
                    BQOpenPosterBoard()
                }
                Button("OK", role: .cancel) { alertMessage = nil; offerOpenPosterBoard = false }
            } else {
                Button("OK", role: .cancel) { alertMessage = nil }
            }
        } message: {
            Text(alertMessage ?? "")
        }
        .confirmationDialog("Remove all added .tendies files?", isPresented: $showClearStagedConfirm, titleVisibility: .visible) {
            Button("Remove All", role: .destructive) {
                TendiesStaging.shared.removeAll()
                reload()
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Remove all installed wallpapers?", isPresented: $showRemoveAllConfirm, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { resetInstalled() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the wallpaper descriptors installed by Plug from PosterBoard.")
        }
    }

    // MARK: - Sections

    private var getSection: some View {
        Section {
            Button {
                pickTendies()
            } label: {
                Label("Import .tendies Files", systemImage: "square.and.arrow.down")
            }
            .disabled(busy)

            NavigationLink {
                CommunityWallpapersView()
            } label: {
                Label("Browse Community Wallpapers", systemImage: "globe")
            }
        } header: {
            Text("Add Wallpapers")
        } footer: {
            Text("A .tendies file is a PosterBoard wallpaper pack (a ZIP of descriptor folders). Import up to about five packs at a time.")
        }
    }

    private var stagedSection: some View {
        Section {
            if staged.isEmpty {
                Text("No .tendies files added yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(staged, id: \.self) { url in
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .foregroundStyle(.secondary)
                        Text(url.deletingPathExtension().lastPathComponent)
                            .lineLimit(1)
                        Spacer()
                        Text(fileSize(url))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
                .onDelete { offsets in
                    for index in offsets where staged.indices.contains(index) {
                        TendiesStaging.shared.remove(staged[index])
                    }
                    reload()
                }
                Button(role: .destructive) {
                    showClearStagedConfirm = true
                } label: {
                    Label("Remove All Added Files", systemImage: "trash")
                }
                .disabled(busy)
            }
        } header: {
            HStack {
                Text("Ready to Apply")
                Spacer()
                if !staged.isEmpty { Text("\(staged.count)").foregroundStyle(.secondary) }
            }
        } footer: {
            if staged.count > 5 {
                Text("More than five packs at once is not recommended — apply in smaller batches.")
                    .foregroundStyle(.orange)
            }
        }
    }

    private var applySection: some View {
        Section {
            Button {
                applyStaged()
            } label: {
                Label("Apply Wallpapers", systemImage: "wand.and.stars")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy || staged.isEmpty)
        } footer: {
            Text("Writes the imported descriptors into PosterBoard. Open PosterBoard afterwards, then close it from the App Switcher to finish applying.")
        }
    }

    private var installedSection: some View {
        Section {
            ForEach(installed) { item in
                HStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).lineLimit(1)
                        Text(item.date, style: .date)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let items = offsets.compactMap { installed.indices.contains($0) ? installed[$0] : nil }
                installed.remove(atOffsets: offsets)
                removeInstalled(items)
            }
            Button(role: .destructive) {
                showRemoveAllConfirm = true
            } label: {
                Label("Remove All Installed Wallpapers", systemImage: "trash")
            }
            .disabled(busy)
        } header: {
            Text("Installed Wallpapers")
        } footer: {
            Text("Swipe a wallpaper to remove just that descriptor. Open PosterBoard and close it from the App Switcher after changes.")
        }
    }

    // MARK: - Actions

    private func reload() {
        staged = TendiesStaging.shared.files()
        installed = PosterStore.installedWallpapers()
    }

    private func fileSize(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private func pickTendies() {
        var types: [UTType] = []
        if let tendies = UTType(filenameExtension: "tendies") { types.append(tendies) }
        if let zip = UTType(filenameExtension: "zip") { types.append(zip) }
        types.append(.data)
        let presented = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: true) { urls in
            guard !urls.isEmpty else { return }
            DispatchQueue.main.async {
                var failed = 0
                for url in urls {
                    if TendiesStaging.shared.add(url) == nil { failed += 1 }
                }
                reload()
                if failed > 0 {
                    alertMessage = "\(failed) of \(urls.count) file(s) could not be copied."
                    offerOpenPosterBoard = false
                }
            }
        }
        if !presented {
            alertMessage = "Could not open the file picker."
            offerOpenPosterBoard = false
        }
    }

    private func applyStaged() {
        guard !busy, !staged.isEmpty else { return }
        let urls = staged
        busy = true
        busyTitle = "Applying wallpapers…"
        let collector = LineCollector(tag: "poster")
        Task.detached(priority: .userInitiated) {
            let result: Result<PosterStore.Report, Error> = {
                do {
                    return .success(try PosterStore.apply(at: urls, log: { collector.add($0) }))
                } catch {
                    collector.add("FAIL: \(error.localizedDescription)")
                    return .failure(error)
                }
            }()
            await MainActor.run {
                busy = false
                reload()
                switch result {
                case .success(let report):
                    LogCenter.shared.append("[Plug] PosterBoard: installed \(report.written) wallpaper descriptor(s)")
                    alertMessage = "Applied \(report.written) wallpaper descriptor(s). Open PosterBoard, then close it from the App Switcher to see them."
                    offerOpenPosterBoard = true
                case .failure(let error):
                    alertMessage = error.localizedDescription
                    offerOpenPosterBoard = false
                }
            }
        }
    }

    private func removeInstalled(_ items: [PosterStore.InstalledWallpaper]) {
        guard !busy, !items.isEmpty else { return }
        busy = true
        busyTitle = "Removing wallpapers…"
        Task.detached(priority: .userInitiated) {
            for item in items {
                try? PosterStore.remove(item) { LogCenter.shared.append("[Plug] \($0)") }
            }
            let fresh = PosterStore.installedWallpapers()
            await MainActor.run {
                busy = false
                installed = fresh
            }
        }
    }

    private func resetInstalled() {
        guard !busy else { return }
        busy = true
        busyTitle = "Removing wallpapers…"
        Task.detached(priority: .userInitiated) {
            let result: Result<Void, Error> = {
                do { try PosterStore.reset { LogCenter.shared.append("[Plug] \($0)") }; return .success(()) }
                catch { return .failure(error) }
            }()
            let fresh = PosterStore.installedWallpapers()
            await MainActor.run {
                busy = false
                installed = fresh
                switch result {
                case .success:
                    alertMessage = "Installed wallpapers removed. Open PosterBoard, then close it from the App Switcher to finish."
                    offerOpenPosterBoard = true
                case .failure(let error):
                    alertMessage = error.localizedDescription
                    offerOpenPosterBoard = false
                }
            }
        }
    }
}
