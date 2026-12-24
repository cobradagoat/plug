import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct CommunityPasscodeTheme: Identifiable, Decodable {
    let name: String
    let description: String
    let url: String
    let preview: String
    let contact: [String: String]?
    let version: String?

    var id: String { url }
    var author: String {
        let values = (contact ?? [:]).values.filter { !$0.isEmpty }
        return values.isEmpty ? "cowabun.ga" : values.joined(separator: " · ")
    }
}

struct PasscodeThemeView: View {
    @EnvironmentObject private var app: PlugModel
    let initialURL: URL?

    @State private var didHandleInitial = false
    @State private var tab = 0
    @State private var communityThemes: [CommunityPasscodeTheme] = []
    @State private var communityLoading = false
    @State private var communityError: String?
    @State private var downloadingTheme: String?
    @State private var savedThemes: [URL] = []
    @State private var showLockPreview = false

    @State private var digits: [Data] = []
    @State private var themeName = ""
    @State private var snapshot: KeypadThemeStore.Snapshot?
    @State private var checking = false
    @State private var busy = false
    @State private var busyTitle = ""
    @State private var errorText: String?
    @State private var logLines: [String] = []
    @State private var showApplyConfirm = false
    @State private var showRestoreConfirm = false
    @State private var alertMessage: String?
    @State private var offerRespring = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)
    private let communityBase = "https://raw.githubusercontent.com/leminlimez/Cowabunga-explore-repo/main/"

    init(initialURL: URL? = nil) {
        self.initialURL = initialURL
    }

    private var canApply: Bool {
        digits.count == 10 && snapshot?.canApply == true && !checking && !busy
    }

    var body: some View {
        List {
            Section {
                Picker("Source", selection: $tab) {
                    Text("Local").tag(0)
                    Text("Community").tag(1)
                }
                .pickerStyle(.segmented)
            }

            if tab == 0 {
                systemSection
                importSection
                if !digits.isEmpty { previewSection }
                actionSection
                if !savedThemes.isEmpty { savedSection }
                if !logLines.isEmpty { logSection }
            } else {
                communitySection
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Passcode Theme")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            refreshKeypad()
            reloadSavedThemes()
            if let initialURL, !didHandleInitial {
                didHandleInitial = true
                loadPasscode(initialURL)
            }
            if tab == 1 && communityThemes.isEmpty {
                await loadCommunity()
            }
        }
        .onChange(of: tab) { _, newValue in
            if newValue == 1 && communityThemes.isEmpty {
                Task { await loadCommunity() }
            }
        }
        .alert("Passcode Theme", isPresented: Binding(
            get: { errorText != nil || alertMessage != nil },
            set: { if !$0 { errorText = nil; alertMessage = nil; offerRespring = false } }
        )) {
            if offerRespring {
                Button("Refresh SpringBoard") {
                    alertMessage = nil
                    offerRespring = false
                    app.respring()
                }
                Button("Later", role: .cancel) { alertMessage = nil; offerRespring = false }
            } else {
                Button("OK", role: .cancel) { errorText = nil; alertMessage = nil }
            }
        } message: {
            Text(errorText ?? alertMessage ?? "")
        }
        .confirmationDialog("Apply this passcode theme?", isPresented: $showApplyConfirm, titleVisibility: .visible) {
            Button("Apply") { applyTheme() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current keypad images are backed up first, then replaced and verified.")
        }
        .confirmationDialog("Restore original keypad artwork?", isPresented: $showRestoreConfirm, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { restoreTheme() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Restores the keypad images saved before the first apply.")
        }
        .overlay {
            if busy {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(busyTitle)
                            .font(.footnote)
                    }
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    // MARK: - Sections

    private var systemSection: some View {
        Section {
            HStack(alignment: .top, spacing: 10) {
                if checking {
                    ProgressView()
                } else {
                    Image(systemName: snapshot?.canApply == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(snapshot?.canApply == true ? Color.green : Color.orange)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(systemStatusTitle)
                        .font(.subheadline.weight(.medium))
                    if let snapshot {
                        Text("\(snapshot.targetCount) key image(s) in \(snapshot.directories.count) cache director\(snapshot.directories.count == 1 ? "y" : "ies") · \(snapshot.setCount) complete 0–9 set(s)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if !snapshot.issues.isEmpty {
                            Text(snapshot.issues.prefix(3).joined(separator: "\n"))
                                .font(.caption2)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else if let errorText {
                        Text(errorText)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }

            Button("Check System Keypad Again") {
                refreshKeypad()
            }
            .disabled(checking || busy)
        } header: {
            Text("System Keypad")
        } footer: {
            Text("Passcode themes replace the existing TelephonyUI keypad PNGs under /private/var/mobile/Library/Caches/TelephonyUI-8, -9 and -10. Open the passcode keypad once if no cache files are found. This does not change your passcode.")
        }
    }

    private var systemStatusTitle: String {
        if checking { return "Checking keypad cache…" }
        guard let snapshot else { return "Keypad check failed" }
        if snapshot.canApply { return "System keypad ready" }
        if snapshot.targetCount == 0 { return "No keypad PNGs found" }
        return "Keypad needs attention"
    }

    private var importSection: some View {
        Section {
            Button {
                beginImport()
            } label: {
                Label("Select .passthm File", systemImage: "square.and.arrow.down")
            }
            .disabled(busy || checking)
        } header: {
            Text("Import")
        } footer: {
            Text("Choose a .passthm or ZIP archive containing ten key images for digits 0–9. Files named 0.png … 9.png, 0@2x.png, or localized names like en-0-… are accepted.")
        }
    }

    private var previewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(themeName.isEmpty ? "Imported theme" : themeName)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text("\(digits.count) of 10 key images")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Remove", role: .destructive) {
                        digits = []
                        themeName = ""
                        logLines = []
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(0..<min(digits.count, 10), id: \.self) { index in
                        KeypadThumbnail(data: digits[index], digit: index)
                    }
                }
                .padding(.vertical, 4)

                if digits.count == 10 {
                    Button {
                        showLockPreview = true
                    } label: {
                        Label("Preview on Lock Screen", systemImage: "lock.iphone")
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
        } header: {
            Text("Preview")
        }
        .sheet(isPresented: $showLockPreview) {
            LockScreenMockView(digits: digits)
        }
    }

    private var actionSection: some View {
        Section {
            Button {
                showApplyConfirm = true
            } label: {
                Label("Apply Passcode Theme", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canApply)

            Button {
                exportCurrentKeypad()
            } label: {
                Label("Export Current Keypad (.passthm)", systemImage: "square.and.arrow.up")
            }
            .disabled(busy)

            if snapshot?.hasBackup == true {
                Button(role: .destructive) {
                    showRestoreConfirm = true
                } label: {
                    Label("Restore Original Keypad", systemImage: "arrow.uturn.backward")
                }
                .disabled(busy || checking)
            }
        } header: {
            Text("Apply")
        } footer: {
            Text("The original keypad PNGs are saved once in app support before the first apply. Restore brings that saved set back.")
        }
    }

    private var logSection: some View {
        Section("Last Operation") {
            ForEach(Array(logLines.suffix(12).enumerated()), id: \.offset) { pair in
                Text(pair.element)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Actions

    private func refreshKeypad() {
        guard !checking, !busy else { return }
        checking = true
        Task.detached(priority: .userInitiated) {
            let result: Result<KeypadThemeStore.Snapshot, Error> = {
                do { return .success(try KeypadThemeStore.shared.inspect()) }
                catch { return .failure(error) }
            }()
            await MainActor.run {
                checking = false
                switch result {
                case .success(let snap):
                    snapshot = snap
                    if snap.canApply { errorText = nil }
                case .failure(let error):
                    snapshot = nil
                    errorText = PasscodeThemeErrorText.message(error)
                }
            }
        }
    }

    private func beginImport() {
        errorText = nil
        var types: [UTType] = []
        if let passthm = UTType(filenameExtension: "passthm") { types.append(passthm) }
        if let zip = UTType(filenameExtension: "zip") { types.append(zip) }
        types.append(.data)
        let presented = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: false) { urls in
            guard let url = urls.first else { return }
            DispatchQueue.main.async { loadPasscode(url) }
        }
        if !presented {
            errorText = "Could not open the file picker."
        }
    }

    private func loadPasscode(_ url: URL) {
        guard !busy else { return }
        busy = true
        busyTitle = "Reading .passthm…"
        let filename = url.lastPathComponent
        let rawData = try? Data(contentsOf: url)
        let saveName = filename
        Task.detached(priority: .userInitiated) {
            let result: Result<[Data], Error> = {
                do {
                    let bytes = try ThemeImages.readArchive(from: url)
                    return .success(try ThemeImages.digits(in: bytes))
                } catch {
                    return .failure(error)
                }
            }()
            if case .success = result, let rawData {
                await MainActor.run { saveThemeCopy(rawData, preferredName: saveName) }
            }
            await MainActor.run {
                busy = false
                switch result {
                case .success(let images):
                    digits = images
                    themeName = (filename as NSString).deletingPathExtension
                    logLines = []
                    errorText = nil
                case .failure(let error):
                    errorText = PasscodeThemeErrorText.message(error)
                }
            }
        }
    }

    private func applyTheme() {
        guard canApply else { return }
        let images = digits
        busy = true
        busyTitle = "Applying passcode theme…"
        let collector = LineCollector(tag: "passcode")
        Task.detached(priority: .userInitiated) {
            let result: Result<KeypadThemeStore.Report, Error> = {
                do {
                    return .success(try KeypadThemeStore.shared.apply(digits: images, log: { collector.add($0) }))
                } catch {
                    collector.add(PasscodeThemeErrorText.message(error))
                    return .failure(error)
                }
            }()
            await MainActor.run {
                busy = false
                logLines = collector.snapshot
                switch result {
                case .success(let report):
                    alertMessage = "Applied \(report.fileCount) keypad image(s). Lock and unlock the device or refresh SpringBoard to see it."
                    offerRespring = true
                case .failure(let error):
                    errorText = PasscodeThemeErrorText.message(error)
                }
                refreshKeypad()
            }
        }
    }

    private func restoreTheme() {
        guard !busy else { return }
        busy = true
        busyTitle = "Restoring keypad artwork…"
        let collector = LineCollector(tag: "passcode")
        Task.detached(priority: .userInitiated) {
            let result: Result<KeypadThemeStore.Report, Error> = {
                do {
                    return .success(try KeypadThemeStore.shared.restore(log: { collector.add($0) }))
                } catch {
                    collector.add(PasscodeThemeErrorText.message(error))
                    return .failure(error)
                }
            }()
            await MainActor.run {
                busy = false
                logLines = collector.snapshot
                switch result {
                case .success(let report):
                    alertMessage = "Restored \(report.fileCount) original keypad image(s)."
                    offerRespring = true
                case .failure(let error):
                    errorText = PasscodeThemeErrorText.message(error)
                }
                refreshKeypad()
            }
        }
    }

    private var savedDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Plug/PasscodeThemes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func reloadSavedThemes() {
        savedThemes = ((try? FileManager.default.contentsOfDirectory(at: savedDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [])
            .filter { $0.pathExtension.lowercased() == "passthm" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func saveThemeCopy(_ data: Data, preferredName: String) {
        var name = preferredName.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
        if name.isEmpty { name = "Passcode-Theme" }
        if !name.lowercased().hasSuffix(".passthm") { name += ".passthm" }
        let url = savedDirectory.appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        reloadSavedThemes()
    }

    private var savedSection: some View {
        Section {
            ForEach(savedThemes, id: \.self) { url in
                Button {
                    loadPasscode(url)
                } label: {
                    HStack {
                        Label(url.deletingPathExtension().lastPathComponent, systemImage: "lock.doc")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("Load").font(.caption).foregroundStyle(Plug.accent)
                    }
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button(role: .destructive) {
                        try? FileManager.default.removeItem(at: url)
                        reloadSavedThemes()
                    } label: { Label("Delete", systemImage: "trash") }
                }
                .contextMenu {
                    Button {
                        if !PlugSharePresenter.shared.present(fileURL: url) {
                            errorText = "Could not open the share sheet."
                        }
                    } label: { Label("Share .passthm", systemImage: "square.and.arrow.up") }
                }
            }
        } header: {
            Text("Saved Passcode Themes")
        } footer: {
            Text("Imported and downloaded .passthm files are kept locally for quick reuse on the device.")
        }
    }

    private func exportCurrentKeypad() {
        guard !busy else { return }
        busy = true
        busyTitle = "Exporting keypad…"
        Task.detached(priority: .userInitiated) {
            let result: Result<URL, Error> = {
                do {
                    let digits = try KeypadThemeStore.shared.exportDigits()
                    var dict: [String: Data] = [:]
                    for (idx, data) in digits.enumerated() { dict["\(idx).png"] = data }
                    var err: NSString?
                    guard let zip = plug_zip_store(dict, &err) else {
                        throw NSError(domain: "PlugPasscode", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not build .passthm"])
                    }
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Plug-Passcode.passthm")
                    try zip.write(to: url, options: .atomic)
                    return .success(url)
                } catch { return .failure(error) }
            }()
            await MainActor.run {
                busy = false
                switch result {
                case .success(let url):
                    if !PlugSharePresenter.shared.present(fileURL: url) {
                        errorText = "Could not open the share sheet."
                    }
                case .failure(let error):
                    errorText = PasscodeThemeErrorText.message(error)
                }
            }
        }
    }

    // MARK: - Community (cowabun.ga / Cowabunga explore repo)

    @ViewBuilder
    private var communitySection: some View {
        Section {
            if communityLoading && communityThemes.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading passcode themes…").foregroundStyle(.secondary)
                }
            } else if let communityError, communityThemes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(communityError).font(.caption).foregroundStyle(Plug.red)
                    Button("Retry") { Task { await loadCommunity() } }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            } else if communityThemes.isEmpty {
                Text("No community passcode themes found.").foregroundStyle(.secondary)
            } else {
                ForEach(communityThemes) { theme in
                    communityRow(theme)
                }
            }
            if let communityError, !communityThemes.isEmpty {
                Text(communityError).font(.caption).foregroundStyle(Plug.red)
            }
        } header: {
            HStack {
                Text("Community Themes")
                Spacer()
                Button {
                    Task { await loadCommunity() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(communityLoading)
            }
        } footer: {
            Text("Live passcode themes from the cowabun.ga / Cowabunga Explore library. Tap Get to download a .passthm, decode its 0–9 key images, then review and apply in the Local tab.")
        }
    }

    private func communityRow(_ theme: CommunityPasscodeTheme) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                if let url = URL(string: communityBase + theme.preview) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image): image.resizable().scaledToFill()
                        default: Image(systemName: "lock.rotation").foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Image(systemName: "lock.rotation").foregroundStyle(.secondary)
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(theme.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text("by \(theme.author)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if !theme.description.isEmpty {
                    Text(theme.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            if downloadingTheme == theme.id {
                ProgressView().padding(.top, 8)
            } else {
                Button("Get") {
                    Task { await downloadCommunity(theme) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(downloadingTheme != nil || busy)
            }
        }
        .padding(.vertical, 3)
        .contextMenu {
            Link(destination: URL(string: "https://github.com/leminlimez/Cowabunga-explore-repo/issues/new?title=Broken%20passcode%20theme")!) {
                Label("Report Broken Theme", systemImage: "exclamationmark.bubble")
            }
        }
    }

    private func loadCommunity() async {
        guard !communityLoading else { return }
        communityLoading = true
        communityError = nil
        do {
            guard let url = URL(string: communityBase + "passcode-themes.json") else { throw URLError(.badURL) }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            communityThemes = try JSONDecoder().decode([CommunityPasscodeTheme].self, from: data)
            cacheWrite("passcode-themes.json", data: data)
        } catch {
            if let cached = cacheRead("passcode-themes.json"),
               let saved = try? JSONDecoder().decode([CommunityPasscodeTheme].self, from: cached) {
                communityThemes = saved
                communityError = "Offline cache: \(error.localizedDescription)"
            } else {
                communityError = "Could not load community passcode themes: \(error.localizedDescription)"
            }
        }
        communityLoading = false
    }

    private func cacheDirectory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Plug/Cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func cacheWrite(_ name: String, data: Data) {
        try? data.write(to: cacheDirectory().appendingPathComponent(name), options: .atomic)
    }

    private func cacheRead(_ name: String) -> Data? {
        try? Data(contentsOf: cacheDirectory().appendingPathComponent(name))
    }

    private func downloadCommunity(_ theme: CommunityPasscodeTheme) async {
        guard downloadingTheme == nil, !busy else { return }
        downloadingTheme = theme.id
        communityError = nil
        defer { downloadingTheme = nil }
        do {
            guard let url = URL(string: communityBase + theme.url) else { throw URLError(.badURL) }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let images = try await Task.detached(priority: .userInitiated) {
                try ThemeImages.digits(in: data)
            }.value
            saveThemeCopy(data, preferredName: theme.name)
            digits = images
            themeName = theme.name
            logLines = []
            errorText = nil
            tab = 0
        } catch {
            communityError = "Download failed: \(error.localizedDescription)"
        }
    }
}

private struct KeypadThumbnail: View {
    let data: Data
    let digit: Int

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                if let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(3)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            Text("\(digit)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
