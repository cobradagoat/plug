// System-wide animation controls + custom font replacement / app-font profiles.
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import CoreText

// MARK: - Animation tweaks

enum AnimationTweak: String, CaseIterable, Identifiable {
    case flyIn = "SBDisableIconFlyInAnimation"
    case snapshots = "SBDisableSnapshots"
    case parallax = "SBDisableParallax"
    case clockSeconds = "SBDisableClockIconSecondsHand"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flyIn: return "Skip unlock icon fly-in"
        case .snapshots: return "Disable App Switcher snapshots"
        case .parallax: return "Disable wallpaper & icon parallax"
        case .clockSeconds: return "Freeze Clock icon second hand"
        }
    }

    var detail: String {
        switch self {
        case .flyIn: return "Skips the Home Screen icon fly-in transition when unlocking or closing apps."
        case .snapshots: return "Stops SpringBoard from capturing app preview snapshots when leaving an app."
        case .parallax: return "Turns off the tilt motion effect on Home Screen icons and wallpaper."
        case .clockSeconds: return "Stops the live second hand on the Clock app icon."
        }
    }

    var defaultsKey: String { "anim.\(rawValue)" }
}

enum AnimationPreset: String, CaseIterable, Identifiable {
    case stock = "Stock"
    case quick = "Quick"
    case snappy = "Snappy"
    case dramatic = "Dramatic"
    case cinematic = "Cinematic"
    case ultraSlow = "Ultra Slow"

    var id: String { rawValue }

    var multiplier: Double {
        switch self {
        case .stock: return 1.0
        case .quick: return 0.75
        case .snappy: return 0.5
        case .dramatic: return 2.0
        case .cinematic: return 3.0
        case .ultraSlow: return 5.0
        }
    }

    var subtitle: String {
        switch self {
        case .stock: return "Default iOS timing"
        case .quick: return "25% faster"
        case .snappy: return "2× faster"
        case .dramatic: return "2× slower"
        case .cinematic: return "3× slower"
        case .ultraSlow: return "5× slower"
        }
    }
}

enum SystemFontTarget: String, CaseIterable, Identifiable {
    case systemUI = "System UI"
    case clock = "Clock"

    var id: String { rawValue }

    var fileName: String {
        switch self {
        case .systemUI: return "SFUI.ttf"
        case .clock: return "SFUISoft.ttc"
        }
    }

    var targetPaths: [String] {
        switch self {
        case .systemUI:
            return [
                "/System/Library/Fonts/CoreUI/SFUI.ttf",
                "/System/Library/Fonts/Core/SFUI.ttf",
            ]
        case .clock:
            return [
                "/System/Library/Fonts/CoreUI/SFUISoft.ttc",
                "/System/Library/Fonts/Core/SFUISoft.ttc",
            ]
        }
    }

    var detail: String {
        switch self {
        case .systemUI: return "Replaces SFUI.ttf, the regular system interface font used across iOS."
        case .clock: return "Replaces SFUISoft.ttc, the rounded clock/lock-screen font."
        }
    }
}

// MARK: - Font library

struct ImportedFont: Codable, Identifiable, Equatable {
    let id: UUID
    var displayName: String
    var postScriptName: String
    var fileName: String
    var path: String
    var byteSize: Int64
    var importedAt: Date

    var sizeText: String { ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file) }
}

final class FontStore: ObservableObject {
    static let shared = FontStore()
    @Published var fonts: [ImportedFont] = []
    private let fm = FileManager.default
    private var loading = false

