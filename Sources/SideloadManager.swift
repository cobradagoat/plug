// Coordinates certificate import, RorkSign IPA signing and launching signed apps.
import Foundation
import UIKit
import SwiftUI
import ObjectiveC
import RorkSign

final class SideloadManager: ObservableObject {
    static let shared = SideloadManager()

    @Published var busy = false
    @Published var progress = ""

    private init() {}

    private func setProgress(_ text: String) {
        DispatchQueue.main.async {
            self.progress = text
        }
    }

    // MARK: Certificate import

    private struct CertificatePreview {
        let teamID: String
        let bundlePattern: String?
        let profileExpiry: Date?
        let commonName: String
        let certificateExpiry: Date
    }

    @discardableResult
    func importCertificate(p12URL: URL, profileURL: URL, password: String) async throws -> SideloadCredential {
        let p12Scoped = p12URL.startAccessingSecurityScopedResource()
        let profileScoped = profileURL.startAccessingSecurityScopedResource()
        defer {
            if p12Scoped { p12URL.stopAccessingSecurityScopedResource() }
            if profileScoped { profileURL.stopAccessingSecurityScopedResource() }
        }
        let p12Data = try Data(contentsOf: p12URL)
        let profileData = try Data(contentsOf: profileURL)
        guard !p12Data.isEmpty else { throw AppleIDError.message("The .p12 certificate file is empty.") }
        guard !profileData.isEmpty else { throw AppleIDError.message("The .mobileprovision profile is empty.") }

        await MainActor.run {
            self.busy = true
            self.progress = "Validating certificate and provisioning profile…"
        }
        defer {
            DispatchQueue.main.async {
                self.busy = false
                self.progress = ""
            }
        }

        let preview: CertificatePreview
        do {
            preview = try await Task.detached(priority: .userInitiated) {
                let profile = try RorkSigner.decodeProvisioningProfile(profileData)
                let teamID = try RorkSigner.validatedTeamIdentifier(
                    provisioningProfileData: profileData, credentialData: p12Data, password: password
                )
                let identity = try SigningIdentity(pkcs12Data: p12Data, password: password)
                return CertificatePreview(
                    teamID: teamID,
                    bundlePattern: profile.authorizedBundleIdentifier,
                    profileExpiry: profile.expirationDate,
                    commonName: identity.subjectCommonName,
                    certificateExpiry: identity.certificateExpirationDate
                )
            }.value
        } catch {
            throw AppleIDError.message("Certificate check failed: \(error.localizedDescription)")
        }

        if let expiry = preview.profileExpiry, expiry <= Date() {
            throw AppleIDError.message("That provisioning profile expired on \(expiry.formatted(date: .abbreviated, time: .omitted)). Generate a new profile and import it again.")
        }
        if preview.certificateExpiry <= Date() {
            throw AppleIDError.message("That signing certificate expired on \(preview.certificateExpiry.formatted(date: .abbreviated, time: .omitted)).")
        }

        let id = UUID()
        let aux = id.uuidString
        guard SideloadKeychain.set(p12Data, account: "cred.\(aux).p12"),
              SideloadKeychain.set(Data(password.utf8), account: "cred.\(aux).password"),
              SideloadKeychain.set(profileData, account: "cred.\(aux).profile") else {
            throw AppleIDError.message("Could not save the certificate to the Keychain.")
        }
        let credential = SideloadCredential(
            id: id, kind: .certificate,
            name: preview.commonName.isEmpty ? "iOS Certificate" : preview.commonName,
            teamID: preview.teamID, teamName: nil,
            bundlePattern: preview.bundlePattern,
            certificateExpiry: preview.certificateExpiry,
            profileExpiry: preview.profileExpiry,
            commonName: preview.commonName, appleID: nil, appleIDName: nil, createdAt: Date()
        )
        await MainActor.run {
            let store = SideloadStore.shared
            store.addCredential(credential)
            store.selectCredential(credential.id)
        }
        return credential
    }

    // MARK: Signing

    struct SignRequest {
        var ipa: SideloadIPA
        var credential: SideloadCredential
        var targetBundleID: String
        var displayName: String?
        var removeExtensions: Bool
        var removeWatchApps: Bool = false
        var injectDylibs: Bool = true
        var outputURL: URL
    }

    func sign(_ request: SignRequest) async throws -> URL {
        await MainActor.run {
            self.busy = true
            self.progress = "Preparing \(request.ipa.appName)…"
        }
        defer {
            DispatchQueue.main.async {
                self.busy = false
                self.progress = ""
            }
        }

        let ipaURL = URL(fileURLWithPath: request.ipa.storedPath)
        guard FileManager.default.fileExists(atPath: ipaURL.path) else {
            throw AppleIDError.message("The imported IPA is missing from Plug's storage. Import it again.")
        }
        let outDir = request.outputURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: request.outputURL)

        var credential = request.credential
        let profileData: Data
        let identityBuilder: () throws -> SigningIdentity
        let targetBundleID = request.targetBundleID
        let displayName = request.displayName

