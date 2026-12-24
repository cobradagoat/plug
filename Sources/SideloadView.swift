// Sideload tool: Apple ID or certificate signing + local OTA install.
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LocalIconView: View {
    let path: String?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let path, let image = UIImage(contentsOfFile: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .tertiarySystemFill))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
    }
}

struct SideloadView: View {
    @ObservedObject private var store = SideloadStore.shared
    @ObservedObject private var manager = SideloadManager.shared
    @ObservedObject private var ota = OTAInstaller.shared
    @StateObject private var apple = AppleIDViewModel()
    @AppStorage("plug.sideload.mode") private var mode = "certificate"
    @AppStorage("plug.sideload.https") private var useHTTPS = true
    @State private var showCertImport = false
    @State private var selectedIPA: SideloadIPA?
    @State private var importError: String?
    @State private var importing = false

    private var certificateCredentials: [SideloadCredential] {
        store.credentials.filter { $0.kind == .certificate }
    }

    private var appleCredentials: [SideloadCredential] {
        store.credentials.filter { $0.kind == .appleID }
    }

    var body: some View {
        List {
            modeSection
            if mode == "certificate" {
                certificateSection
            } else {
                appleIDSection
            }
            ipasSection
            installSection
            aboutSection
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Sideload")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCertImport) {
            NavigationStack {
                CertificateImportView()
                    .environmentObject(store)
                    .environmentObject(manager)
            }
        }
        .sheet(item: $selectedIPA) { ipa in
            NavigationStack {
                SideloadIPADetailView(ipa: ipa, useHTTPS: useHTTPS)
                    .environmentObject(store)
                    .environmentObject(manager)
                    .environmentObject(ota)
            }
            .environmentObject(apple)
        }
        .onAppear {
            apple.refresh()
            ota.useHTTPS = useHTTPS
        }
        .onChange(of: apple.session) { _, _ in
            apple.refresh()
        }
    }

    // MARK: Mode

