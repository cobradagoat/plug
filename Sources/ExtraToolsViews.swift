// Extra tools ported from Facet / Samae: App Badges, Call Recording Tones,
// CarPlay Wallpaper, Configuration Profiles, Cleaner, Change Resolution,
// Video Wallpapers and System Actions.
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - App Badges

struct BadgeToolView: View {
    @StateObject private var model = BadgeModel()
    @State private var query = ""
    @State private var editingApp: AppBadgeItem?
    @State private var badgeDraft = ""
    @State private var confirmClearAll = false

    private var filtered: [AppBadgeItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return model.items }
        return model.items.filter {
            $0.displayName.localizedCaseInsensitiveContains(q) ||
            $0.bundleID.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "app.badge.fill")
                        .foregroundStyle(Plug.red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Custom app badges").font(.subheadline.weight(.semibold))
                        Text("Edit SBApplicationBadgeKey in FrontBoard's applicationState.db. Refresh SpringBoard after applying.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if !model.items.isEmpty {
                    Button(role: .destructive) {
                        confirmClearAll = true
                    } label: {
                        Label("Clear All App Badges", systemImage: "bell.slash")
                    }
                    .disabled(model.busy)
                }
            } header: {
                Text("Badges")
            }

            Section {
                if model.items.isEmpty && !model.busy {
                    Text(model.loaded ? "No apps in the badge database." : "Tap Refresh to load app badges.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(filtered) { item in
                    Button {
                        editingApp = item
                        badgeDraft = item.badge
                    } label: {
                        HStack(spacing: 12) {
                            PlugIconTile(icon: "app.fill", tint: Plug.accent, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(item.bundleID)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            if !item.badge.isEmpty {
                                Text(item.badge)
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Plug.red, in: Capsule())
                            } else {
                                Text("None")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                HStack {
                    Text("Apps")
                    Spacer()
                    if model.busy { ProgressView() }
                }
            }
        }
        .searchable(text: $query, prompt: "Search apps or bundle ID")
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("App Badges")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await model.load(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(model.busy)
            }
        }
        .task { await model.load() }
        .overlay {
            if model.busy {
                ProgressView(model.busyTitle)
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .alert(editingApp?.displayName ?? "App Badge", isPresented: Binding(
            get: { editingApp != nil },
            set: { if !$0 { editingApp = nil } }
        )) {
            TextField("Number or text (empty to clear)", text: $badgeDraft)
            Button("Apply") {
                if let target = editingApp {
                    let value = badgeDraft
                    editingApp = nil
                    Task { await model.setBadge(value, for: target.bundleID) }
                }
            }
            Button("Clear", role: .destructive) {
                if let target = editingApp {
                    editingApp = nil
                    Task { await model.setBadge("", for: target.bundleID) }
                }
            }
            Button("Cancel", role: .cancel) { editingApp = nil }
        } message: {
            Text(editingApp?.bundleID ?? "")
        }
        .alert("Plug", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            if model.suggestRespring {
                Button("Respring SpringBoard") {
                    model.alertMessage = nil
                    model.suggestRespring = false
                    PlugModel.shared.respring()
                }
            }
            Button("OK", role: .cancel) {
                model.alertMessage = nil
                model.suggestRespring = false
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .confirmationDialog("Clear all app badges?", isPresented: $confirmClearAll, titleVisibility: .visible) {
            Button("Clear All", role: .destructive) { Task { await model.clearAll() } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

// MARK: - Call Recording Tones

struct CallTonesView: View {
    @StateObject private var model = ToneModel()

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: statusIcon)
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(statusTint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusTitle).font(.headline)
                        Text(statusDetail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }

            Section {
                Toggle(isOn: silenceBinding) {
                    Text("Silence recording tones")
                }
                .disabled(model.busy || model.locked == true || model.silenced == nil)
            } footer: {
                Text("Replaces the call-recording start/stop disclosure tones with bundled silence. Originals are backed up before the first change. Full power-off reboot may be required.")
            }

            Section {
                LabeledContent("Original tones backed up") {
                    if model.hasBackup {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Plug.green)
                    } else {
                        Image(systemName: "circle.dashed").foregroundStyle(.secondary)
                    }
                }
                Button {
                    Task { await model.restore() }
                } label: {
                    Label("Restore Original Tones", systemImage: "arrow.uturn.backward")
                }
                .disabled(model.busy || !model.hasBackup || model.locked == true)
            } header: {
                Text("Backup")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { model.locked ?? false },
                    set: { value in Task { await model.setLocked(value) } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lock tone files")
                        Text("Marks the disclosure tones immutable. Silence and restore are blocked while locked.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(model.busy)
            } header: {
                Text("Experimental")
            }

            Section {
                Text("Access: \(model.accessMethod)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            } header: {
                Text("Details")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Call Recording Tones")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refresh() }
        .overlay {
            if model.busy {
                ProgressView(model.busyTitle)
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .alert("Plug", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button("OK") { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private var statusIcon: String {
        if model.locked == true { return "lock.fill" }
        return model.silenced == true ? "speaker.slash.fill" : "waveform"
    }

    private var statusTint: Color {
        if model.locked == true { return Plug.orange }
        return model.silenced == true ? Plug.green : Plug.blue
    }

    private var statusTitle: String {
        if model.locked == true { return "Tone files locked" }
        if model.silenced == nil { return "Checking tones…" }
        return model.silenced == true ? "Recording tones silenced" : "Original tones active"
    }

    private var statusDetail: String {
        if model.locked == true { return "Unlock to silence or restore." }
        if model.silenced == true { return "Start/stop disclosure beeps are replaced with silence." }
        return "Toggle below to replace the disclosure tones with silence."
    }

    private var silenceBinding: Binding<Bool> {
        Binding(
            get: { model.silenced ?? false },
            set: { next in
                if next { Task { await model.silence() } }
                else { Task { await model.restore() } }
            }
        )
    }
}

// MARK: - CarPlay Wallpaper

struct CarPlayWallpaperView: View {
    @AppStorage("plug.carplay.channelOrder") private var channelOrderRaw = CPBitmapTemplate.ChannelOrder.bgra.rawValue
    @State private var items: [CarPlayWallpaperItem] = []
    @State private var previews: [String: UIImage] = [:]
    @State private var loading = true
    @State private var busy = false
    @State private var loadError: String?
    @State private var pickingFor: CarPlayWallpaperItem?
    @State private var message: String?

    private var order: CPBitmapTemplate.ChannelOrder {
        CPBitmapTemplate.ChannelOrder(rawValue: channelOrderRaw) ?? .bgra
    }

    var body: some View {
        List {
            Section {
                Label("Connect to CarPlay once so iOS generates its wallpaper cache. Pick a photo for Dark and/or Light, then reconnect CarPlay to see it.", systemImage: "car.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if loading {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading CarPlay cache…").foregroundStyle(.secondary)
                    }
                }
            } else if let loadError {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(loadError).font(.footnote).foregroundStyle(.secondary)
                        Button("Try Again") { Task { await load() } }
                    }
                }
            } else if items.isEmpty {
                Section {
                    Text("No CarPlay wallpaper cache found yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(items) { item in
                        carPlayRow(item)
                    }
                } header: {
                    Text("Wallpaper Slots")
                } footer: {
                    Text("Each slot keeps a backup of the original cache file that you can restore.")
                }
            }

            Section {
                Picker("Channel order", selection: $channelOrderRaw) {
                    ForEach(CPBitmapTemplate.ChannelOrder.allCases) { option in
                        Text(option.label).tag(option.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Color Mapping")
            } footer: {
                Text("If red and blue look swapped after applying, switch channel order and apply again.")
            }

            if let message {
                Section {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("CarPlay Wallpaper")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .overlay {
            if busy {
                ProgressView().padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .alert("Plug", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private func carPlayRow(_ item: CarPlayWallpaperItem) -> some View {
        HStack(spacing: 12) {
            Group {
                if let image = previews[item.fileName] {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .frame(width: 58, height: 38)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 2) {
                Text(item.appearance == .dark ? "Dark" : (item.appearance == .light ? "Light" : item.fileName))
                    .font(.subheadline.weight(.semibold))
                Text(item.fileName)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if CarPlayWallpaperStore.hasBackup(item.fileName) {
                Button {
                    restore(item)
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(.borderless)
                .tint(Plug.orange)
                .disabled(busy)
            }
            Button("Pick") {
                pickImage(for: item)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(busy)
        }
    }

    private func load() async {
        loading = true
        loadError = nil
        let result = await Task.detached(priority: .userInitiated) { () -> Result<([CarPlayWallpaperItem], [String: UIImage]), Error> in
            do {
                let list = try CarPlayWallpaperStore.list()
                var previews: [String: UIImage] = [:]
                for item in list {
                    if let image = CarPlayWallpaperStore.preview(of: item) { previews[item.fileName] = image }
                }
                return .success((list, previews))
            } catch { return .failure(error) }
        }.value
        loading = false
        switch result {
        case .success(let pair):
            items = pair.0
            previews = pair.1
        case .failure(let error):
            loadError = error.localizedDescription
        }
    }

    private func pickImage(for item: CarPlayWallpaperItem) {
        pickingFor = item
        _ = PlugDocumentPicker.shared.present(contentTypes: [.image, .data], allowsMultiple: false) { urls in
            guard let url = urls.first, let target = pickingFor else { return }
            busy = true
            let order = self.order
            Task {
                let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                    do {
                        let data = try Data(contentsOf: url)
                        try CarPlayWallpaperStore.apply(imageData: data, to: target, order: order) { _ in }
                        return .success(())
                    } catch { return .failure(error) }
                }.value
                await MainActor.run {
                    busy = false
                    pickingFor = nil
                    switch result {
                    case .success: message = "CarPlay wallpaper updated. Reconnect CarPlay to see it."
                    case .failure(let error): message = error.localizedDescription
                    }
                    Task { await load() }
                }
            }
        }
    }

    private func restore(_ item: CarPlayWallpaperItem) {
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try CarPlayWallpaperStore.restore(item) { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            await MainActor.run {
                busy = false
                switch result {
                case .success: message = "Restored original \(item.fileName)."
                case .failure(let error): message = error.localizedDescription
                }
                Task { await load() }
            }
        }
    }
}

// MARK: - Configuration Profiles / Restrictions

private enum ProfileTitle {
    private static let appleTokens: [(match: String, display: String)] = [
        ("iPhone", "iPhone"), ("iPadOS", "iPadOS"), ("iPad", "iPad"), ("iPod", "iPod"),
        ("iTunes", "iTunes"), ("ITunes", "iTunes"), ("iCloud", "iCloud"), ("iMessage", "iMessage"),
        ("iBeacon", "iBeacon"), ("iMac", "iMac"), ("WiFi", "Wi-Fi"),
    ]

    static func title(for key: String) -> String {
        let chars = Array(key)
        var words: [String] = []
        var current = ""
        func flush() { if !current.isEmpty { words.append(current); current = "" } }
        var i = 0
        outer: while i < chars.count {
            for token in appleTokens {
                let tc = Array(token.match)
                if i + tc.count <= chars.count, Array(chars[i ..< i + tc.count]) == tc {
                    flush(); words.append(token.display); i += tc.count; continue outer
                }
            }
            let c = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if c.isNumber {
                if let last = current.last, !last.isNumber { flush() }
                current.append(c); i += 1; continue
            }
            if c.isUppercase {
                if let last = current.last, last.isUppercase, let n = next, n.isLowercase { flush() }
                else if let last = current.last, !last.isUppercase { flush() }
            }
            current.append(c); i += 1
        }
        flush()
        let titled = words.map { word -> String in
            if word.contains("-") { return word }
            if word.count > 1, word.allSatisfy({ $0.isUppercase || $0.isNumber }) { return word }
            if word.first == "i", word.count > 1, word.dropFirst().first?.isUppercase == true { return word }
            return word.prefix(1).uppercased() + word.dropFirst()
        }
        return titled.joined(separator: " ")
    }
}

struct RestrictionsView: View {
    var body: some View {
        List {
            Section {
                ForEach(ProfileFile.allCases) { file in
                    NavigationLink {
                        ProfileOptionsEditor(file: file)
                    } label: {
                        HStack(spacing: 12) {
                            PlugIconTile(icon: file.icon, tint: Plug.orange, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(file.title).font(.subheadline.weight(.semibold))
                                Text(file.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Configuration Profiles")
            } footer: {
                Text("Edit restriction and supervision switches stored in UserSettings.plist and CloudConfigurationDetails.plist. Originals are backed up before the first change. Restrictions need a reboot to apply.")
            }

            Section {
                NavigationLink {
                    LockScreenFootnoteEditor()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lock Screen Footnote").font(.subheadline.weight(.semibold))
                            Text("Text shown at the bottom of the Lock Screen").font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        PlugIconTile(icon: "lock.rectangle", tint: Plug.purple, size: 30)
                    }
                }
            } footer: {
                Text("Writes including the LockScreenFootnote shared configuration. Reboot to apply.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Restrictions")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProfileOptionsEditor: View {
    let file: ProfileFile
    @State private var options: [ProfileOption] = []
    @State private var working: [String: Bool] = [:]
    @State private var original: [String: Bool] = [:]
    @State private var query = ""
    @State private var loading = true
    @State private var busy = false
    @State private var hasBackup = false
    @State private var message: String?
    @State private var confirmRestore = false

    private var changes: [String: Bool] {
        working.filter { key, value in original[key] != value }
    }

    private var filtered: [ProfileOption] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return options }
        return options.filter {
            $0.key.localizedCaseInsensitiveContains(q) || ProfileTitle.title(for: $0.key).localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            if file.needsReboot {
                Section {
                    Label("Changes here take effect after you reboot the device.", systemImage: "arrow.clockwise.circle")
                        .font(.footnote)
                        .foregroundStyle(Plug.orange)
                }
            }
            if loading {
                Section {
                    HStack(spacing: 10) { ProgressView(); Text("Loading…").foregroundStyle(.secondary) }
                }
            } else if options.isEmpty {
                Section {
                    Text("No editable switches were found.").font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(filtered) { option in
                        Toggle(isOn: Binding(
                            get: { working[option.key] ?? option.value },
                            set: { working[option.key] = $0 }
                        )) {
                            Text(ProfileTitle.title(for: option.key))
                                .font(.subheadline)
                        }
                        .tint(Plug.accent)
                    }
                } header: {
                    Text("\(options.count) Switches")
                }
            }
            if hasBackup {
                Section {
                    Button(role: .destructive) {
                        confirmRestore = true
                    } label: {
                        Label("Restore Original", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(busy)
                }
            }
            if let message {
                Section {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .searchable(text: $query, prompt: "Search switches")
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle(file.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") { apply() }
                    .disabled(busy || changes.isEmpty)
            }
        }
        .overlay {
            if busy { ProgressView().padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12)) }
        }
        .task { await load() }
        .confirmationDialog("Restore original profile?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Writes the backed-up copy from before your first edit." + (file.needsReboot ? " Reboot to apply." : ""))
        }
    }

    private func load() async {
        loading = true
        let target = file
        let result = await Task.detached(priority: .userInitiated) { () -> Result<[ProfileOption], Error> in
            do { return .success(try ProfileStore.options(target)) }
            catch { return .failure(error) }
        }.value
        hasBackup = ProfileStore.hasBackup(file)
        loading = false
        switch result {
        case .success(let opts):
            options = opts
            let map = Dictionary(uniqueKeysWithValues: opts.map { ($0.key, $0.value) })
            original = map
            working = map
        case .failure(let error):
            message = error.localizedDescription
        }
    }

    private func apply() {
        guard !busy else { return }
        let target = file
        let delta = changes
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ProfileStore.apply(target, changes: delta) { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success:
                original = working
                hasBackup = ProfileStore.hasBackup(file)
                message = file.needsReboot ? "Saved. Reboot your device to apply the changes." : "Saved."
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private func restore() {
        guard !busy else { return }
        let target = file
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ProfileStore.restore(target) { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            if case .failure(let error) = result { message = error.localizedDescription; return }
            await load()
            message = "Restored original profile."
        }
    }
}

struct LockScreenFootnoteEditor: View {
    @State private var text = ""
    @State private var original = ""
    @State private var loading = true
    @State private var busy = false
    @State private var hasBackup = false
    @State private var message: String?
    @State private var confirmRestore = false

    var body: some View {
        List {
            Section {
                TextField("Footnote text", text: $text)
                    .textInputAutocapitalization(.sentences)
            } header: {
                Text("Lock Screen Footnote")
            } footer: {
                Text("Leave empty to remove the footnote. Changes take effect after reboot.")
            }
            if hasBackup {
                Section {
                    Button(role: .destructive) {
                        confirmRestore = true
                    } label: {
                        Label("Restore Original", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(busy)
                }
            }
            if let message {
                Section { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Lock Screen Footnote")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") { apply() }
                    .disabled(busy || loading || text == original)
            }
        }
        .overlay { if busy || loading { ProgressView() } }
        .task { await load() }
        .confirmationDialog("Restore original profile?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Writes the backed-up copy from before your first edit. Reboot to apply.")
        }
    }

    private func load() async {
        loading = true
        let current = await Task.detached(priority: .userInitiated) { ProfileStore.lockScreenFootnote() }.value
        hasBackup = ProfileStore.hasFootnoteBackup
        text = current
        original = current
        loading = false
    }

    private func apply() {
        guard !busy else { return }
        let value = text
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ProfileStore.setLockScreenFootnote(value) { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success:
                original = value
                hasBackup = ProfileStore.hasFootnoteBackup
                message = "Saved. Reboot your device to apply the changes."
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private func restore() {
        guard !busy else { return }
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ProfileStore.restoreFootnote { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            if case .failure(let error) = result { message = error.localizedDescription; return }
            await load()
            message = "Restored original footnote."
        }
    }
}

// MARK: - Cleaner

@MainActor
final class PlugCleanerModel: ObservableObject {
    @Published var caches: [AppCacheItem] = []
    @Published var logsSize: Int64 = -1
    @Published var busy = false
    @Published var busyText = ""
    @Published var progress: Double = 0
    @Published var hasProgress = false
    @Published var message: String?

    var totalCacheBytes: Int64 { caches.reduce(0) { $0 + $1.bytes } }
    var logsSizeText: String {
        logsSize < 0 ? "—" : ByteCountFormatter.string(fromByteCount: logsSize, countStyle: .file)
    }

    func scanCaches() {
        guard !busy else { return }
        busy = true; busyText = "Scanning app caches…"; progress = 0; hasProgress = true
        Task {
            let items = await Task.detached(priority: .userInitiated) { [weak self] in
                CleanerStore.scanAppCaches(progress: { done, total in
                    guard total > 0 else { return }
                    let step = max(1, total / 100)
                    guard done == total || done % step == 0 else { return }
                    let frac = Double(done) / Double(total)
                    Task { @MainActor in
                        self?.progress = frac
                        self?.busyText = "Scanning… \(done) of \(total)"
                    }
                })
            }.value
            caches = items; busy = false; hasProgress = false
        }
    }

    func cleanCache(_ item: AppCacheItem) {
        guard !busy else { return }
        busy = true; busyText = "Cleaning cache…"
        Task {
            let freed = await Task.detached(priority: .userInitiated) { CleanerStore.cleanAppCache(item) }.value
            caches.removeAll { $0.id == item.id }
            busy = false
            message = "Freed " + ByteCountFormatter.string(fromByteCount: freed, countStyle: .file) + "."
        }
    }

    func cleanAllCaches() {
        guard !busy else { return }
        let items = caches
        busy = true; busyText = "Cleaning all caches…"
        Task {
            let freed = await Task.detached(priority: .userInitiated) {
                items.reduce(Int64(0)) { $0 + CleanerStore.cleanAppCache($1) }
            }.value
            caches = []; busy = false
            message = "Freed " + ByteCountFormatter.string(fromByteCount: freed, countStyle: .file) + "."
        }
    }

    func scanLogs() {
        guard !busy else { return }
        busy = true; busyText = "Scanning logs…"
        Task {
            let size = await Task.detached(priority: .userInitiated) { CleanerStore.logsSize() }.value
            logsSize = size; busy = false
        }
    }

    func cleanLogs() {
        guard !busy else { return }
        busy = true; busyText = "Cleaning logs…"
        Task {
            let freed = await Task.detached(priority: .userInitiated) { CleanerStore.cleanLogs() }.value
            logsSize = 0; busy = false
            message = "Freed " + ByteCountFormatter.string(fromByteCount: freed, countStyle: .file) + "."
        }
    }
}

struct CleanerView: View {
    @StateObject private var model = PlugCleanerModel()
    @State private var confirmCleanLogs = false
    @State private var confirmCleanAll = false

    var body: some View {
        List {
            Section {
                NavigationLink {
                    AppCachesView(model: model)
                } label: {
                    HStack(spacing: 12) {
                        PlugIconTile(icon: "app.badge", tint: Plug.cyan, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("App Caches").font(.subheadline.weight(.semibold))
                            Text("Free cached data per app and app group").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Cleaner")
            }

            Section {
                HStack {
                    Label("System Logs", systemImage: "doc.text.magnifyingglass")
                    Spacer()
                    Text(model.logsSizeText).foregroundStyle(.secondary).monospacedDigit()
                }
                Button {
                    model.scanLogs()
                } label: {
                    Label("Scan Logs", systemImage: "arrow.clockwise")
                }
                .disabled(model.busy)
                Button(role: .destructive) {
                    confirmCleanLogs = true
                } label: {
                    Label("Clean Logs", systemImage: "trash")
                }
                .disabled(model.busy)
            } header: {
                Text("Logs")
            } footer: {
                Text("Clears /var/mobile/Library/Logs (crash, diagnostic and system logs). Safe to remove.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Cleaner")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if model.busy {
                Group {
                    if model.hasProgress {
                        VStack(spacing: 10) {
                            ProgressView(value: model.progress).frame(width: 200)
                            Text(model.busyText).font(.footnote).monospacedDigit()
                        }
                    } else {
                        ProgressView(model.busyText).font(.footnote)
                    }
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task { if model.logsSize < 0 { model.scanLogs() } }
        .alert("Plug", isPresented: Binding(
            get: { model.message != nil },
            set: { if !$0 { model.message = nil } }
        )) {
            Button("OK") { model.message = nil }
        } message: {
            Text(model.message ?? "")
        }
        .confirmationDialog("Clean system logs?", isPresented: $confirmCleanLogs, titleVisibility: .visible) {
            Button("Clean Logs", role: .destructive) { model.cleanLogs() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct AppCachesView: View {
    @ObservedObject var model: PlugCleanerModel
    @State private var confirmCleanAll = false

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var body: some View {
        List {
            if model.caches.isEmpty && !model.busy {
                Section {
                    Text("No large app caches found. Tap Scan.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !model.caches.isEmpty {
                Section {
                    Button(role: .destructive) {
                        confirmCleanAll = true
                    } label: {
                        Label("Clean All (\(formatBytes(model.totalCacheBytes)))", systemImage: "trash")
                    }
                    .disabled(model.busy)
                }
                ForEach(CacheKind.allCases, id: \.self) { kind in
                    let kindItems = model.caches.filter { $0.kind == kind }
                    if !kindItems.isEmpty {
                        Section {
                            ForEach(kindItems) { item in
                                HStack(spacing: 10) {
                                    PlugIconTile(icon: "app.fill", tint: Plug.accent, size: 30)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.displayName).font(.subheadline)
                                        Text(item.bundleID).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    Text(formatBytes(item.bytes)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    Button {
                                        model.cleanCache(item)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                    .tint(Plug.red)
                                    .disabled(model.busy)
                                }
                            }
                        } header: {
                            Text("\(kind.title) · \(kindItems.count)")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("App Caches")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Scan") { model.scanCaches() }.disabled(model.busy)
            }
        }
        .overlay {
            if model.busy {
                Group {
                    if model.hasProgress {
                        VStack(spacing: 10) {
                            ProgressView(value: model.progress).frame(width: 200)
                            Text(model.busyText).font(.footnote).monospacedDigit()
                        }
                    } else {
                        ProgressView(model.busyText).font(.footnote)
                    }
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task { if model.caches.isEmpty { model.scanCaches() } }
        .confirmationDialog("Clean all app caches?", isPresented: $confirmCleanAll, titleVisibility: .visible) {
            Button("Clean All", role: .destructive) { model.cleanAllCaches() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Empties Library/Caches and tmp inside each listed app container. Apps may rebuild caches on next launch.")
        }
    }
}

// MARK: - Resolution

struct ResolutionView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var width = ""
    @State private var height = ""
    @State private var currentOverride: (width: Int, height: Int)?
    @State private var hasBackup = false
    @State private var busy = false
    @State private var nativeWidth = 0
    @State private var nativeHeight = 0
    @State private var message: String?
    @State private var confirmApply = false
    @State private var confirmRestore = false
    @State private var confirmReset = false

    private var canApply: Bool {
        guard let w = Int(width), let h = Int(height) else { return false }
        return w >= 320 && h >= 480 && w <= 4096 && h <= 4096
    }

    var body: some View {
        List {
            Section {
                Label("Changing the resolution can make the UI blurry or unusable. Respring or reboot to apply, and use Restore if anything looks wrong.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Plug.orange)
                Label("Before applying, connect your device to a Mac and tap Trust. If the screen ever goes black, use QuickTime Player (File ▸ New Movie Recording) to see the screen and recover.", systemImage: "desktopcomputer")
                    .font(.footnote)
                    .foregroundStyle(Plug.orange)
            }

            Section {
                LabeledContent("This device", value: "\(nativeWidth) × \(nativeHeight)")
                LabeledContent("Current override", value: currentOverride.map { "\($0.width) × \($0.height)" } ?? "None")
            } header: {
                Text("Resolution")
            }

            Section {
                Picker("Preset", selection: Binding(
                    get: { currentOverride.map { "\($0.width)x\($0.height)" } ?? "" },
                    set: { newValue in
                        let parts = newValue.split(separator: "x")
                        if parts.count == 2 { width = String(parts[0]); height = String(parts[1]) }
                    }
                )) {
                    Text("Custom").tag("")
                    ForEach(DisplayPreset.catalog) { preset in
                        Text("\(preset.width) × \(preset.height) — \(preset.names.isEmpty ? preset.id : preset.names)")
                            .tag("\(preset.width)x\(preset.height)")
                    }
                }
                HStack {
                    TextField("Width", text: $width).keyboardType(.numberPad)
                    Text("×").foregroundStyle(.secondary)
                    TextField("Height", text: $height).keyboardType(.numberPad)
                }
                .monospacedDigit()
            } header: {
                Text("New Resolution")
            } footer: {
                Text("Width 320–4096, height 480–4096. Portrait pixel values.")
            }

            Section {
                Button {
                    confirmApply = true
                } label: {
                    Label("Apply Resolution", systemImage: "wand.and.stars")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || !canApply)
            }

            if hasBackup || currentOverride != nil {
                Section {
                    Button(role: .destructive) {
                        confirmRestore = true
                    } label: {
                        Label("Restore Original Resolution", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(busy)
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmReset = true
                } label: {
                    Label("Reset Resolution", systemImage: "trash")
                }
                .disabled(busy)
            } footer: {
                Text("Reset deletes the resolution plist so iOS falls back to native resolution.")
            }

            if let message {
                Section {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Change Resolution")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if busy { ProgressView().padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12)) }
        }
        .task { await refresh() }
        .confirmationDialog("Apply this resolution?", isPresented: $confirmApply, titleVisibility: .visible) {
            Button("Apply") { apply() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The original plist is backed up first. Respring or reboot to see the change.")
        }
        .confirmationDialog("Reset resolution?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes the resolution plist entirely and clears its backup. Respring or reboot to apply.")
        }
        .confirmationDialog("Restore original resolution?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Writes back the original plist (or removes it if it did not exist). Respring or reboot to apply.")
        }
    }

    private func refresh() async {
        let native = await MainActor.run { ResolutionStore.nativePreset }
        nativeWidth = native.width
        nativeHeight = native.height
        let result = await Task.detached(priority: .userInitiated) {
            (ResolutionStore.currentOverride(), ResolutionStore.hasBackup)
        }.value
        currentOverride = result.0
        hasBackup = result.1
        if width.isEmpty, let current = result.0 {
            width = String(current.width)
            height = String(current.height)
        } else if width.isEmpty {
            width = String(native.width)
            height = String(native.height)
        }
    }

    private func apply() {
        guard let w = Int(width), let h = Int(height), !busy else { return }
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ResolutionStore.setResolution(width: w, height: h) { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success:
                message = "Resolution set to \(w) × \(h). Respring or reboot to apply."
                await refresh()
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private func restore() {
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ResolutionStore.restore { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success:
                message = "Original resolution restored. Respring or reboot to apply."
                await refresh()
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private func reset() {
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do { try ResolutionStore.resetResolution { _ in }; return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success:
                message = "Resolution plist deleted. Respring or reboot to apply."
                await refresh()
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }
}

// MARK: - Video Wallpaper

struct VideoWallpaperView: View {
    @State private var selectedURL: URL?
    @State private var autoReverses = false
    @State private var busy = false
    @State private var message: String?
    @State private var log: [String] = []
    @State private var installedCount = 0

    var body: some View {
        List {
            Section {
                Button {
                    pickVideo()
                } label: {
                    HStack(spacing: 10) {
                        Label("Choose Video", systemImage: "film")
                        Spacer()
                        Text(selectedURL?.lastPathComponent ?? "None")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Toggle("Loop back and forth", isOn: $autoReverses)
                Button {
                    importVideo()
                } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView() }
                        Label(busy ? "Creating Live Wallpaper…" : "Create & Install Live Wallpaper", systemImage: "sparkles.rectangle.stack.fill")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || selectedURL == nil)
            } header: {
                Text("Video → Live Wallpaper")
            } footer: {
                Text("Pick a short video (up to 12 seconds). Plug extracts frames into Core Animation's video wallpaper format and installs it into PosterBoard's Collections provider. Set it from Wallpaper settings after installing. Manage installed wallpapers in Live Wallpapers.")
            }

            Section {
                LabeledContent("Installed custom wallpapers", value: "\(installedCount)")
                NavigationLink {
                    LiveWallpaperView()
                } label: {
                    Label("Open Live Wallpapers", systemImage: "photo.on.rectangle.angled")
                }
            } header: {
                Text("PosterBoard")
            }

            if !log.isEmpty {
                Section {
                    ForEach(Array(log.enumerated().reversed()), id: \.offset) { item in
                        Text(item.element)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Log")
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Video Wallpaper")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { installedCount = PosterStore.installedWallpapers().count }
        .alert("Plug", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private func pickVideo() {
        let types: [UTType] = [.movie, .video, .data]
        _ = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: false) { urls in
            if let first = urls.first { selectedURL = first }
        }
    }

    private func importVideo() {
        guard let url = selectedURL, !busy else { return }
        busy = true
        message = nil
        log = []
        let reverses = autoReverses
        let label = url.deletingPathExtension().lastPathComponent
        Task {
            let collector = LineCollector(tag: "video")
            let result = await Task.detached(priority: .userInitiated) { () -> Result<String, Error> in
                do {
                    let id = try await VideoWallpaperStore.importVideo(from: url, autoReverses: reverses, label: label) { collector.add($0) }
                    return .success(id)
                } catch { return .failure(error) }
            }.value
            await MainActor.run {
                busy = false
                log = collector.snapshot
                switch result {
                case .success:
                    installedCount = PosterStore.installedWallpapers().count
                    message = "Video wallpaper installed. Open Wallpaper settings to choose it."
                case .failure(let error):
                    message = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - System Actions

struct SystemActionsView: View {
    @State private var busy = false
    @State private var message: String?
    @State private var screenTimeBackup = SystemActionsStore.hasAnyScreenTimeBackup()
    @State private var watchBackup = SystemActionsStore.hasBackup("com.apple.NanoRegistry.plist")
    @State private var otaBlocked = UserDefaults.standard.bool(forKey: "plug.ota.blocked")

    var body: some View {
        List {
            Section {
                Button {
                    run("Screen Time Agent neutralized.") {
                        try SystemActionsStore.neutralizeScreenTime()
                    } after: { screenTimeBackup = true }
                } label: {
                    Label("Neutralize Screen Time Agent", systemImage: "hourglass.badge.xmark")
                }
                if screenTimeBackup {
                    Button(role: .destructive) {
                        run("Screen Time Agent restored.") {
                            try SystemActionsStore.restoreScreenTime()
                        } after: { screenTimeBackup = false }
                    } label: {
                        Label("Restore Screen Time Agent", systemImage: "arrow.uturn.backward")
                    }
                }
            } header: {
                Text("Screen Time")
            } footer: {
                Text("Moves ScreenTimeAgent.plist aside to .bak so Screen Time cannot load. A full power-off restart is required. Restore puts the original file back.")
            }

            Section {
                Button {
                    run("watchOS compatibility keys written.") {
                        try SystemActionsStore.enableWatchCompatibility()
                    } after: { watchBackup = true }
                } label: {
                    Label("Enable watchOS Compatibility", systemImage: "applewatch")
                }
                if watchBackup {
                    Button(role: .destructive) {
                        run("NanoRegistry restored.") {
                            try SystemActionsStore.restoreWatchCompatibility()
                        } after: { watchBackup = false }
                    } label: {
                        Label("Restore NanoRegistry", systemImage: "arrow.uturn.backward")
                    }
                }
            } header: {
                Text("Watch Pairing Compatibility")
            } footer: {
                Text("Writes the NanoRegistry pairing keys into com.apple.NanoRegistry.plist, creating the file if needed. Reboot is required.")
            }

            Section {
                Button {
                    run("OTA updates blocked.") {
                        let result = setOTABlocked(true)
                        if !result.isEmpty { throw AppleIDError.message(result) }
                    } after: {
                        otaBlocked = true
                        UserDefaults.standard.set(true, forKey: "plug.ota.blocked")
                    }
                } label: {
                    Label("Block OTA Software Updates", systemImage: "arrow.down.circle.dotted")
                }
                if otaBlocked {
                    Button {
                        run("OTA updates unblocked.") {
                            let result = setOTABlocked(false)
                            if !result.isEmpty { throw AppleIDError.message(result) }
                        } after: {
                            otaBlocked = false
                            UserDefaults.standard.set(false, forKey: "plug.ota.blocked")
                        }
                    } label: {
                        Label("Unblock OTA Software Updates", systemImage: "arrow.clockwise.circle")
                    }
                }
            } header: {
                Text("Software Updates")
            } footer: {
                Text("Writes SUQueryCustomerBuilds = false to com.apple.softwareupdateservicesd and com.apple.MobileSoftwareUpdate via Plug's escape lease, and restores/removes it when unblocked.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("System Actions")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .overlay { if busy { ProgressView() } }
        .alert("Plug", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private func run(_ success: String, _ work: @escaping () throws -> Void, after: @escaping () -> Void) {
        busy = true
        Task.detached(priority: .userInitiated) {
            let result: String
            do { try work(); result = success }
            catch { result = error.localizedDescription }
            await MainActor.run {
                busy = false
                message = result
                after()
            }
        }
    }

    private func setOTABlocked(_ blocked: Bool) -> String {
        if !mdc_status().active { _ = mdc_open(.auto) }
        let empty = Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict/>\n</plist>\n".utf8)
        var failures: [String] = []
        for domain in ["com.apple.softwareupdateservicesd", "com.apple.MobileSoftwareUpdate"] {
            let path = "/private/var/mobile/Library/Preferences/\(domain).plist"
            if mdc_read_file(path) == nil {
                _ = mdc_write_file(path, empty, false)
            }
            let value: Any? = blocked ? NSNumber(value: false) : nil
            if !mdc_set_plist_key(path, "SUQueryCustomerBuilds", value, true) {
                failures.append("\(domain): \(mdc_last_error())")
            }
        }
        return failures.joined(separator: "; ")
    }
}
