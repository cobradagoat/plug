// Bundled tweak dylibs: load in Plug (own process) or inject into IPAs signed
// by Sideload/Multi. System processes (SpringBoard, etc.) are not injected on
// stock iOS 27.
import Foundation
import SwiftUI
import Darwin

struct BundledDylib: Identifiable, Equatable {
    let id: String
    let name: String
    let fileName: String
    let detail: String
    let icon: String
    let tintHex: UInt32

    var tint: Color { Color(hex: tintHex) }
}

final class DylibTweakStore: ObservableObject {
    static let shared = DylibTweakStore()
    static let loadKey = "plug.dylibs.load"
    static let injectKey = "plug.dylibs.inject"

    static let all: [BundledDylib] = [
        BundledDylib(
            id: "NeonEdge", name: "Neon Edge", fileName: "NeonEdge.pluglib",
            detail: "Animated cyan/magenta glow frame around the app window.",
            icon: "sparkles", tintHex: 0x32ADE6
        ),
        BundledDylib(
            id: "GlassShell", name: "Glass Shell", fileName: "GlassShell.pluglib",
            detail: "Frosted glass navigation/tab bars with a diagonal light sheen.",
            icon: "square.on.square", tintHex: 0x0A84FF
        ),
        BundledDylib(
            id: "Springy", name: "Springy", fileName: "Springy.pluglib",
            detail: "Turns standard UIKit animations into springy, slightly slower motion.",
            icon: "waveform.path", tintHex: 0xAF52DE
        ),
        BundledDylib(
            id: "AvenirType", name: "Avenir Type", fileName: "AvenirType.pluglib",
            detail: "Replaces system fonts with Avenir Next inside the host app.",
            icon: "textformat", tintHex: 0xFF9500
        ),
    ]

    @Published var loadInPlug: Set<String> = []
    @Published var injectIntoApps: Set<String> = []
    @Published private(set) var loadedIDs: Set<String> = []
    @Published private(set) var loadErrors: [String: String] = [:]

    private init() {
        loadInPlug = Set(UserDefaults.standard.stringArray(forKey: Self.loadKey) ?? [])
        injectIntoApps = Set(UserDefaults.standard.stringArray(forKey: Self.injectKey) ?? [])
        // Filter out IDs removed from the bundle in an update.
        let valid = Set(Self.all.map { $0.id })
        loadInPlug = loadInPlug.intersection(valid)
        injectIntoApps = injectIntoApps.intersection(valid)
    }

    func url(for dylib: BundledDylib) -> URL? {
        if let url = Bundle.main.url(forResource: dylib.id, withExtension: "pluglib") { return url }
        if let url = Bundle.main.url(forResource: dylib.id, withExtension: "pluglib", subdirectory: "Tweaks") { return url }
        let stem = (dylib.fileName as NSString).deletingPathExtension
        return Bundle.main.url(forResource: stem, withExtension: "pluglib")
    }

    func setLoadInPlug(_ id: String, enabled: Bool) {
        if enabled {
            loadInPlug.insert(id)
        } else {
            loadInPlug.remove(id)
        }
        UserDefaults.standard.set(Array(loadInPlug), forKey: Self.loadKey)
        if enabled { _ = loadDylib(id) }
    }

    func setInject(_ id: String, enabled: Bool) {
        if enabled {
            injectIntoApps.insert(id)
        } else {
            injectIntoApps.remove(id)
        }
        UserDefaults.standard.set(Array(injectIntoApps), forKey: Self.injectKey)
    }

    var injectionURLs: [URL] {
        Self.all.filter { injectIntoApps.contains($0.id) }.compactMap { url(for: $0) }
    }

    var injectableCount: Int { injectionURLs.count }

    @discardableResult
    func loadDylib(_ id: String) -> Bool {
        if loadedIDs.contains(id) { return true }
        guard let dylib = Self.all.first(where: { $0.id == id }) else { return false }
        guard let url = url(for: dylib) else {
            loadErrors[id] = "\(dylib.fileName) is missing from this build."
            return false
        }
        guard let handle = dlopen(url.path, RTLD_NOW | RTLD_GLOBAL) else {
            let message = dlerror().map { String(cString: $0) } ?? "dlopen failed"
            loadErrors[id] = message
            return false
        }
        _ = handle
        loadedIDs.insert(id)
        loadErrors.removeValue(forKey: id)
        return true
    }