        if credential.kind == .certificate {
            let aux = credential.id.uuidString
            guard let p12 = SideloadKeychain.get("cred.\(aux).p12"),
                  let passwordData = SideloadKeychain.get("cred.\(aux).password"),
                  let profile = SideloadKeychain.get("cred.\(aux).profile") else {
                throw AppleIDError.message("The certificate data is missing from Keychain. Import the certificate again.")
            }
            let password = String(data: passwordData, encoding: .utf8) ?? ""
            let check = try await Task.detached(priority: .userInitiated) { () -> (Bool, String?) in
                let decoded = try? RorkSigner.decodeProvisioningProfile(profile)
                let pattern = decoded?.authorizedBundleIdentifier
                if let expiry = decoded?.expirationDate, expiry <= Date() {
                    return (false, "The provisioning profile has expired. Import a fresh profile.")
                }
                if let pattern, !pattern.isEmpty {
                    if pattern == "*" { return (true, nil) }
                    if pattern.hasSuffix(".*") {
                        let prefix = String(pattern.dropLast(1))
                        if targetBundleID.hasPrefix(prefix) { return (true, nil) }
                    } else if pattern == targetBundleID {
                        return (true, nil)
                    }
                    return (false, "This provisioning profile only authorizes \(pattern). Use a wildcard profile for new bundle IDs, or sign with Apple ID mode.")
                }
                return (true, nil)
            }.value
            if !check.0 { throw AppleIDError.message(check.1 ?? "The provisioning profile does not authorize this bundle ID.") }
            profileData = profile
            identityBuilder = { try SigningIdentity(pkcs12Data: p12, password: password) }
        } else {
            guard let session = AppleIDService.shared.savedSession() else {
                throw AppleIDError.message("Sign in with your Apple ID again.")
            }
            guard let udid = AppleIDService.currentUDID() else {
                throw AppleIDError.message("Plug could not read this device's UDID. Create/import an AirLift pairing file or use certificate mode.")
            }
            setProgress("Requesting Apple ID provisioning profile for \(targetBundleID)…")
            credential = try await AppleIDService.shared.ensureCredential(session: session)
            let profile = try await AppleIDService.shared.ensureProfile(
                credential: credential, session: session,
                bundleID: targetBundleID, appName: displayName ?? request.ipa.appName, udid: udid
            )
            profileData = profile
            let aux = credential.id.uuidString
            guard let certDER = SideloadKeychain.get("cred.\(aux).certDER"),
                  let privateKey = SideloadKeychain.get("cred.\(aux).privateKey"),
                  let commonNameData = SideloadKeychain.get("cred.\(aux).commonName"),
                  let commonName = String(data: commonNameData, encoding: .utf8) else {
                throw AppleIDError.message("The Apple ID certificate is missing from Keychain. Sign in and create it again.")
            }
            identityBuilder = {
                let request = try DevelopmentCertificateRequest(commonName: commonName, privateKeyPKCS8: privateKey)
                return try request.makeSigningIdentity(certificateDER: certDER)
            }
        }

        await MainActor.run { self.progress = "Signing \(request.ipa.appName) with \(credential.name)…" }

        let injections: [BundleDylibInjection] = request.injectDylibs
            ? DylibTweakStore.shared.injectionURLs.map { BundleDylibInjection(sourceURL: $0) }
            : []
        do {
            let outputURL = request.outputURL
            try await Task.detached(priority: .userInitiated) {
                let identity = try identityBuilder()
                let options = AppSigningOptions(
                    bundleIdentifier: targetBundleID,
                    rootProvisioningProfile: profileData,
                    displayName: displayName,
                    removeExtensions: request.removeExtensions,
                    removeWatchApps: request.removeWatchApps,
                    dylibInjections: injections
                )
                _ = try RorkSigner.signIPA(
                    at: ipaURL, outputURL: outputURL, identity: identity,
                    options: options, archiveCompressionMode: .deflated
                )
            }.value
            guard FileManager.default.fileExists(atPath: request.outputURL.path) else {
                throw AppleIDError.message("Signing finished but no signed IPA was written.")
            }
            return request.outputURL
        } catch {
            throw AppleIDError.message("Signing failed: \(error.localizedDescription)")
        }
    }

    // MARK: Launch

    @discardableResult
    static func launchApp(bundleID: String, urlScheme: String?) -> Bool {
        if let cls: AnyClass = NSClassFromString("LSApplicationWorkspace") {
            let defaultSelector = NSSelectorFromString("defaultWorkspace")
            if let method = class_getClassMethod(cls, defaultSelector) {
                typealias DefaultWorkspaceIMP = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
                let imp = unsafeBitCast(method_getImplementation(method), to: DefaultWorkspaceIMP.self)
                if let workspace = imp(cls as AnyObject, defaultSelector)?.takeUnretainedValue() as? NSObject {
                    let openSelector = NSSelectorFromString("openApplicationWithBundleID:")
                    if workspace.responds(to: openSelector) {
                        _ = workspace.perform(openSelector, with: bundleID)
                        return true
                    }
                }
            }
        }
        if let scheme = urlScheme, !scheme.isEmpty, let url = URL(string: "\(scheme)://") {
            UIApplication.shared.open(url)
            return true
        }
        return false
    }
}
