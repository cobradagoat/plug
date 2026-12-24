import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

struct WelcomeWidgetConfig: Codable {
    var names: [String] = []
    var showWelcome: Bool = true
    var style: String = "glass"
    var scale: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0
}

enum WelcomeWidgetStore {
    static let appGroup = "group.com.c0br4.plug"
    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func profiles() -> [WelcomeProfile] {
        guard let data = defaults?.data(forKey: "welcomeWidgetProfiles"),
              let list = try? JSONDecoder().decode([WelcomeProfile].self, from: data) else { return [] }
        return list
    }

    static func load() -> WelcomeWidgetConfig {
        let list = profiles()
        if let active = defaults?.string(forKey: "welcomeWidgetActiveProfile"),
           let p = list.first(where: { $0.id == active }) ?? list.first {
            return WelcomeWidgetConfig(names: p.names, showWelcome: p.showWelcome, style: p.style,
                                       scale: max(1, p.scale), offsetX: p.offsetX, offsetY: p.offsetY)
        }
        let d = defaults
        let raw = d?.string(forKey: "welcomeWidgetNames") ?? d?.string(forKey: "welcomeWidgetName") ?? ""
        let names = raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return WelcomeWidgetConfig(
            names: names,
            showWelcome: d?.object(forKey: "welcomeWidgetShowWelcome") as? Bool ?? true,
            style: d?.string(forKey: "welcomeWidgetStyle") ?? "glass",
            scale: max(1, d?.double(forKey: "welcomeWidgetScale") ?? 1),
            offsetX: d?.double(forKey: "welcomeWidgetOffsetX") ?? 0,
            offsetY: d?.double(forKey: "welcomeWidgetOffsetY") ?? 0
        )
    }