    static var root: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Plug/Fonts", isDirectory: true)
    }
    static var importedDir: URL { root.appendingPathComponent("Imported", isDirectory: true) }
    static var backupsDir: URL { root.appendingPathComponent("Backups", isDirectory: true) }
    private var stateURL: URL { Self.root.appendingPathComponent("fonts.json") }

    private init() {
        try? fm.createDirectory(at: Self.importedDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: Self.backupsDir, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: stateURL),
           let list = try? JSONDecoder().decode([ImportedFont].self, from: data) {
            fonts = list
        }
    }

    private func save() {
        guard !loading else { return }
        if let data = try? JSONEncoder().encode(fonts) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    func importFont(from url: URL) throws -> ImportedFont {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        let supported: Set<String> = ["ttf", "otf", "ttc", "otc"]
        guard supported.contains(ext) else {
            throw AppleIDError.message("Unsupported font type .\(ext). Import a .ttf, .otf or .ttc font.")
        }
        let data = try Data(contentsOf: url)
        guard data.count >= 12, data.count <= 48 * 1024 * 1024 else {
            throw AppleIDError.message("That font file is empty or too large (max 48 MB).")
        }
        // Validate the sfnt magic values: 0x00010000, 'OTTO', 'ttcf', 'true'.
        let magic = [UInt8](data.prefix(4))
        let validMagic = (magic == [0x00, 0x01, 0x00, 0x00]) || (magic == Array("OTTO".utf8)) ||
            (magic == Array("ttcf".utf8)) || (magic == Array("true".utf8))
        guard validMagic else {
            throw AppleIDError.message("That file is not a valid TrueType/OpenType font.")
        }
        try? fm.createDirectory(at: Self.importedDir, withIntermediateDirectories: true)
        let id = UUID()
        let dest = Self.importedDir.appendingPathComponent("\(id.uuidString)-\(url.lastPathComponent)")
        try data.write(to: dest, options: .atomic)

        var displayName = url.deletingPathExtension().lastPathComponent
        var postScriptName = displayName
        if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(dest as CFURL) as? [CTFontDescriptor],
           let first = descriptors.first {
            if let name = CTFontDescriptorCopyAttribute(first, kCTFontDisplayNameAttribute) as? String, !name.isEmpty {
                displayName = name
            }
            if let ps = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String, !ps.isEmpty {
                postScriptName = ps
            }
        }
        let font = ImportedFont(
            id: id, displayName: displayName, postScriptName: postScriptName,
            fileName: url.lastPathComponent, path: dest.path, byteSize: Int64(data.count), importedAt: Date()
        )
        fonts.removeAll(where: { $0.id == id })
        fonts.insert(font, at: 0)
        save()
        return font
    }

    func removeFont(_ font: ImportedFont) {
        fonts.removeAll(where: { $0.id == font.id })
        try? fm.removeItem(atPath: font.path)
        save()
    }

    func data(for font: ImportedFont) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: font.path))
    }

    func makeFontProfile(for font: ImportedFont) throws -> Data {
        let data = try data(for: font)
        let certUUID = UUID().uuidString
        let profileUUID = UUID().uuidString
        let payload: [String: Any] = [
            "PayloadType": "com.apple.font",
            "PayloadDisplayName": font.displayName,
            "PayloadIdentifier": "com.c0br4.plug.font.\(font.id.uuidString)",
            "PayloadUUID": certUUID,
            "PayloadVersion": 1,
            "PayloadContent": data,
        ]
        let profile: [String: Any] = [
            "PayloadContent": [payload],
            "PayloadDescription": "Custom font installed by Plug. Apps that support custom fonts can use \(font.displayName).",
            "PayloadDisplayName": font.displayName,
            "PayloadIdentifier": "com.c0br4.plug.fontprofile.\(font.id.uuidString)",
            "PayloadOrganization": "Plug",
            "PayloadRemovalDisallowed": false,
            "PayloadType": "Configuration",
            "PayloadUUID": profileUUID,
            "PayloadVersion": 1,
        ]
        return try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
    }
}

// MARK: - View

struct AnimationsFontsView: View {
    @EnvironmentObject private var model: PlugModel
    @ObservedObject private var fontStore = FontStore.shared
    @ObservedObject private var ota = OTAInstaller.shared
    @AppStorage("autoRespring") private var autoRespring = true
    @AppStorage("plug.anim.drag") private var dragValue = 1.0
    @State private var tweaks: [AnimationTweak: Bool] = [:]
    @State private var selectedFontID: UUID?
    @State private var fontTarget: SystemFontTarget = .systemUI
    @State private var confirmFontReplace = false
    @State private var confirmFontRestore = false
    @State private var errorText: String?
    @State private var infoText = ""
    @State private var busyFont = false

    private var selectedFont: ImportedFont? {
        guard let selectedFontID else { return fontStore.fonts.first }
        return fontStore.fonts.first(where: { $0.id == selectedFontID }) ?? fontStore.fonts.first
    }