    private var modeSection: some View {
        Section {
            Picker("Signing method", selection: $mode) {
                Label("Certificate", systemImage: "checkmark.seal.fill").tag("certificate")
                Label("Apple ID", systemImage: "person.crop.circle.fill").tag("appleid")
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Method")
        } footer: {
            Text("Certificate mode uses your own .p12 + .mobileprovision. Apple ID mode signs in directly, creates a development certificate, registers this device and requests a 7-day profile for each app.")
        }
    }

    // MARK: Certificate

    private var certificateSection: some View {
        Section {
            if certificateCredentials.isEmpty {
                Text("No certificates imported yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(certificateCredentials) { credential in
                credentialRow(credential)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.removeCredential(credential)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }
            Button {
                showCertImport = true
            } label: {
                Label("Import Certificate (.p12 + .mobileprovision)", systemImage: "plus.circle.fill")
            }
        } header: {
            Text("Signing Certificate")
        } footer: {
            Text("The p12, password and profile are stored in the iOS Keychain. Wildcard profiles can sign cloned bundle IDs for Multi; explicit profiles can only sign the App ID they name.")
        }
    }

    private func credentialRow(_ credential: SideloadCredential) -> some View {
        Button {
            store.selectCredential(credential.id)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: store.selectedCredentialID == credential.id ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(store.selectedCredentialID == credential.id ? Plug.accent : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(credential.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(credential.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let expiry = credential.profileExpiry {
                        Text("Profile expires \(expiry.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2)
                            .foregroundStyle(expiry <= Date() ? Plug.red : .secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Apple ID

    private var appleIDSection: some View {
        Section {
            if let session = apple.session {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.crop.circle.fill")
                            .foregroundStyle(Plug.accent)
                        Text(session.personName.isEmpty ? session.appleID : session.personName)
                            .font(.subheadline.weight(.semibold))
                        if session.isFreeTeam {
                            PlugChip(text: "FREE", color: Plug.orange)
                        }
                    }
                    Text(session.appleID)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Team \(session.teamName.isEmpty ? session.teamID : session.teamName) · \(session.teamID)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let credential = appleCredentials.first(where: { $0.appleID == session.appleID }) {
                        Text("Certificate: \(credential.name)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let expiry = credential.certificateExpiry {
                            Text("Certificate expires \(expiry.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption2)
                                .foregroundStyle(expiry <= Date() ? Plug.red : .secondary)
                        }
                    }
                }
                .padding(.vertical, 2)

                Button {
                    apple.prepareCredential()
                } label: {
                    Label(apple.busy ? "Creating certificate…" : "Create / Refresh Development Certificate", systemImage: "checkmark.seal")
                }
                .disabled(apple.busy)

                Button(role: .destructive) {
                    apple.signOut()
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } else {
                TextField("Apple ID", text: $apple.appleID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                SecureField("Password", text: $apple.password)
                    .textContentType(.password)
                TextField("Anisette server", text: $apple.anisetteServer)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.footnote.monospaced())

                if let method = apple.twoFactorMethod {
                    Text(method == "sms" ? "Apple sent a code by SMS. Enter it below." : "Approve the sign-in on your trusted device, then enter the code shown there.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    TextField("2FA verification code", text: $apple.code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                    Button {
                        apple.verify()
                    } label: {
                        Label(apple.busy ? "Verifying…" : "Verify Code", systemImage: "number.circle.fill")
                    }
                    .disabled(apple.busy || apple.code.trimmingCharacters(in: .whitespaces).isEmpty)
                } else {
                    Button {
                        apple.signIn()
                    } label: {
                        Label(apple.busy ? "Signing in…" : "Sign In with Apple ID", systemImage: "person.crop.circle.badge.checkmark")
                    }
                    .disabled(apple.busy || apple.appleID.trimmingCharacters(in: .whitespaces).isEmpty || apple.password.isEmpty)
                }

                if apple.busy { ProgressView() }
                if !apple.message.isEmpty {
                    Text(apple.message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let error = apple.error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Plug.red)
                }
            }
        } header: {
            Text("Apple ID Account")
        } footer: {
            Text("Your password is kept in memory only for the sign-in request and used to answer the 2FA challenge; it is never saved. The account token and development certificate are stored in the Keychain. Apple ID mode relies on a public anisette server.")
        }
    }

    // MARK: IPAs

    private var ipasSection: some View {
        Section {
            if store.ipas.isEmpty {
                Text("No IPAs imported. Import an unsigned .ipa to sign it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.ipas) { ipa in
                Button {
                    selectedIPA = ipa
                } label: {
                    HStack(spacing: 12) {
                        LocalIconView(path: ipa.iconPath, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ipa.appName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(ipa.bundleID)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("v\(ipa.version) · \(ipa.displaySize)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        store.removeIPA(ipa)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            Button {
                chooseIPA()
            } label: {
                Label(importing ? "Importing IPA…" : "Import IPA", systemImage: "square.and.arrow.down.fill")
            }
            .disabled(importing)
            if let importError {
                Text(importError)
                    .font(.footnote)
                    .foregroundStyle(Plug.red)
            }
        } header: {
            Text("Imported IPAs")
        } footer: {
            Text("Plug reads the app name, bundle ID, version and icon from the IPA. Everything stays on this device under Documents/Plug/Sideload.")
        }
    }

    private func chooseIPA() {
        importError = nil
        let type = UTType(filenameExtension: "ipa") ?? .data
        let ok = PlugDocumentPicker.shared.present(contentTypes: [type, .data], allowsMultiple: false) { urls in
            guard let url = urls.first else { return }
            importing = true
            Task {
                do {
                    let ipa = try await store.importIPA(from: url)
                    await MainActor.run {
                        importing = false
                        selectedIPA = ipa
                    }
                } catch {
                    await MainActor.run {
                        importing = false
                        importError = error.localizedDescription
                    }
                }
            }
        }
        if !ok { importError = "Could not open the document picker." }
    }

    // MARK: Install server

    private var installSection: some View {
        Section {
            Toggle("Use HTTPS for local OTA", isOn: $useHTTPS)
                .onChange(of: useHTTPS) { _, newValue in ota.useHTTPS = newValue }
            if ota.helperRunning {
                Button {
                    ota.installTrustProfile()
                } label: {
                    Label("Install Local OTA Trust Profile", systemImage: "checkmark.shield.fill")
                }
            }
            if ota.active {
                HStack(alignment: .top, spacing: 10) {
                    ProgressView()
                    Text(ota.status.isEmpty ? "Waiting for iOS to install…" : ota.status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(role: .destructive) {
                    ota.stop()
                } label: {
                    Label("Stop Install Server", systemImage: "stop.circle.fill")
                }
            } else if let error = ota.lastError {
                Text(error).font(.footnote).foregroundStyle(Plug.red)
            }
        } header: {
            Text("Install Server")
        } footer: {
            Text("HTTPS installation needs a one-time CA trust profile: tap Install Local OTA Trust Profile, install it in Settings, then enable “Plug Local OTA CA” under Settings › General › About › Certificate Trust Settings. HTTP can work without the profile but is less reliable on newer iOS.")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Multi slots", value: "\(store.slots.count) / \(SideloadStore.maxMultiApps)")
            LabeledContent("App Group") {
                Text("group.com.c0br4.plug").font(.caption.monospaced())
            }
        } header: {
            Text("Storage")
        } footer: {
            Text("Signing uses RorkSign (Apache-2.0) entirely on-device. Free Apple ID accounts typically limit active App IDs and certificates and their profiles expire after 7 days; certificate mode expires according to your profile. Sideloaded apps are installed by iOS itself via itms-services and remain separate app containers.")
        }
    }
}

// MARK: - Apple ID view model

@MainActor
final class AppleIDViewModel: ObservableObject {
    @Published var appleID = ""
    @Published var password = ""
    @Published var anisetteServer = AppleIDService.defaultAnisetteServer
    @Published var session: AppleIDSession? = AppleIDService.shared.savedSession()
    @Published var twoFactorMethod: String?
    @Published var code = ""
    @Published var busy = false
    @Published var message = ""
    @Published var error: String?

    func refresh() {
        if session == nil { session = AppleIDService.shared.savedSession() }
        if let session {
            appleID = session.appleID
        }
    }

    func signIn() {
        guard !busy else { return }
        busy = true
        error = nil
        message = "Contacting Apple ID…"
        let id = appleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let pwd = password
        let server = anisetteServer
        Task {
            do {
                let outcome = try await AppleIDService.shared.signIn(appleID: id, password: pwd, anisetteServer: server)
                switch outcome {
                case .signedIn(let newSession):
                    self.session = newSession
                    self.password = ""
                    self.twoFactorMethod = nil
                    self.code = ""
                    self.message = "Signed in. Creating development certificate…"
                    self.busy = false
                    self.prepareCredential()
                case .twoFactorRequired(let method):
                    self.twoFactorMethod = method
                    self.message = method == "sms" ? "Enter the SMS verification code." : "Approve the prompt on your trusted device and enter the code."
                    self.busy = false
                }
            } catch {
                self.error = error.localizedDescription
                self.message = ""
                self.busy = false
            }
        }
    }

    func verify() {
        guard !busy else { return }
        busy = true
        error = nil
        message = "Verifying code…"
        let value = code
        Task {
            do {
                let outcome = try await AppleIDService.shared.verifyTwoFactor(code: value)
                switch outcome {
                case .signedIn(let newSession):
                    self.session = newSession
                    self.password = ""
                    self.twoFactorMethod = nil
                    self.code = ""
                    self.message = "Verified. Creating development certificate…"
                    self.busy = false
                    self.prepareCredential()
                case .twoFactorRequired(let method):
                    self.twoFactorMethod = method
                    self.message = "Apple requested another verification step."
                    self.busy = false
                }
            } catch {
                self.error = error.localizedDescription
                self.message = ""
                self.busy = false
            }
        }
    }

    func prepareCredential() {
        guard let session else { return }
        busy = true
        error = nil
        message = "Creating or refreshing development certificate…"
        Task {
            do {
                let credential = try await AppleIDService.shared.ensureCredential(session: session)
                self.message = "Certificate ready for \(credential.teamID)."
                self.busy = false
            } catch {
                self.error = error.localizedDescription
                self.message = ""
                self.busy = false
            }
        }
    }

    func signOut() {
        AppleIDService.shared.signOut()
        session = nil
        password = ""
        twoFactorMethod = nil
        code = ""
        message = "Signed out."
        error = nil
    }
}

// MARK: - Certificate import

struct CertificateImportView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SideloadStore
    @EnvironmentObject private var manager: SideloadManager
    @State private var p12URL: URL?
    @State private var profileURL: URL?
    @State private var password = ""
    @State private var errorText: String?
    @State private var working = false

    var body: some View {
        List {
            Section {
                Button {
                    pick(ext: "p12") { p12URL = $0 }
                } label: {
                    HStack {
                        Label("Certificate (.p12 / .pfx)", systemImage: "key.fill")
                        Spacer()
                        Text(p12URL?.lastPathComponent ?? "Choose")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Button {
                    pick(ext: "mobileprovision") { profileURL = $0 }
                } label: {
                    HStack {
                        Label("Provisioning Profile", systemImage: "doc.badge.gearshape")
                        Spacer()
                        Text(profileURL?.lastPathComponent ?? "Choose")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                SecureField("p12 password", text: $password)
                    .textContentType(.password)
            } header: {
                Text("Certificate Files")
            } footer: {
                Text("Pick the .p12 export from Keychain Access (or your signing service) and the matching .mobileprovision profile. Both stay on-device in the Keychain.")
            }

            if let errorText {
                Section {
                    Text(errorText).font(.footnote).foregroundStyle(Plug.red)
                }
            }

            Section {
                Button {
                    importCertificate()
                } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView() }
                        Text(working ? "Validating…" : "Import Certificate")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(working || p12URL == nil || profileURL == nil)
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Import Certificate")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    private func pick(ext: String, completion: @escaping (URL) -> Void) {
        let type = UTType(filenameExtension: ext) ?? .data
        _ = PlugDocumentPicker.shared.present(contentTypes: [type, .data], allowsMultiple: false) { urls in
            if let first = urls.first { completion(first) }
        }
    }

    private func importCertificate() {
        guard let p12URL, let profileURL else { return }
        working = true
        errorText = nil
        Task {
            do {
                _ = try await manager.importCertificate(p12URL: p12URL, profileURL: profileURL, password: password)
                working = false
                dismiss()
            } catch {
                working = false
                errorText = error.localizedDescription
            }
        }
    }
}

// MARK: - IPA detail / sign & install

struct SideloadIPADetailView: View {
    let ipa: SideloadIPA
    var useHTTPS: Bool
    @EnvironmentObject private var store: SideloadStore
    @EnvironmentObject private var manager: SideloadManager
    @EnvironmentObject private var ota: OTAInstaller
    @ObservedObject private var dylibStore = DylibTweakStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var credentialID: UUID?
    @State private var targetBundleID: String
    @State private var displayName: String
    @State private var removeExtensions = false
    @State private var removeWatchApps = false
    @State private var injectDylibs = true
    @State private var signedURL: URL?
    @State private var errorText: String?
    @State private var working = false

    init(ipa: SideloadIPA, useHTTPS: Bool) {
        self.ipa = ipa
        self.useHTTPS = useHTTPS
        _targetBundleID = State(initialValue: ipa.bundleID)
        _displayName = State(initialValue: ipa.appName)
    }

    private var selectedCredential: SideloadCredential? {
        if let credentialID, let found = store.credentials.first(where: { $0.id == credentialID }) { return found }
        return store.selectedCredential
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    LocalIconView(path: ipa.iconPath, size: 60)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ipa.appName).font(.headline)
                        Text(ipa.bundleID).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        Text("v\(ipa.version) · \(ipa.displaySize)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }

            Section {
                if store.credentials.isEmpty {
                    Text("Add a certificate or sign in with Apple ID in the Sideload screen first.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Credential", selection: $credentialID) {
                        ForEach(store.credentials) { credential in
                            Text("\(credential.name) · \(credential.kind.label)").tag(Optional(credential.id))
                        }
                    }
                    .onAppear {
                        if credentialID == nil { credentialID = store.selectedCredential?.id ?? store.credentials.first?.id }
                    }
                }
                TextField("Bundle ID", text: $targetBundleID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
                TextField("Display name", text: $displayName)
                Toggle("Remove app extensions", isOn: $removeExtensions)
                Toggle("Remove Watch app", isOn: $removeWatchApps)
                if dylibStore.injectableCount > 0 {
                    Toggle("Inject enabled dylibs (\(dylibStore.injectableCount))", isOn: $injectDylibs)
                }
                if let credential = selectedCredential, !credential.authorizes(bundleID: targetBundleID) && credential.kind == .certificate {
                    Text("This certificate's profile does not authorize \(targetBundleID). Use a wildcard profile or Apple ID mode.")
                        .font(.caption)
                        .foregroundStyle(Plug.red)
                }
            } header: {
                Text("Signing Options")
            } footer: {
                Text("Changing the bundle ID creates a separate app and data container. Apple ID mode requests a new App ID and profile for that identifier; certificate mode requires a wildcard profile.")
            }

            Section {
                Button {
                    sign(install: true)
                } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(.white) }
                        Label(working ? "Signing…" : "Sign & Install", systemImage: "arrow.down.app.fill")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(working || selectedCredential == nil || targetBundleID.trimmingCharacters(in: .whitespaces).isEmpty)

                Button {
                    sign(install: false)
                } label: {
                    Label("Sign & Export IPA", systemImage: "square.and.arrow.up")
                }
                .disabled(working || selectedCredential == nil || targetBundleID.trimmingCharacters(in: .whitespaces).isEmpty)

                if let signedURL {
                    Button {
                        PlugSharePresenter.shared.present(fileURL: signedURL)
                    } label: {
                        Label("Share Signed IPA", systemImage: "shareplay")
                    }
                }
                if working || manager.busy {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(manager.progress.isEmpty ? "Working…" : manager.progress)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if let errorText {
                    Text(errorText).font(.footnote).foregroundStyle(Plug.red)
                }
                if ota.active {
                    HStack(alignment: .top, spacing: 10) {
                        ProgressView()
                        Text(ota.status.isEmpty ? "Waiting for iOS to install…" : ota.status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(role: .destructive) {
                        ota.stop()
                    } label: {
                        Label("Stop Install Server", systemImage: "stop.circle.fill")
                    }
                }
            } header: {
                Text("Sign & Install")
            } footer: {
                Text("Install uses a local itms-services server. If this is your first HTTPS install, close this sheet and tap Install Local OTA Trust Profile in the Sideload screen.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle(ipa.appName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
    }

    private func sign(install: Bool) {
        guard let credential = selectedCredential else { return }
        errorText = nil
        working = true
        let cleanBundle = targetBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let output = SideloadStore.signedDir.appendingPathComponent("\(ipa.id.uuidString)-\(cleanBundle.replacingOccurrences(of: "/", with: "_")).ipa")
        let request = SideloadManager.SignRequest(
            ipa: ipa, credential: credential, targetBundleID: cleanBundle,
            displayName: cleanName.isEmpty ? nil : cleanName,
            removeExtensions: removeExtensions, removeWatchApps: removeWatchApps,
            injectDylibs: injectDylibs, outputURL: output
        )
        Task {
            do {
                let signed = try await manager.sign(request)
                await MainActor.run {
                    signedURL = signed
                    working = false
                    if install {
                        let iconData = ipa.iconPath.flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
                        ota.useHTTPS = useHTTPS
                        ota.start(
                            signedIPA: signed,
                            appName: cleanName.isEmpty ? ipa.appName : cleanName,
                            bundleID: cleanBundle,
                            version: ipa.version,
                            iconData: iconData,
                            useHTTPS: useHTTPS
                        )
                    }
                }
            } catch {
                await MainActor.run {
                    working = false
                    errorText = error.localizedDescription
                }
            }
        }
    }
}
