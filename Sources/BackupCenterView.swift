import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PlugProfileFile: Identifiable {
    let id = UUID()
    let url: URL
    let date: Date
    let size: Int

    var name: String { url.deletingPathExtension().lastPathComponent }
}

final class BackupCenterModel: ObservableObject {
    @Published var backups: [PlugProfileFile] = []
    @Published var message = ""
    @Published var working = false
    @Published var storageSummary = ""

    private let fm = FileManager.default
    private let keys: [String] = ["plug.", "gestalt_", "sb_", "pref_", "autoRespring", "promptBeforeRespring"]

    var directory: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Plug/Backups", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() { reload() }

    func reload() {
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles])) ?? []
        backups = files
            .filter { $0.pathExtension.lowercased() == "plugprofile" }
            .compactMap { url in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                return PlugProfileFile(url: url,
                                       date: values?.contentModificationDate ?? Date(),
                                       size: values?.fileSize ?? 0)
            }
            .sorted { $0.date > $1.date }
    }

    private func collectValues() -> [String: Any] {
        var out: [String: Any] = [:]
        let defaults = UserDefaults.standard
        for (key, value) in defaults.dictionaryRepresentation() {
            guard keys.contains(where: { key.hasPrefix($0) }) else { continue }
            if key == "Plug.sandboxTokens.v1" || key == "Plug.helperToken.v1" { continue }
            if JSONSerialization.isValidJSONObject([key: value]) { out[key] = value }
        }
        return out
    }

    private func snapshotData() -> Data? {
        let payload: [String: Any] = [
            "format": "plugprofile",
            "version": 1,
            "createdAt": ISO8601DateFormatter().string(from: Date()),
            "ios": IOSRuntime.version.displayVersionWithBuild,
            "values": collectValues()
        ]
        guard JSONSerialization.isValidJSONObject(payload) else { return nil }
        return try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    @discardableResult
    func createBackup() -> URL? {
        guard let data = snapshotData() else {
            message = "Could not serialize the current settings."
            return nil
        }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let url = directory.appendingPathComponent("Plug-Profile-\(f.string(from: Date())).plugprofile")
        do {
            try data.write(to: url, options: .atomic)
            reload()
            // Keep the newest 10 local snapshots.
            if backups.count > 10 {
                for old in backups.dropFirst(10) { try? fm.removeItem(at: old.url) }
                reload()
            }
            message = "Saved profile \(url.lastPathComponent)."
            return url
        } catch {
            message = "Backup failed: \(error.localizedDescription)"
            return nil
        }
    }

    func exportProfile() {
        guard let data = snapshotData() else {
            message = "Could not serialize the current settings."
            return
        }
        let url = fm.temporaryDirectory.appendingPathComponent("Plug-Profile.plugprofile")
        do {
            try data.write(to: url, options: .atomic)
            if !PlugSharePresenter.shared.present(fileURL: url) {
                message = "Could not open the share sheet."
            } else {
                message = "Profile ready to share."
            }
        } catch {
            message = "Export failed: \(error.localizedDescription)"
        }
    }

    func importProfile(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let values = obj["values"] as? [String: Any] else {
                message = "That file is not a valid Plug profile."
                return
            }
            var count = 0
            for (key, value) in values where keys.contains(where: { key.hasPrefix($0) }) {
                UserDefaults.standard.set(value, forKey: key)
                count += 1
            }
            message = "Imported \(count) settings. Reopen screens to see saved toggles."
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
    }

    func exportAllData() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let plugDir = docs.appendingPathComponent("Plug", isDirectory: true)
        var files: [String: Data] = [:]
        var total = 0
        if let en = fm.enumerator(at: plugDir, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let url as URL in en {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                guard let data = try? Data(contentsOf: url), data.count < 8 * 1024 * 1024 else { continue }
                total += data.count
                if total > 64 * 1024 * 1024 { break }
                let rel = url.path.hasPrefix(plugDir.path) ? String(url.path.dropFirst(plugDir.path.count + 1)) : url.lastPathComponent
                files["Plug/\(rel)"] = data
            }
        }
        let manifest: [String: Any] = ["format": "plugdata", "version": 1, "createdAt": ISO8601DateFormatter().string(from: Date()), "fileCount": files.count]
        if let meta = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]) {
            files["plugdata.json"] = meta
        }
        guard !files.isEmpty else { message = "Nothing to export yet."; return }
        var err: NSString?
        guard let zip = plug_zip_store(files, &err) else {
            message = "Export failed: \((err as String?) ?? "zip failed")"
            return
        }
        let url = fm.temporaryDirectory.appendingPathComponent("Plug-Data.pdata")
        do {
            try zip.write(to: url, options: .atomic)
            if PlugSharePresenter.shared.present(fileURL: url) {
                message = "Exported \(files.count - 1) Plug data file(s)."
            } else {
                message = "Could not open the share sheet."
            }
        } catch {
            message = "Export failed: \(error.localizedDescription)"
        }
    }

    func importAllData(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { message = "Could not read the archive."; return }
        let tmp = fm.temporaryDirectory.appendingPathComponent("plugdata-\(UUID().uuidString)", isDirectory: true)
        do { try fm.createDirectory(at: tmp, withIntermediateDirectories: true) } catch { message = "Could not prepare import."; return }
        defer { try? fm.removeItem(at: tmp) }
        var err: NSString?
        guard plug_unzip_data(data, tmp.path, &err) else {
            message = "Invalid .pdata archive: \((err as String?) ?? "unzip failed")"
            return
        }
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let plugDir = docs.appendingPathComponent("Plug", isDirectory: true)
        var restored = 0
        if let en = fm.enumerator(at: tmp, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let file as URL in en {
                guard file.lastPathComponent != "plugdata.json" else { continue }
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                let rel = String(file.path.dropFirst(tmp.path.count + 1))
                guard rel.hasPrefix("Plug/") else { continue }
                let dest = docs.appendingPathComponent(rel)
                do {
                    try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if let existing = try? Data(contentsOf: dest), existing == (try? Data(contentsOf: file)) { continue }
                    try Data(contentsOf: file).write(to: dest, options: .atomic)
                    restored += 1
                } catch { continue }
            }
        }
        reload()
        message = "Imported \(restored) data file(s). Reopen screens to see restored data."
    }

    func apply(_ file: PlugProfileFile) {
        importProfile(from: file.url)
    }

    func delete(_ file: PlugProfileFile) {
        try? fm.removeItem(at: file.url)
        reload()
    }

    func refreshStorage() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let plugDir = docs.appendingPathComponent("Plug", isDirectory: true)
        var parts: [String] = []
        for sub in ["Backups", "Cache", "Tendies", "PasscodeThemes", "Incoming"] {
            let dir = plugDir.appendingPathComponent(sub, isDirectory: true)
            var size = 0
            if let en = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) {
                for case let url as URL in en {
                    if let values = try? url.resourceValues(forKeys: [.fileSizeKey]), let fileSize = values.fileSize {
                        size += fileSize
                    }
                }
            }
            parts.append("\(sub): \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))")
        }
        storageSummary = parts.joined(separator: " · ")
    }

    func verifyBackups() -> String {
        var issues: [String] = []
        let icon = IconThemeStore.shared
        if icon.hasLayoutBackup {
            if let date = icon.backupDate { _ = date }
        }
        let pass = KeypadThemeStore.shared
        if pass.hasBackup {
            let original = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("KeypadArtworkOriginals/Originals.plist")
            if !fm.fileExists(atPath: original.path) { issues.append("Passcode backup manifest missing") }
        }
        for file in backups {
            if let data = try? Data(contentsOf: file.url),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               obj["values"] is [String: Any] { continue }
            issues.append("Bad profile: \(file.name)")
        }
        return issues.isEmpty ? "Backups verified: no issues found." : issues.joined(separator: "; ")
    }

    func clearCache() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let cache = docs.appendingPathComponent("Plug/Cache", isDirectory: true)
        try? fm.removeItem(at: cache)
        refreshStorage()
        message = "Cache cleared."
    }

    func iconSummary() -> String {
        let store = IconThemeStore.shared
        let records = (try? store.readRecords().count) ?? 0
        let layout = store.hasLayoutBackup ? "layout backed up" : "no layout backup"
        return "\(records) custom icon(s) · \(layout)"
    }

    func passcodeSummary() -> String {
        KeypadThemeStore.shared.hasBackup ? "Original keypad artwork saved" : "No keypad backup yet"
    }

    func wallpaperSummary() -> String {
        "\(PosterStore.installedWallpapers().count) installed wallpaper(s)"
    }
}