    var body: some View {
        List {
            animationSpeedSection
            animationExtrasSection
            fontReplaceSection
            fontLibrarySection
            statusSection
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Animations & Fonts")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadDefaults)
        .confirmationDialog("Replace \(fontTarget.fileName) with \(selectedFont?.displayName ?? "font")?", isPresented: $confirmFontReplace, titleVisibility: .visible) {
            Button("Replace System Font", role: .destructive) { replaceFont() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This tries to overwrite a sealed system font. The original is backed up first. If iOS 27 blocks the write, Plug reports the exact error and leaves the font untouched; use Install as App Font Profile instead.")
        }
        .confirmationDialog("Restore original \(fontTarget.fileName)?", isPresented: $confirmFontRestore, titleVisibility: .visible) {
            Button("Restore Original Font", role: .destructive) { restoreFont() }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Animation speed

    private var animationSpeedSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Animation speed")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(String(format: "%.2f×", dragValue))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Plug.accent)
                }
                Slider(value: Binding(
                    get: { dragValue },
                    set: { newValue in
                        dragValue = (newValue * 20).rounded() / 20
                        UserDefaults.standard.set(dragValue, forKey: "plug.anim.drag")
                    }
                ), in: 0.25...5.0, step: 0.05)
                Text("Lower is faster, higher is slower. 1.0× is stock iOS.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                ForEach(AnimationPreset.allCases) { preset in
                    Button {
                        dragValue = preset.multiplier
                        UserDefaults.standard.set(dragValue, forKey: "plug.anim.drag")
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.rawValue)
                                .font(.caption.weight(.semibold))
                            Text(String(format: "%.2f× · %@", preset.multiplier, preset.subtitle))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(abs(dragValue - preset.multiplier) < 0.001 ? Plug.accent.opacity(0.16) : Color(uiColor: .tertiarySystemFill))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(abs(dragValue - preset.multiplier) < 0.001 ? Plug.accent : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text("System-Wide Animation Speed")
        } footer: {
            Text("Writes UIAnimationDragCoefficient into com.apple.UIKit and .GlobalPreferences through the active escape lease, then respring. UIKit uses it to scale transition, sheet, scrolling and app launch animations across every app.")
        }
    }

    // MARK: Animation extras

    private var animationExtrasSection: some View {
        Section {
            ForEach(AnimationTweak.allCases) { tweak in
                Toggle(isOn: Binding(
                    get: { tweaks[tweak] ?? false },
                    set: { next in
                        tweaks[tweak] = next
                        UserDefaults.standard.set(next, forKey: tweak.defaultsKey)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tweak.title).font(.subheadline)
                        Text(tweak.detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tint(Plug.accent)
            }
            Toggle("Auto respring after applying", isOn: $autoRespring)
                .tint(Plug.accent)
            Button {
                applyAnimations()
            } label: {
                HStack(spacing: 8) {
                    if model.busy { ProgressView() }
                    Label(model.busy ? "Applying…" : "Apply Animations", systemImage: "wand.and.stars")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.busy || !model.escapeActive)
            if !model.escapeActive {
                Text("Open the escape lease from Home or the Escape sheet first.")
                    .font(.caption)
                    .foregroundStyle(Plug.orange)
            }
        } header: {
            Text("System Animations")
        } footer: {
            Text("Toggles write SBDisableIconFlyInAnimation, SBDisableSnapshots, SBDisableParallax and SBDisableClockIconSecondsHand into SpringBoard/.GlobalPreferences. Turn a toggle off to remove the key and restore the stock behavior.")
        }
    }

    // MARK: Font replacement

    private var fontReplaceSection: some View {
        Section {
            Picker("Target", selection: $fontTarget) {
                ForEach(SystemFontTarget.allCases) { target in
                    Text(target.rawValue).tag(target)
                }
            }
            .pickerStyle(.segmented)
            Text(fontTarget.detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let font = selectedFont {
                VStack(alignment: .leading, spacing: 4) {
                    Text(font.displayName)
                        .font(.custom(font.postScriptName, size: 20, relativeTo: .body))
                    Text("Preview — The quick brown fox jumps over the lazy dog 1234567890")
                        .font(.custom(font.postScriptName, size: 14, relativeTo: .footnote))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Text(font.fileName)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            } else {
                Text("Import a font below to enable system font replacement.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Button {
                confirmFontReplace = true
            } label: {
                HStack(spacing: 8) {
                    if busyFont { ProgressView() }
                    Label(busyFont ? "Replacing…" : "Replace System Font (\(fontTarget.fileName))", systemImage: "textformat.size")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedFont == nil || busyFont || model.busy || !model.escapeActive)

            Button {
                confirmFontRestore = true
            } label: {
                Label("Restore Original \(fontTarget.fileName)", systemImage: "arrow.uturn.backward.circle")
            }
            .disabled(busyFont || model.busy || !model.escapeActive)

            Button {
                installFontProfile()
            } label: {
                Label("Install as App Font Profile", systemImage: "checkmark.seal")
            }
            .disabled(selectedFont == nil || busyFont)

            if ota.helperRunning && !ota.status.isEmpty {
                Text(ota.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Replace System Font")
        } footer: {
            Text("System font replacement targets /System/Library/Fonts/CoreUI/SFUI.ttf (or SFUISoft.ttc) and requires the active escape lease to be allowed to write the sealed system volume. iOS 27 normally denies that write; Plug backs up the original first, verifies read-back, and reports the exact failure instead of faking success. App Font Profile always works: it installs the font for apps that support custom fonts without touching the system.")
        }
    }

    // MARK: Font library

    private var fontLibrarySection: some View {
        Section {
            if fontStore.fonts.isEmpty {
                Text("No fonts imported yet. Add a .ttf, .otf or .ttc file.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(fontStore.fonts) { font in
                Button {
                    selectedFontID = font.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: selectedFontID == font.id || (selectedFontID == nil && selectedFont?.id == font.id) ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(selectedFont?.id == font.id ? Plug.accent : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(font.displayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(font.fileName) · \(font.sizeText)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        fontStore.removeFont(font)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            Button {
                chooseFont()
            } label: {
                Label("Import Font (.ttf / .otf / .ttc)", systemImage: "plus.circle.fill")
            }
            if let errorText {
                Text(errorText).font(.footnote).foregroundStyle(Plug.red)
            }
            if !infoText.isEmpty {
                Text(infoText).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Font Library")
        } footer: {
            Text("Imported fonts are stored under Documents/Plug/Fonts/Imported. A .ttf or .otf works for SFUI.ttf; a .ttc collection is required for the Clock font slot.")
        }
    }

    private var statusSection: some View {
        Section {
            HStack(alignment: .top, spacing: 10) {
                if model.busy || busyFont { ProgressView() }
                Text(model.lastMessage.isEmpty ? "Ready." : model.lastMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.canEditBlacklists || model.escapeActive {
                LabeledContent("Escape", value: model.escapeActive ? model.escapeProvider : (model.escapeBusy ? "Opening…" : "Offline"))
            }
        } header: {
            Text("Status")
        }
    }

    // MARK: Actions

    private func loadDefaults() {
        dragValue = UserDefaults.standard.object(forKey: "plug.anim.drag") == nil ? 1.0 : UserDefaults.standard.double(forKey: "plug.anim.drag")
        var loaded: [AnimationTweak: Bool] = [:]
        for tweak in AnimationTweak.allCases {
            loaded[tweak] = UserDefaults.standard.bool(forKey: tweak.defaultsKey)
        }
        tweaks = loaded
        if selectedFontID == nil { selectedFontID = fontStore.fonts.first?.id }
    }

    private func applyAnimations() {
        var selections: [AnimationTweak: Bool] = [:]
        for tweak in AnimationTweak.allCases {
            selections[tweak] = tweaks[tweak] ?? false
        }
        model.applyAnimationTweaks(dragCoefficient: dragValue, selections: selections, respring: autoRespring)
    }

    private func chooseFont() {
        errorText = nil
        infoText = ""
        let types = ["ttf", "otf", "ttc", "otc"].compactMap { UTType(filenameExtension: $0) } + [.data]
        _ = PlugDocumentPicker.shared.present(contentTypes: types, allowsMultiple: false) { urls in
            guard let url = urls.first else { return }
            do {
                let font = try fontStore.importFont(from: url)
                selectedFontID = font.id
                infoText = "Imported \(font.displayName)."
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func replaceFont() {
        guard let font = selectedFont, model.escapeActive else { return }
        errorText = nil
        infoText = ""
        busyFont = true
        let target = fontTarget
        let data: Data
        do {
            data = try fontStore.data(for: font)
        } catch {
            busyFont = false
            errorText = error.localizedDescription
            return
        }
        model.replaceSystemFont(data: data, target: target, respring: autoRespring) { message in
            DispatchQueue.main.async {
                busyFont = false
                if message.localizedCaseInsensitiveContains("FAIL") {
                    errorText = message
                } else {
                    infoText = message
                }
            }
        }
    }

    private func restoreFont() {
        guard model.escapeActive else { return }
        busyFont = true
        let target = fontTarget
        model.restoreSystemFont(target: target, respring: autoRespring) { message in
            DispatchQueue.main.async {
                busyFont = false
                if message.localizedCaseInsensitiveContains("FAIL") {
                    errorText = message
                } else {
                    infoText = message
                }
            }
        }
    }

    private func installFontProfile() {
        guard let font = selectedFont else { return }
        errorText = nil
        do {
            let data = try fontStore.makeFontProfile(for: font)
            ota.installFontProfile(data)
            infoText = "Safari opened the font profile. Install it in Settings › Profile Downloaded."
        } catch {
            errorText = error.localizedDescription
        }
    }
}
