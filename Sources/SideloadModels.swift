// Sideloading + Multi (up to 10 app slots) data models and persistence.
import Foundation
import SwiftUI
import Security
import RorkSign

// MARK: - Keychain

enum SideloadKeychain {
    private static let service = "com.c0br4.plug.sideload"

    @discardableResult
    static func set(_ data: Data, account: String) -> Bool {
        delete(account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func get(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    static func deleteAll(prefix: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return }
        for item in items {
            if let account = item[kSecAttrAccount as String] as? String, account.hasPrefix(prefix) {
                delete(account)
            }
        }
    }
}

// MARK: - Models

struct SideloadCredential: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case certificate
        case appleID

        var label: String {
            switch self {
            case .certificate: return "Certificate"
            case .appleID: return "Apple ID"
            }
        }
    }

    let id: UUID
    var kind: Kind
    var name: String
    var teamID: String
    var teamName: String?
    var bundlePattern: String?
    var certificateExpiry: Date?
    var profileExpiry: Date?
    var commonName: String?
    var appleID: String?
    var appleIDName: String?
    var createdAt: Date

    var isWildcard: Bool {
        guard let bundlePattern else { return false }
        return bundlePattern.contains("*")
    }

    var subtitle: String {
        if kind == .appleID {
            let team = teamName.map { " · \($0)" } ?? ""
            return "Apple ID account\(team)"
        }
        let pattern = bundlePattern ?? "profile"
        return "Team \(teamID) · App ID \(pattern)"
    }

    func authorizes(bundleID: String) -> Bool {
        guard let pattern = bundlePattern, !pattern.isEmpty else { return true }
        if pattern == "*" { return true }
        if pattern.hasSuffix(".*") {
            let prefix = String(pattern.dropLast(1))
            return bundleID.hasPrefix(prefix)
        }
        return pattern == bundleID
    }

    func isExpired(_ now: Date = Date()) -> Bool {
        if let profileExpiry, profileExpiry <= now { return true }
        if let certificateExpiry, certificateExpiry <= now { return true }
        return false
    }
}

struct SideloadIPA: Codable, Identifiable, Equatable {
    let id: UUID
    var fileName: String
    var storedPath: String
    var appName: String
    var bundleID: String
    var version: String
    var size: Int64
    var iconPath: String?
    var urlScheme: String?
    var importedAt: Date

    var displaySize: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

struct MultiSlot: Codable, Identifiable, Equatable {
    let id: UUID
    var ipaID: UUID
    var appName: String
    var originalBundleID: String
    var bundleID: String
    var displayName: String
    var credentialID: UUID?
    var signedIPAPath: String?
    var signedAt: Date?
    var installed: Bool
    var installedAt: Date?
    var iconPath: String?
    var urlScheme: String?
    var createdAt: Date

    var statusText: String {
        if installed { return "Installed" }
        if signedIPAPath != nil { return "Signed · ready to install" }
        return "Waiting to sign"
    }
}

// MARK: - Store

final class SideloadStore: ObservableObject {
    static let shared = SideloadStore()
    static let maxMultiApps = 10

    @Published var credentials: [SideloadCredential] = []
    @Published var ipas: [SideloadIPA] = []
    @Published var slots: [MultiSlot] = []
    @Published var selectedCredentialID: UUID?

    private let fm = FileManager.default
    private var loading = false

    private init() {
        ensureDirectories()
        loadState()
    }

    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var root: URL {
        documents.appendingPathComponent("Plug/Sideload", isDirectory: true)
    }

    static var multiRoot: URL {
        documents.appendingPathComponent("Plug/Multi", isDirectory: true)
    }

    static var ipasDir: URL { root.appendingPathComponent("IPAs", isDirectory: true) }
    static var iconsDir: URL { root.appendingPathComponent("Icons", isDirectory: true) }
    static var signedDir: URL { root.appendingPathComponent("Signed", isDirectory: true) }
    static var multiSignedDir: URL { multiRoot.appendingPathComponent("Signed", isDirectory: true) }
    static var multiIconsDir: URL { multiRoot.appendingPathComponent("Icons", isDirectory: true) }