    /// Called from PlugApp.init so toggled dylibs are active before SwiftUI builds its first window.
    func loadAtLaunch() {
        for id in loadInPlug.sorted() {
            _ = loadDylib(id)
        }
    }

    func reloadSelectedNow() {
        for id in loadInPlug.sorted() {
            _ = loadDylib(id)
        }
    }
}

// MARK: - View

struct DylibTweaksView: View {
    @ObservedObject private var store = DylibTweakStore.shared
    @State private var infoText = ""

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Plug.purple)
                        .frame(width: 40, height: 40)
                        .background(Plug.purple.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tweak Dylibs").font(.headline)
                        Text("\(DylibTweakStore.all.count) bundled UI hooks · on-device loader")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Dylibs")
            } footer: {
                Text("These are real arm64 iOS dylibs built from Tweaks/*.m and bundled inside Plug. Load them in Plug's own process for an instant UI makeover, or inject them into IPAs you sign and install with Sideload/Multi. Stock iOS 27 does not allow injecting into SpringBoard or untouched system apps; system-wide preference tweaks live in Animations & Fonts and System Extras.")
            }

            Section {
                ForEach(DylibTweakStore.all) { dylib in
                    dylibRow(dylib, mode: .plug)
                }
                Button {
                    store.reloadSelectedNow()
                    infoText = "Requested load for selected dylibs. New screens and animations should pick them up; restart Plug from the App Switcher for a clean full reload."
                } label: {
                    Label("Load Selected Now", systemImage: "bolt.fill")
                }
                .disabled(store.loadInPlug.isEmpty)
                if !store.loadedIDs.isEmpty {
                    Button(role: .destructive) {
                        for id in store.loadInPlug { store.setLoadInPlug(id, enabled: false) }
                        infoText = "Dylibs can't be unloaded from a running process. Close Plug from the App Switcher and reopen to return to the stock UI."
                    } label: {
                        Label("Disable All in Plug (takes effect after restart)", systemImage: "power")
                    }
                }
            } header: {
                Text("Load in Plug")
            } footer: {
                Text("Enabled dylibs load automatically next time Plug launches. Turning one off does not unload it from the current process — close Plug from the App Switcher and reopen.")
            }

            Section {
                ForEach(DylibTweakStore.all) { dylib in
                    dylibRow(dylib, mode: .inject)
                }
            } header: {
                Text("Inject into Signed IPAs")
            } footer: {
                Text("Selected dylibs (\(store.injectableCount)) are copied into the IPA root and linked with @executable_path when you sign with Sideload or Multi and “Inject enabled dylibs” is on. The signer signs the injected dylibs with your certificate/Apple ID.")
            }

            Section {
                ForEach(DylibTweakStore.all) { dylib in
                    HStack {
                        Text(dylib.name)
                        Spacer()
                        if store.loadedIDs.contains(dylib.id) {
                            Label("Loaded", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(Plug.green)
                        } else if let error = store.loadErrors[dylib.id] {
                            Text(error)
                                .font(.caption2)
                                .foregroundStyle(Plug.red)
                                .lineLimit(2)
                                .multilineTextAlignment(.trailing)
                        } else {
                            Text("Not loaded")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if !infoText.isEmpty {
                    Text(infoText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Runtime Status")
            } footer: {
                Text("Neon Edge adds a pulsing glow frame; Glass Shell restyles navigation/tab bars and adds a sheen; Springy rewrites UIKit animation timing; Avenir Type swaps system fonts to Avenir Next. These effects are visible in Plug and in any IPA you inject them into.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Dylib Tweaks")
        .navigationBarTitleDisplayMode(.inline)
    }

    private enum RowMode: Equatable { case plug, inject }

    private func dylibRow(_ dylib: BundledDylib, mode: RowMode) -> some View {
        let isOn: Bool = mode == .plug ? store.loadInPlug.contains(dylib.id) : store.injectIntoApps.contains(dylib.id)
        return Toggle(isOn: Binding(
            get: { isOn },
            set: { next in
                if mode == .plug {
                    store.setLoadInPlug(dylib.id, enabled: next)
                } else {
                    store.setInject(dylib.id, enabled: next)
                }
            }
        )) {
            HStack(alignment: .top, spacing: 11) {
                PlugIconTile(icon: dylib.icon, tint: dylib.tint, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(dylib.name).font(.subheadline.weight(.semibold))
                        if mode == .plug && store.loadedIDs.contains(dylib.id) {
                            PlugChip(text: "LOADED", color: Plug.green)
                        }
                    }
                    Text(dylib.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Plug.accent)
    }
}