struct BackupCenterView: View {
    @EnvironmentObject private var model: PlugModel
    @StateObject private var center = BackupCenterModel()
    @State private var confirmPanic = false
    @State private var confirmUnapply = false
    @State private var confirmRestoreIcons = false
    @State private var confirmRestorePasscode = false
    @State private var confirmRemoveWallpapers = false
    @State private var profileToApply: PlugProfileFile?
    @State private var localMessage = ""
    @State private var busyLocal = false

    var body: some View {
        List {
            Section {
                LabeledContent("Escape") {
                    Text(model.escapeActive ? "Active · \(model.escapeProvider)" : "Offline")
                        .foregroundStyle(model.escapeActive ? Plug.green : Plug.orange)
                }
                LabeledContent("Icons", value: center.iconSummary())
                LabeledContent("Passcode", value: center.passcodeSummary())
                LabeledContent("Wallpapers", value: center.wallpaperSummary())
            } header: {
                Text("Current State")
            }

            Section {
                Button {
                    if let url = center.createBackup() {
                        localMessage = "Saved \(url.lastPathComponent)"
                    } else {
                        localMessage = center.message
                    }
                } label: {
                    Label("Create Backup", systemImage: "externaldrive.fill.badge.plus")
                }
                .disabled(center.working)

                Button {
                    center.exportProfile()
                    localMessage = center.message
                } label: {
                    Label("Export Profile", systemImage: "square.and.arrow.up")
                }

                Button {
                    importProfilePicker()
                } label: {
                    Label("Import Profile", systemImage: "square.and.arrow.down")
                }
                Button {
                    center.exportAllData()
                    localMessage = center.message
                } label: {
                    Label("Export All App Data (.pdata)", systemImage: "archivebox")
                }
                Button {
                    importDataPicker()
                } label: {
                    Label("Import App Data (.pdata)", systemImage: "archivebox.fill")
                }
            } header: {
                Text("Profiles")
            } footer: {
                Text("A Plug Profile stores pinned tools, respring/language settings and saved tweak toggles. System-file backups stay separate and restorable below.")
            }

            Section {
                Button {
                    confirmRestoreIcons = true
                } label: {
                    Label("Restore Icons & Original Layout", systemImage: "app.badge.checkmark")
                }
                Button {
                    confirmRestorePasscode = true
                } label: {
                    Label("Restore Original Passcode Keypad", systemImage: "lock.rotation")
                }
                Button {
                    model.restoreBlacklists()
                    localMessage = model.blacklistMessage
                } label: {
                    Label("Restore Certificate Blacklists", systemImage: "checkmark.seal")
                }
                .disabled(model.blacklistBusy)
                Button(role: .destructive) {
                    confirmRemoveWallpapers = true
                } label: {
                    Label("Remove Installed Wallpapers", systemImage: "photo.on.rectangle.angled")
                }
            } header: {
                Text("Restore Options")
            }

            Section {
                Button(role: .destructive) {
                    confirmUnapply = true
                } label: {
                    Label("Unapply All Tweaks", systemImage: "trash.fill")
                }
                .disabled(model.busy || model.panicBusy)
                Button(role: .destructive) {
                    confirmPanic = true
                } label: {
                    Label("Panic Restore", systemImage: "exclamationmark.triangle.fill")
                }
                .disabled(model.busy || model.panicBusy)
            } header: {
                Text("Emergency")
            } footer: {
                Text("Unapply All Tweaks restores every system-file backup Plug made, removes custom icons, keypad artwork, wallpapers and status bar overrides, restores original fonts, clears saved tweak toggles, then resprings. Panic Restore is the faster emergency reset.")
            }

            Section {
                if !center.storageSummary.isEmpty {
                    Text(center.storageSummary).font(.caption).foregroundStyle(.secondary)
                }
                Button {
                    localMessage = center.verifyBackups()
                } label: {
                    Label("Verify Backups & Profiles", systemImage: "checkmark.shield")
                }
                Button(role: .destructive) {
                    center.clearCache()
                    localMessage = center.message
                } label: {
                    Label("Clear Community Cache", systemImage: "trash")
                }
            } header: {
                Text("Storage & Integrity")
            }

            if !center.backups.isEmpty {
                Section {
                    ForEach(center.backups) { file in
                        Button {
                            profileToApply = file
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text("\(file.date.formatted(date: .abbreviated, time: .shortened)) · \(ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) {
                                center.delete(file)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Saved Profiles")
                } footer: {
                    Text("Tap a saved profile to apply its settings.")
                }
            }

            if !localMessage.isEmpty || !center.message.isEmpty {
                Section("Status") {
                    Text(localMessage.isEmpty ? center.message : localMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { center.reload(); center.refreshStorage() }
        .confirmationDialog("Restore icons and original Home Screen layout?", isPresented: $confirmRestoreIcons, titleVisibility: .visible) {
            Button("Restore") { restoreIcons() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes custom WebClip icons and restores the saved IconState layout. Requires the escape lease.")
        }
        .confirmationDialog("Restore original passcode keypad artwork?", isPresented: $confirmRestorePasscode, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { restorePasscode() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Restores the keypad PNGs saved before the first passcode theme apply.")
        }
        .confirmationDialog("Remove installed custom wallpapers?", isPresented: $confirmRemoveWallpapers, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { removeWallpapers() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes the PosterBoard descriptors installed by Plug.")
        }
        .confirmationDialog("Apply this saved profile?", isPresented: Binding(
            get: { profileToApply != nil },
            set: { if !$0 { profileToApply = nil } }
        ), titleVisibility: .visible) {
            Button("Apply Profile") {
                if let file = profileToApply {
                    center.apply(file)
                    localMessage = center.message
                }
                profileToApply = nil
            }
            Button("Cancel", role: .cancel) { profileToApply = nil }
        } message: {
            Text("Saved toggles and pinned tools will be restored. System modifications are not changed.")
        }
        .confirmationDialog("Delete and unapply all tweaks from the device?", isPresented: $confirmUnapply, titleVisibility: .visible) {
            Button("Unapply All Tweaks", role: .destructive) { model.unapplyAllTweaks() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Restores every backup Plug made, removes custom icons, keypad artwork, wallpapers and status bar overrides, restores original fonts, clears tweak toggles and resprings. Imported IPAs, credentials and backups stay saved.")
        }
        .confirmationDialog("Are you sure you want to run Panic Restore?", isPresented: $confirmPanic, titleVisibility: .visible) {
            Button("Panic Restore", role: .destructive) { model.performPanicRestore() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This restores backups and resprings SpringBoard. Unsaved Home Screen layout changes may be lost if a layout backup exists.")
        }
        .overlay {
            if busyLocal {
                ProgressView().padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func importProfilePicker() {
        var types: [UTType] = []
        if let t = UTType(filenameExtension: "plugprofile") { types.append(t) }
        types.append(.data)
        let ok = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: false) { urls in
            guard let url = urls.first else { return }
            DispatchQueue.main.async {
                center.importProfile(from: url)
                localMessage = center.message
            }
        }
        if !ok { localMessage = "Could not open the file picker." }
    }

    private func importDataPicker() {
        var types: [UTType] = []
        if let t = UTType(filenameExtension: "pdata") { types.append(t) }
        types.append(.data)
        let ok = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: false) { urls in
            guard let url = urls.first else { return }
            DispatchQueue.main.async {
                center.importAllData(from: url)
                localMessage = center.message
            }
        }
        if !ok { localMessage = "Could not open the file picker." }
    }

    private func restoreIcons() {
        guard !busyLocal else { return }
        busyLocal = true
        localMessage = "Restoring icons and layout…"
        Task.detached(priority: .userInitiated) {
            let linesCollector = LineCollector(tag: "icons")
            if !mdc_status().active { _ = mdc_open(.auto) }
            do {
                if IconThemeStore.shared.hasLayoutBackup {
                    try IconThemeStore.shared.restoreAll { linesCollector.add($0) }
                } else {
                    for record in try IconThemeStore.shared.readRecords() {
                        try IconThemeStore.shared.restore(record) { linesCollector.add($0) }
                    }
                }
                let lines = linesCollector.snapshot
                mdc_respring()
                await MainActor.run {
                    busyLocal = false
                    localMessage = lines.last ?? "Icons restored."
                    center.reload()
                }
            } catch {
                await MainActor.run {
                    busyLocal = false
                    localMessage = "Restore failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func restorePasscode() {
        guard !busyLocal else { return }
        busyLocal = true
        localMessage = "Restoring passcode keypad…"
        Task.detached(priority: .userInitiated) {
            let result: Result<KeypadThemeStore.Report, Error> = {
                do { return .success(try KeypadThemeStore.shared.restore { _ in }) }
                catch { return .failure(error) }
            }()
            await MainActor.run {
                busyLocal = false
                switch result {
                case .success(let report):
                    localMessage = "Restored \(report.fileCount) keypad image(s). Respring to see it."
                case .failure(let error):
                    localMessage = "Restore failed: \(PasscodeThemeErrorText.message(error))"
                }
            }
        }
    }

    private func removeWallpapers() {
        guard !busyLocal else { return }
        busyLocal = true
        localMessage = "Removing wallpapers…"
        Task.detached(priority: .userInitiated) {
            let result: Result<Void, Error> = {
                do { try PosterStore.reset { _ in }; return .success(()) }
                catch { return .failure(error) }
            }()
            await MainActor.run {
                busyLocal = false
                switch result {
                case .success: localMessage = "Installed wallpapers removed."
                case .failure(let error): localMessage = "Remove failed: \(error.localizedDescription)"
                }
            }
        }
    }
}