    private var stateURL: URL { Self.root.appendingPathComponent("state.json") }

    private func ensureDirectories() {
        for dir in [Self.root, Self.multiRoot, Self.ipasDir, Self.iconsDir, Self.signedDir, Self.multiSignedDir, Self.multiIconsDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    private struct State: Codable {
        var credentials: [SideloadCredential]
        var ipas: [SideloadIPA]
        var slots: [MultiSlot]
        var selectedCredentialID: UUID?
    }

    private func loadState() {
        loading = true
        defer { loading = false }
        guard let data = try? Data(contentsOf: stateURL),
              let state = try? JSONDecoder().decode(State.self, from: data) else { return }
        credentials = state.credentials
        ipas = state.ipas
        slots = state.slots
        selectedCredentialID = state.selectedCredentialID
        selectedCredentialID = selectedCredentialID ?? credentials.first?.id
    }

    func save() {
        guard !loading else { return }
        let state = State(credentials: credentials, ipas: ipas, slots: slots, selectedCredentialID: selectedCredentialID)
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }

    // MARK: Credentials

    var selectedCredential: SideloadCredential? {
        guard let selectedCredentialID else { return credentials.first }
        return credentials.first(where: { $0.id == selectedCredentialID }) ?? credentials.first
    }

    func selectCredential(_ id: UUID) {
        selectedCredentialID = id
        save()
    }

    func credential(_ id: UUID?) -> SideloadCredential? {
        guard let id else { return nil }
        return credentials.first(where: { $0.id == id })
    }

    func addCredential(_ credential: SideloadCredential) {
        credentials.removeAll(where: { $0.id == credential.id })
        credentials.insert(credential, at: 0)
        if selectedCredentialID == nil { selectedCredentialID = credential.id }
        save()
    }

    func updateCredential(_ credential: SideloadCredential) {
        if let index = credentials.firstIndex(where: { $0.id == credential.id }) {
            credentials[index] = credential
        } else {
            credentials.insert(credential, at: 0)
        }
        save()
    }

    func removeCredential(_ credential: SideloadCredential) {
        credentials.removeAll(where: { $0.id == credential.id })
        SideloadKeychain.deleteAll(prefix: "cred.\(credential.id.uuidString).")
        if selectedCredentialID == credential.id {
            selectedCredentialID = credentials.first?.id
        }
        save()
    }

    // MARK: IPAs

    func addIPA(_ ipa: SideloadIPA) {
        ipas.removeAll(where: { $0.id == ipa.id || $0.bundleID == ipa.bundleID && $0.version == ipa.version && $0.appName == ipa.appName })
        ipas.insert(ipa, at: 0)
        save()
    }

    func removeIPA(_ ipa: SideloadIPA) {
        ipas.removeAll(where: { $0.id == ipa.id })
        try? fm.removeItem(atPath: ipa.storedPath)
        if let iconPath = ipa.iconPath { try? fm.removeItem(atPath: iconPath) }
        save()
    }

    func ipa(_ id: UUID) -> SideloadIPA? {
        ipas.first(where: { $0.id == id })
    }

    // MARK: Multi slots

    var canAddSlot: Bool { slots.count < Self.maxMultiApps }

    func addSlot(_ slot: MultiSlot) throws {
        guard canAddSlot else {
            throw NSError(domain: "Plug.Multi", code: 10, userInfo: [NSLocalizedDescriptionKey: "Multi is limited to \(Self.maxMultiApps) apps. Delete a slot first."])
        }
        slots.append(slot)
        save()
    }

    func updateSlot(_ slot: MultiSlot) {
        if let index = slots.firstIndex(where: { $0.id == slot.id }) {
            slots[index] = slot
            save()
        }
    }

    func removeSlot(_ slot: MultiSlot) {
        slots.removeAll(where: { $0.id == slot.id })
        if let path = slot.signedIPAPath { try? fm.removeItem(atPath: path) }
        if let iconPath = slot.iconPath { try? fm.removeItem(atPath: iconPath) }
        save()
    }

    func nextMultiBundleID(from original: String) -> String {
        var index = 1
        while true {
            let candidate = "\(original).plugmulti\(index)"
            if !slots.contains(where: { $0.bundleID == candidate }) { return candidate }
            index += 1
        }
    }

    func nextMultiName(from name: String) -> String {
        var index = 2
        while slots.contains(where: { $0.displayName == "\(name) \(index)" }) { index += 1 }
        return "\(name) \(index)"
    }

    // MARK: IPA import

    /// Copies the IPA into Plug's storage, extracts metadata/icon, and reads URL schemes.
    func importIPA(from url: URL) async throws -> SideloadIPA {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let id = UUID()
        ensureDirectories()
        let originalName = url.lastPathComponent.isEmpty ? "Imported.ipa" : url.lastPathComponent
        let stored = Self.ipasDir.appendingPathComponent("\(id.uuidString).ipa")
        try fm.copyItem(at: url, to: stored)
        let size = (try? fm.attributesOfItem(atPath: stored.path)[.size] as? NSNumber)?.int64Value ?? 0

        do {
            let ipa = try await Task.detached(priority: .userInitiated) { () -> SideloadIPA in
                let temp = FileManager.default.temporaryDirectory.appendingPathComponent("plug-ipa-\(id.uuidString)", isDirectory: true)
                defer { try? FileManager.default.removeItem(at: temp) }
                try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
                let metaDir = temp.appendingPathComponent("meta", isDirectory: true)
                let meta = try RorkSigner.extractIPAMetadata(at: stored, outputDirectory: metaDir)
                var iconPath: String? = nil
                if !meta.iconName.isEmpty {
                    let iconURL = metaDir.appendingPathComponent(meta.iconName)
                    let dst = SideloadStore.iconsDir.appendingPathComponent("\(id.uuidString).png")
                    if let data = try? Data(contentsOf: iconURL), !data.isEmpty {
                        try? data.write(to: dst, options: .atomic)
                        iconPath = dst.path
                    }
                }
                var urlScheme: String? = nil
                let extractDir = temp.appendingPathComponent("payload", isDirectory: true)
                try? FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
                let bytes = try Data(contentsOf: stored, options: .mappedIfSafe)
                var unzipErr: NSString?
                if plug_unzip_data(bytes, extractDir.path, &unzipErr) {
                    let payload = extractDir.appendingPathComponent("Payload", isDirectory: true)
                    if let apps = try? FileManager.default.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil),
                       let app = apps.first(where: { $0.pathExtension == "app" }) ?? apps.first {
                        let infoURL = app.appendingPathComponent("Info.plist")
                        if let infoData = try? Data(contentsOf: infoURL),
                           let plist = try? PropertyListSerialization.propertyList(from: infoData, options: [], format: nil) as? [String: Any],
                           let urlTypes = plist["CFBundleURLTypes"] as? [[String: Any]] {
                            for type in urlTypes {
                                if let schemes = type["CFBundleURLSchemes"] as? [String],
                                   let scheme = schemes.first(where: { !$0.isEmpty && !$0.lowercased().hasPrefix("fb") }) {
                                    urlScheme = scheme
                                    break
                                }
                            }
                        }
                    }
                }
                return SideloadIPA(
                    id: id, fileName: originalName, storedPath: stored.path,
                    appName: meta.appName.isEmpty ? stored.deletingPathExtension().lastPathComponent : meta.appName,
                    bundleID: meta.appBundleIdentifier,
                    version: meta.appVersion.isEmpty ? "1.0" : meta.appVersion,
                    size: size, iconPath: iconPath, urlScheme: urlScheme, importedAt: Date()
                )
            }.value
            await MainActor.run { self.addIPA(ipa) }
            return ipa
        } catch {
            try? fm.removeItem(at: stored)
            throw error
        }
    }
}
