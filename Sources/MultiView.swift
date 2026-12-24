// Multi: LiveContainer-style multi-instance manager (hard limit 10 apps).
// Each slot is signed with a unique bundle ID and installed natively by iOS,
// giving every clone its own app + data container side by side.
import SwiftUI
import UIKit

struct MultiView: View {
    @ObservedObject private var store = SideloadStore.shared
    @ObservedObject private var manager = SideloadManager.shared
    @ObservedObject private var ota = OTAInstaller.shared
    @State private var showAdd = false
    @State private var selectedSlot: MultiSlot?

    private var slotLimitReached: Bool { !store.canAddSlot }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Plug.accent)
                        .frame(width: 40, height: 40)
                        .background(Plug.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Multi Mode").font(.headline)
                        Text("LiveContainer-style app slots · native separate containers")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(store.slots.count) / \(SideloadStore.maxMultiApps)")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(slotLimitReached ? Plug.orange : Plug.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background((slotLimitReached ? Plug.orange : Plug.accent).opacity(0.14), in: Capsule())
                }
                .padding(.vertical, 2)
            } header: {
                Text("Multi")
            } footer: {
                Text("Multi keeps up to 10 apps ready to sign and launch side by side. Each slot gets a unique bundle ID and its own data container, so the same IPA can run as multiple independent apps.")
            }

            Section {
                if store.slots.isEmpty {
                    Text("No Multi slots yet. Import an IPA in Sideload, then add it here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(store.slots) { slot in
                    Button {
                        selectedSlot = slot
                    } label: {
                        HStack(spacing: 12) {
                            LocalIconView(path: slot.iconPath, size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(slot.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(slot.bundleID)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(slot.installed ? Plug.green : (slot.signedIPAPath != nil ? Plug.accent : Color.secondary))
                                        .frame(width: 6, height: 6)
                                    Text(slot.statusText)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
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
                            store.removeSlot(slot)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
                Button {
                    showAdd = true
                } label: {
                    Label(slotLimitReached ? "Limit reached (10 apps)" : "Add App to Multi", systemImage: "plus.circle.fill")
                }
                .disabled(slotLimitReached)
            } header: {
                Text("Apps")
            } footer: {
                if slotLimitReached {
                    Text("Multi is limited to 10 apps. Delete a slot before adding another.")
                } else {
                    Text("Tap a slot to sign, install, launch or manage it. The 10-app limit is enforced in Plug's store.")
                }
            }

            if ota.active {
                Section {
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
                } header: {
                    Text("Installer")
                }
            }

            Section {
                LabeledContent("Signing engine", value: "RorkSign · on-device")
                LabeledContent("Credential", value: store.selectedCredential?.name ?? "None")
                LabeledContent("Storage", value: multiStorageText)
            } header: {
                Text("Details")
            } footer: {
                Text("Multi slots are removed automatically when you delete them here; signed copies live under Documents/Plug/Multi. Free Apple ID accounts limit App IDs per week, and each clone needs its own App ID/profile.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Multi")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                MultiAddView()
                    .environmentObject(store)
                    .environmentObject(manager)
            }
        }
        .sheet(item: $selectedSlot) { slot in
            NavigationStack {
                MultiSlotDetailView(slotID: slot.id)
                    .environmentObject(store)
                    .environmentObject(manager)
                    .environmentObject(ota)
            }
        }
    }

    private var multiStorageText: String {
        var total: Int64 = 0
        for slot in store.slots {
            if let path = slot.signedIPAPath,
               let attrs = try? FileManager.default.attributesOfItem(atPath: path),
               let size = (attrs[.size] as? NSNumber)?.int64Value {
                total += size
            }
        }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }
}

struct MultiAddView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SideloadStore
    @EnvironmentObject private var manager: SideloadManager
    @State private var ipaID: UUID?
    @State private var credentialID: UUID?
    @State private var displayName = ""
    @State private var bundleID = ""
    @State private var removeExtensions = true
    @State private var removeWatchApps = false
    @State private var errorText: String?

    private var selectedIPA: SideloadIPA? {
        guard let ipaID else { return store.ipas.first }
        return store.ipa(ipaID) ?? store.ipas.first
    }

    var body: some View {
        List {
            Section {
                if store.ipas.isEmpty {
                    Text("No IPAs imported. Close Multi, open Sideload, and import an IPA first.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("IPA", selection: $ipaID) {
                        ForEach(store.ipas) { ipa in
                            Text("\(ipa.appName) · \(ipa.bundleID)").tag(Optional(ipa.id))
                        }
                    }
                    if let ipa = selectedIPA {
                        HStack(spacing: 12) {
                            LocalIconView(path: ipa.iconPath, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ipa.appName).font(.subheadline.weight(.semibold))
                                Text("v\(ipa.version) · \(ipa.bundleID)")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            } header: {
                Text("App Source")
            }

            Section {
                if store.credentials.isEmpty {
                    Text("No signing credential yet. Add a certificate or sign in with Apple ID in Sideload first.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Sign with", selection: $credentialID) {
                        ForEach(store.credentials) { credential in
                            Text("\(credential.name) · \(credential.kind.label)").tag(Optional(credential.id))
                        }
                    }
                }
            } header: {
                Text("Credential")
            }

            Section {
                TextField("Display name", text: $displayName)
                TextField("Bundle ID", text: $bundleID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
                Toggle("Remove app extensions", isOn: $removeExtensions)
                Toggle("Remove Watch app", isOn: $removeWatchApps)
            } header: {
                Text("Slot Identity")
            } footer: {
                Text("The bundle ID must be unique. Apple ID mode creates an App ID + profile for it; certificate mode needs a wildcard profile. Free Apple ID accounts have limited App IDs per week.")
            }

            if let errorText {
                Section {
                    Text(errorText).font(.footnote).foregroundStyle(Plug.red)
                }
            }

            Section {
                Button {
                    addSlot()
                } label: {
                    Label("Add to Multi", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!store.canAddSlot || selectedIPA == nil || credentialID == nil || displayName.trimmingCharacters(in: .whitespaces).isEmpty || bundleID.trimmingCharacters(in: .whitespaces).isEmpty)
            } footer: {
                Text("\(store.slots.count) of \(SideloadStore.maxMultiApps) slots used. Tap the new slot to sign and install it.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Add to Multi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .onAppear {
            if ipaID == nil {
                ipaID = store.ipas.first?.id
                credentialID = store.selectedCredential?.id ?? store.credentials.first?.id
                syncDefaults()
            }
        }
        .onChange(of: ipaID) { _, _ in syncDefaults() }
    }

    private func syncDefaults() {
        guard let ipa = selectedIPA else { return }
        let nextName = store.nextMultiName(from: ipa.appName)
        displayName = nextName
        bundleID = store.nextMultiBundleID(from: ipa.bundleID)
        if credentialID == nil {
            credentialID = store.selectedCredential?.id ?? store.credentials.first?.id
        }
    }

    private func addSlot() {
        guard let ipa = selectedIPA else { return }
        guard store.canAddSlot else {
            errorText = "Multi is limited to \(SideloadStore.maxMultiApps) apps."
            return
        }
        let cleanBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBundle.isEmpty, !cleanName.isEmpty else {
            errorText = "Enter a display name and bundle ID."
            return
        }
        if store.slots.contains(where: { $0.bundleID == cleanBundle }) {
            errorText = "Another Multi slot already uses \(cleanBundle). Choose a different bundle ID."
            return
        }
        let slot = MultiSlot(
            id: UUID(), ipaID: ipa.id, appName: ipa.appName,
            originalBundleID: ipa.bundleID, bundleID: cleanBundle,
            displayName: cleanName, credentialID: credentialID,
            signedIPAPath: nil, signedAt: nil, installed: false, installedAt: nil,
            iconPath: ipa.iconPath, urlScheme: ipa.urlScheme, createdAt: Date()
        )
        do {
            try store.addSlot(slot)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

struct MultiSlotDetailView: View {
    let slotID: UUID
    @EnvironmentObject private var store: SideloadStore
    @EnvironmentObject private var manager: SideloadManager
    @EnvironmentObject private var ota: OTAInstaller
    @ObservedObject private var dylibStore = DylibTweakStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var credentialID: UUID?
    @State private var displayName = ""
    @State private var bundleID = ""
    @State private var removeExtensions = true
    @State private var removeWatchApps = false
    @State private var injectDylibs = true
    @State private var removeWatchAppsInit = false
    @State private var working = false
    @State private var errorText: String?
    @State private var infoText = ""
    @State private var showDeleteConfirm = false

    private var slot: MultiSlot? {
        store.slots.first(where: { $0.id == slotID })
    }

    private var ipa: SideloadIPA? {
        guard let slot else { return nil }
        return store.ipa(slot.ipaID)
    }

    var body: some View {
        List {
            if let slot {
                Section {
                    HStack(spacing: 12) {
                        LocalIconView(path: slot.iconPath, size: 60)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(slot.displayName).font(.headline)
                            Text(slot.originalBundleID)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text(slot.statusText)
                                .font(.caption)
                                .foregroundStyle(slot.installed ? Plug.green : .secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    if store.credentials.isEmpty {
                        Text("Add a credential in Sideload first.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Credential", selection: $credentialID) {
                            ForEach(store.credentials) { credential in
                                Text("\(credential.name) · \(credential.kind.label)").tag(Optional(credential.id))
                            }
                        }
                    }
                    TextField("Display name", text: $displayName)
                    TextField("Bundle ID", text: $bundleID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                    Toggle("Remove app extensions", isOn: $removeExtensions)
                    Toggle("Remove Watch app", isOn: $removeWatchApps)
                    if dylibStore.injectableCount > 0 {
                        Toggle("Inject enabled dylibs (\(dylibStore.injectableCount))", isOn: $injectDylibs)
                    }
                } header: {
                    Text("Slot Identity")
                } footer: {
                    Text("Changes are saved when you sign. Each bundle ID must be unique across all Multi slots.")
                }

                Section {
                    Button {
                        signAndInstall()
                    } label: {
                        HStack(spacing: 8) {
                            if working { ProgressView().tint(.white) }
                            Label(working ? "Signing…" : "Sign & Install Slot", systemImage: "arrow.down.app.fill")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(working || credentialID == nil || bundleID.trimmingCharacters(in: .whitespaces).isEmpty)

                    Button {
                        signOnly()
                    } label: {
                        Label("Sign Only (Save IPA)", systemImage: "signature")
                    }
                    .disabled(working || credentialID == nil || bundleID.trimmingCharacters(in: .whitespaces).isEmpty)

                    if let path = slot.signedIPAPath, FileManager.default.fileExists(atPath: path) {
                        Button {
                            installSigned(at: URL(fileURLWithPath: path), slot: slot)
                        } label: {
                            Label("Install Signed IPA", systemImage: "arrow.down.circle.fill")
                        }
                        .disabled(working || ota.active)
                        Button {
                            PlugSharePresenter.shared.present(fileURL: URL(fileURLWithPath: path))
                        } label: {
                            Label("Share Signed IPA", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button {
                        if SideloadManager.launchApp(bundleID: slot.bundleID, urlScheme: slot.urlScheme) {
                            infoText = "Asked iOS to launch \(slot.displayName)."
                        } else {
                            errorText = "Could not launch \(slot.displayName). Install it first, or open it from the Home Screen."
                        }
                    } label: {
                        Label("Launch App", systemImage: "play.fill")
                    }

                    if working || manager.busy {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(manager.progress.isEmpty ? "Working…" : manager.progress)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !infoText.isEmpty {
                        Text(infoText).font(.footnote).foregroundStyle(.secondary)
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
                    Text("Actions")
                } footer: {
                    Text("Installing needs the local OTA trust profile on first HTTPS use. Tap Install Local OTA Trust Profile in the Sideload screen if iOS rejects the manifest.")
                }

                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete Multi Slot", systemImage: "trash")
                    }
                } footer: {
                    Text("Deleting a slot removes its saved signed IPA. An app already installed on the Home Screen must be removed separately.")
                }
            } else {
                Text("This slot was deleted.")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Multi Slot")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .onAppear {
            guard let slot, !removeWatchAppsInit else { return }
            credentialID = slot.credentialID ?? store.selectedCredential?.id ?? store.credentials.first?.id
            displayName = slot.displayName
            bundleID = slot.bundleID
            removeWatchAppsInit = true
        }
        .confirmationDialog("Delete \(slot?.displayName ?? "slot") from Multi?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete Slot", role: .destructive) {
                if let slot { store.removeSlot(slot) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func persistSlot(_ slot: inout MultiSlot) throws {
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanBundle.isEmpty else {
            throw AppleIDError.message("Enter a display name and bundle ID.")
        }
        if store.slots.contains(where: { $0.id != slot.id && $0.bundleID == cleanBundle }) {
            throw AppleIDError.message("Another Multi slot already uses \(cleanBundle). Choose a different bundle ID.")
        }
        slot.displayName = cleanName
        slot.bundleID = cleanBundle
        slot.credentialID = credentialID
        store.updateSlot(slot)
    }

    private func signAndInstall() {
        errorText = nil
        infoText = ""
        guard var slot, let ipa = ipa else {
            errorText = "The original IPA for this slot is missing. Delete the slot and add it again."
            return
        }
        guard let credential = store.credential(credentialID) ?? store.selectedCredential else {
            errorText = "Choose a signing credential."
            return
        }
        do {
            try persistSlot(&slot)
        } catch {
            errorText = error.localizedDescription
            return
        }
        working = true
        let output = SideloadStore.multiSignedDir.appendingPathComponent("\(slot.id.uuidString).ipa")
        let request = SideloadManager.SignRequest(
            ipa: ipa, credential: credential, targetBundleID: bundleID,
            displayName: displayName, removeExtensions: removeExtensions,
            removeWatchApps: removeWatchApps, injectDylibs: injectDylibs, outputURL: output
        )
        Task {
            do {
                let signed = try await manager.sign(request)
                await MainActor.run {
                    working = false
                    var updated = slot
                    updated.signedIPAPath = signed.path
                    updated.signedAt = Date()
                    updated.installed = false
                    updated.credentialID = credential.id
                    store.updateSlot(updated)
                    installSigned(at: signed, slot: updated)
                }
            } catch {
                await MainActor.run {
                    working = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func signOnly() {
        errorText = nil
        infoText = ""
        guard var slot, let ipa = ipa else {
            errorText = "The original IPA for this slot is missing. Delete the slot and add it again."
            return
        }
        guard let credential = store.credential(credentialID) ?? store.selectedCredential else {
            errorText = "Choose a signing credential."
            return
        }
        do {
            try persistSlot(&slot)
        } catch {
            errorText = error.localizedDescription
            return
        }
        working = true
        let output = SideloadStore.multiSignedDir.appendingPathComponent("\(slot.id.uuidString).ipa")
        let request = SideloadManager.SignRequest(
            ipa: ipa, credential: credential, targetBundleID: bundleID,
            displayName: displayName, removeExtensions: removeExtensions,
            removeWatchApps: removeWatchApps, injectDylibs: injectDylibs, outputURL: output
        )
        Task {
            do {
                let signed = try await manager.sign(request)
                await MainActor.run {
                    working = false
                    var updated = slot
                    updated.signedIPAPath = signed.path
                    updated.signedAt = Date()
                    updated.installed = false
                    updated.credentialID = credential.id
                    store.updateSlot(updated)
                    infoText = "Signed IPA saved. Tap Install Signed IPA or Share Signed IPA."
                }
            } catch {
                await MainActor.run {
                    working = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func installSigned(at url: URL, slot: MultiSlot) {
        errorText = nil
        guard FileManager.default.fileExists(atPath: url.path) else {
            errorText = "The signed IPA is missing. Sign the slot again."
            return
        }
        let defaults = UserDefaults.standard
        let useHTTPS = defaults.object(forKey: "plug.sideload.https") == nil ? true : defaults.bool(forKey: "plug.sideload.https")
        let iconData = slot.iconPath.flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
        ota.useHTTPS = useHTTPS
        ota.start(
            signedIPA: url, appName: slot.displayName, bundleID: slot.bundleID,
            version: ipa?.version ?? "1.0", iconData: iconData, useHTTPS: useHTTPS
        )
        var updated = slot
        updated.signedIPAPath = url.path
        updated.installed = true
        updated.installedAt = Date()
        store.updateSlot(updated)
        infoText = "Install server started. Tap Install in the iOS prompt."
    }
}
