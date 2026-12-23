import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PasscodeThemeView: View {
    @EnvironmentObject private var app: PlugModel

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

    private var canApply: Bool {
        digits.count == 10 && snapshot?.canApply == true && !checking && !busy
    }

    var body: some View {
        List {
            systemSection
            importSection
            if !digits.isEmpty { previewSection }
            actionSection
            if !logLines.isEmpty { logSection }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Passcode Theme")
        .navigationBarTitleDisplayMode(.inline)
        .task { refreshKeypad() }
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
            }
        } header: {
            Text("Preview")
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
        Task.detached(priority: .userInitiated) {
            let result: Result<[Data], Error> = {
                do {
                    let bytes = try ThemeImages.readArchive(from: url)
                    return .success(try ThemeImages.digits(in: bytes))
                } catch {
                    return .failure(error)
                }
            }()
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