    static func save(_ config: WelcomeWidgetConfig) {
        guard let d = defaults else { return }
        let names = config.names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let cleanNames = names.isEmpty ? ["Friend"] : names
        var list = profiles()
        let active = d.string(forKey: "welcomeWidgetActiveProfile")
        if let idx = list.firstIndex(where: { $0.id == active }) {
            list[idx].names = cleanNames
            list[idx].showWelcome = config.showWelcome
            list[idx].style = config.style
            list[idx].scale = config.scale
            list[idx].offsetX = config.offsetX
            list[idx].offsetY = config.offsetY
        } else {
            let id = UUID().uuidString
            list.append(WelcomeProfile(id: id, name: "Imported", names: cleanNames,
                                       showWelcome: config.showWelcome, style: config.style,
                                       scale: config.scale, offsetX: config.offsetX, offsetY: config.offsetY,
                                       imageFile: "\(id).jpg"))
            d.set(id, forKey: "welcomeWidgetActiveProfile")
        }
        if let data = try? JSONEncoder().encode(list) {
            d.set(data, forKey: "welcomeWidgetProfiles")
        }
        d.set(cleanNames.first ?? "Friend", forKey: "welcomeWidgetName")
        d.set(cleanNames.joined(separator: "\n"), forKey: "welcomeWidgetNames")
        d.set(config.showWelcome, forKey: "welcomeWidgetShowWelcome")
        d.set(config.style, forKey: "welcomeWidgetStyle")
        d.set(max(1, config.scale), forKey: "welcomeWidgetScale")
        d.set(config.offsetX, forKey: "welcomeWidgetOffsetX")
        d.set(config.offsetY, forKey: "welcomeWidgetOffsetY")
        d.synchronize()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct ThemePackMeta: Codable {
    var format: String = "plugtheme"
    var name: String
    var author: String
    var createdAt: String
    var ios: String
    var welcome: WelcomeWidgetConfig?
    var hasIcons: Bool
    var hasPasscode: Bool
    var wallpaperFiles: [String]
}

// MARK: - Builder

struct ThemePackView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var name = "My Theme Pack"
    @State private var author = ""
    @State private var includeIcons = true
    @State private var includePasscode = true
    @State private var includeWelcome = true
    @State private var includeWallpapers = true
    @State private var message = ""
    @State private var working = false
    @State private var packURL = ""
    @State private var communityPacks: [CommunityPackItem] = []
    @State private var loadingPacks = false
    @State private var packsError: String?
    @State private var showQR = false
    @State private var qrPack: CommunityPackItem?

    private var iconCount: Int { (try? IconThemeStore.shared.readRecords().count) ?? 0 }
    private var passcodeAvailable: Bool { KeypadThemeStore.shared.hasBackup }
    private var wallpaperCount: Int { TendiesStaging.shared.files().count }

    var body: some View {
        List {
            Section {
                TextField("Pack name", text: $name)
                TextField("Author", text: $author)
            } header: {
                Text("Theme Pack")
            } footer: {
                Text("A .plugtheme file bundles your current icons, keypad theme, Welcome widget configuration and staged .tendies wallpapers into one shareable file.")
            }

            Section {
                Toggle(isOn: $includeIcons) {
                    LabeledContent("Icon theme", value: "\(iconCount) custom icon(s)")
                }
                .disabled(iconCount == 0)
                Toggle(isOn: $includePasscode) {
                    LabeledContent("Passcode theme", value: passcodeAvailable ? "current keypad set" : "not installed")
                }
                .disabled(!passcodeAvailable)
                Toggle(isOn: $includeWelcome) {
                    LabeledContent("Welcome widget", value: "names, style, crop")
                }
                Toggle(isOn: $includeWallpapers) {
                    LabeledContent("Live wallpapers", value: "\(wallpaperCount) staged file(s)")
                }
                .disabled(wallpaperCount == 0)
            } header: {
                Text("Include")
            } footer: {
                Text("Wallpapers are taken from the files currently staged on the Live Wallpapers screen. Icon themes come from your installed WebClip icons; passcode themes from the installed keypad artwork.")
            }

            Section {
                TextField("Paste .plugtheme URL", text: $packURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button {
                    downloadPackFromURL()
                } label: {
                    Label("Download & Import from URL", systemImage: "link")
                }
                .disabled(working || packURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button {
                    showQR = true
                } label: {
                    Label("Show QR Code", systemImage: "qrcode")
                }
                Link(destination: URL(string: "https://github.com/jaycetheog081-ux/iconlibrary/upload/main/packs")!) {
                    Label("Upload Helper · Open GitHub Upload", systemImage: "arrow.up.doc")
                }
            } header: {
                Text("From URL & Upload")
            }

            Section {
                if loadingPacks && communityPacks.isEmpty {
                    HStack(spacing: 10) { ProgressView(); Text("Loading community packs…").foregroundStyle(.secondary) }
                } else if let packsError, communityPacks.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(packsError).font(.caption).foregroundStyle(Plug.red)
                        Button("Retry") { Task { await loadCommunityPacks() } }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                } else if communityPacks.isEmpty {
                    Text("No community theme packs yet.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(communityPacks) { pack in
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10).fill(Color(uiColor: .secondarySystemFill))
                                if let url = URL(string: pack.previewURLString) {
                                    AsyncImage(url: url) { phase in
                                        switch phase {
                                        case .success(let image): image.resizable().scaledToFill()
                                        default: Image(systemName: "shippingbox.fill").foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pack.name).font(.subheadline.weight(.semibold))
                                Text("by \(pack.author)").font(.caption).foregroundStyle(.secondary)
                                if let d = pack.description, !d.isEmpty {
                                    Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                                }
                            }
                            Spacer(minLength: 0)
                            VStack(spacing: 8) {
                                Button("Get") { downloadCommunityPack(pack) }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(working)
                                Button {
                                    qrPack = pack
                                } label: {
                                    Image(systemName: "qrcode")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Community Theme Packs")
                    Spacer()
                    Button { Task { await loadCommunityPacks() } } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless)
                        .disabled(loadingPacks)
                }
            } footer: {
                Text("Live from jaycetheog081-ux.github.io/iconlibrary/packs.json.")
            }

            Section {
                Button {
                    buildAndShare()
                } label: {
                    Label("Export Theme Pack (.plugtheme)", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(working || name.trimmingCharacters(in: .whitespaces).isEmpty)

                Button {
                    importPicker()
                } label: {
                    Label("Import Theme Pack", systemImage: "square.and.arrow.down")
                }
                .disabled(working)

                if working {
                    HStack { ProgressView(); Text("Building pack…").foregroundStyle(.secondary) }
                }
                if !message.isEmpty {
                    Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Share & Import")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Theme Packs")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if author.isEmpty { author = "Plug user" }
            if communityPacks.isEmpty { Task { await loadCommunityPacks() } }
        }
        .sheet(isPresented: $showQR) {
            NavigationStack {
                QRCodeView(text: "plug://theme/community", title: "Theme Packs QR")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showQR = false } } }
            }
        }
        .sheet(item: $qrPack) { pack in
            NavigationStack {
                QRCodeView(text: "plug://install?url=\(pack.resolvedFile)", title: "\(pack.name) QR")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { qrPack = nil } } }
            }
        }
    }

    private func buildAndShare() {
        guard !working else { return }
        working = true
        message = ""
        let packName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let packAuthor = author.trimmingCharacters(in: .whitespacesAndNewlines)
        let wantIcons = includeIcons && iconCount > 0
        let wantPasscode = includePasscode && passcodeAvailable
        let wantWelcome = includeWelcome
        let wantWallpapers = includeWallpapers
        Task.detached(priority: .userInitiated) {
            var files: [String: Data] = [:]
            var hasIcons = false
            var hasPasscode = false
            var wallpaperNames: [String] = []
            var lines: [String] = []
            if wantIcons {
                do {
                    let url = try IconThemeStore.shared.exportAICON()
                    files["icons.aicon"] = try Data(contentsOf: url)
                    hasIcons = true
                    lines.append("icons: bundled")
                } catch {
                    lines.append("icons: skipped (\(error.localizedDescription))")
                }
            }
            if wantPasscode {
                do {
                    let digits = try KeypadThemeStore.shared.exportDigits()
                    var dict: [String: Data] = [:]
                    for (idx, data) in digits.enumerated() { dict["\(idx).png"] = data }
                    var err: NSString?
                    if let zip = plug_zip_store(dict, &err) {
                        files["passcode.passthm"] = zip
                        hasPasscode = true
                        lines.append("passcode: bundled")
                    } else {
                        lines.append("passcode: skipped")
                    }
                } catch {
                    lines.append("passcode: skipped (\(error.localizedDescription))")
                }
            }
            if wantWallpapers {
                for url in TendiesStaging.shared.files().prefix(5) {
                    if let data = try? Data(contentsOf: url) {
                        let fname = url.lastPathComponent
                        files["wallpapers/\(fname)"] = data
                        wallpaperNames.append(fname)
                    }
                }
                lines.append("wallpapers: \(wallpaperNames.count)")
            }
            let meta = ThemePackMeta(
                name: packName,
                author: packAuthor.isEmpty ? "Plug user" : packAuthor,
                createdAt: ISO8601DateFormatter().string(from: Date()),
                ios: IOSRuntime.version.displayVersionWithBuild,
                welcome: wantWelcome ? WelcomeWidgetStore.load() : nil,
                hasIcons: hasIcons,
                hasPasscode: hasPasscode,
                wallpaperFiles: wallpaperNames
            )
            if let metaData = try? JSONEncoder().encode(meta) {
                files["theme.json"] = metaData
            }
            var err: NSString?
            guard let zip = plug_zip_store(files, &err) else {
                await MainActor.run {
                    working = false
                    message = "Could not build theme pack: \((err as String?) ?? "unknown error")"
                }
                return
            }
            let safe = packName.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe.isEmpty ? "Plug-Theme" : safe).plugtheme")
            do {
                try zip.write(to: url, options: .atomic)
                await MainActor.run {
                    working = false
                    if PlugSharePresenter.shared.present(fileURL: url) {
                        message = "Theme pack ready to share. " + lines.joined(separator: " · ")
                    } else {
                        message = "Could not open the share sheet."
                    }
                }
            } catch {
                await MainActor.run {
                    working = false
                    message = "Could not write theme pack: \(error.localizedDescription)"
                }
            }
        }
    }

    private func loadCommunityPacks() async {
        guard !loadingPacks else { return }
        loadingPacks = true
        packsError = nil
        do {
            guard let url = URL(string: "https://jaycetheog081-ux.github.io/iconlibrary/packs.json") else { throw URLError(.badURL) }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
            let base = "https://jaycetheog081-ux.github.io/iconlibrary/"
            let items = try JSONDecoder().decode([CommunityPackItem].self, from: data)
            communityPacks = items.map { var c = $0; c.base = base; return c }
        } catch {
            packsError = "Could not load community packs: \(error.localizedDescription)"
        }
        loadingPacks = false
    }

    private func downloadCommunityPack(_ pack: CommunityPackItem) {
        guard !working, let url = URL(string: pack.resolvedFile) else { return }
        working = true
        message = ""
        Task {
            do {
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
                request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
                let name = (pack.file as NSString).lastPathComponent
                let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name.isEmpty ? "pack.plugtheme" : name)
                try data.write(to: dest, options: .atomic)
                await MainActor.run {
                    working = false
                    model.handleOpenURL(dest)
                }
            } catch {
                await MainActor.run {
                    working = false
                    message = "Download failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func downloadPackFromURL() {
        let text = packURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text) else { message = "Enter a valid URL."; return }
        working = true
        message = ""
        Task {
            do {
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
                request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
                var name = url.lastPathComponent
                if !name.lowercased().hasSuffix(".plugtheme") { name = "Downloaded.plugtheme" }
                let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                try data.write(to: dest, options: .atomic)
                await MainActor.run {
                    working = false
                    model.handleOpenURL(dest)
                }
            } catch {
                await MainActor.run {
                    working = false
                    message = "Download failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func importPicker() {
        var types: [UTType] = []
        if let t = UTType(filenameExtension: "plugtheme") { types.append(t) }
        types.append(.data)
        let ok = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: false) { urls in
            guard let url = urls.first else { return }
            DispatchQueue.main.async { model.handleOpenURL(url) }
        }
        if !ok { message = "Could not open the file picker." }
    }
}

// MARK: - Import

struct ThemePackImportView: View {
    let url: URL
    @EnvironmentObject private var model: PlugModel
    @EnvironmentObject private var iconModel: IconThemeModel
    @Environment(\.dismiss) private var dismiss

    @State private var meta: ThemePackMeta?
    @State private var extracted: [String: URL] = [:]
    @State private var errorText: String?
    @State private var status = ""
    @State private var didExtract = false

    var body: some View {
        NavigationStack {
            List {
                if let errorText {
                    Section {
                        Text(errorText).font(.footnote).foregroundStyle(Plug.red)
                    }
                }
                if let meta {
                    Section {
                        LabeledContent("Name", value: meta.name)
                        LabeledContent("Author", value: meta.author)
                        LabeledContent("Created", value: meta.createdAt)
                        LabeledContent("iOS", value: meta.ios)
                    } header: {
                        Text("Theme Pack")
                    }

                    if meta.hasIcons, let iconURL = extracted["icons.aicon"] {
                        Section {
                            NavigationLink {
                                IconBatchView(initialURL: iconURL)
                                    .environmentObject(iconModel)
                            } label: {
                                LabeledIcon(icon: "app.badge.fill", title: "Review & Apply Icon Theme", tint: Plug.accent)
                            }
                        } header: {
                            Text("Icons")
                        }
                    }

                    if meta.hasPasscode, let passURL = extracted["passcode.passthm"] {
                        Section {
                            NavigationLink {
                                PasscodeThemeView(initialURL: passURL)
                                    .environmentObject(model)
                            } label: {
                                LabeledIcon(icon: "lock.rotation", title: "Review & Apply Passcode Theme", tint: Plug.purple)
                            }
                        } header: {
                            Text("Passcode")
                        }
                    }

                    if let welcome = meta.welcome {
                        Section {
                            Button {
                                WelcomeWidgetStore.save(welcome)
                                status = "Welcome widget configuration applied."
                            } label: {
                                LabeledIcon(icon: "rectangle.3.group.fill", title: "Apply Welcome Widget Config", tint: Plug.green)
                            }
                            .buttonStyle(.plain)
                        } header: {
                            Text("Welcome Widget")
                        } footer: {
                            Text("Applies names (\(welcome.names.joined(separator: ", "))), style and crop. The wallpaper photo itself is not included in the pack.")
                        }
                    }

                    if !meta.wallpaperFiles.isEmpty {
                        Section {
                            Button {
                                applyWallpapers(meta.wallpaperFiles)
                            } label: {
                                LabeledIcon(icon: "photo.on.rectangle.angled", title: "Stage \(meta.wallpaperFiles.count) Live Wallpaper(s)", tint: Plug.orange)
                            }
                            .buttonStyle(.plain)
                        } header: {
                            Text("Live Wallpapers")
                        } footer: {
                            Text("Copies wallpaper packs into Live Wallpapers where you can review and apply them.")
                        }
                    }
                } else if errorText == nil {
                    HStack(spacing: 10) { ProgressView(); Text("Reading theme pack…").foregroundStyle(.secondary) }
                }

                if !status.isEmpty {
                    Section("Status") { Text(status).font(.caption).foregroundStyle(.secondary) }
                }
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("Theme Pack")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { if !didExtract { didExtract = true; extract() } }
        }
    }

    private func extract() {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            errorText = "Could not read the theme pack file."
            return
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plug-theme-pack-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            errorText = "Could not prepare extraction."
            return
        }
        var err: NSString?
        guard plug_unzip_data(data, dir.path, &err) else {
            errorText = "Invalid .plugtheme archive: \((err as String?) ?? "unzip failed")"
            return
        }
        guard let metaData = try? Data(contentsOf: dir.appendingPathComponent("theme.json")),
              let parsed = try? JSONDecoder().decode(ThemePackMeta.self, from: metaData) else {
            errorText = "Missing or invalid theme.json in this theme pack."
            return
        }
        meta = parsed
        var map: [String: URL] = [:]
        for name in ["icons.aicon", "passcode.passthm"] {
            let u = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: u.path) { map[name] = u }
        }
        if !parsed.wallpaperFiles.isEmpty {
            let wdir = dir.appendingPathComponent("wallpapers")
            for name in parsed.wallpaperFiles {
                let u = wdir.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: u.path) { map["wallpapers/\(name)"] = u }
            }
        }
        extracted = map
    }

    private func applyWallpapers(_ names: [String]) {
        var count = 0
        for name in names {
            if let u = extracted["wallpapers/\(name)"], TendiesStaging.shared.add(u) != nil {
                count += 1
            }
        }
        status = "Staged \(count) wallpaper(s). Open Live Wallpapers to apply them."
    }
}


struct CommunityPackItem: Identifiable, Decodable {
    let id: String
    let name: String
    let author: String
    let description: String?
    let file: String
    let preview: String?
    var base: String = "https://jaycetheog081-ux.github.io/iconlibrary/"
    var resolvedFile: String { file.hasPrefix("http") ? file : base + file }
    var previewURLString: String {
        guard let preview, !preview.isEmpty else { return "" }
        return preview.hasPrefix("http") ? preview : base + preview
    }
}
