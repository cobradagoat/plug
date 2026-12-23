import SwiftUI

private enum CustomValueKind: String, CaseIterable, Identifiable {
    case boolean = "Boolean"
    case integer = "Integer"
    case real = "Real"
    case string = "String"

    var id: String { rawValue }
}

struct CustomKeysView: View {
    @EnvironmentObject private var model: PlugModel

    @State private var prefDomain = 0
    @State private var prefKey = ""
    @State private var prefKind: CustomValueKind = .boolean
    @State private var prefBool = true
    @State private var prefText = ""
    @State private var prefRespring = false
    @State private var prefError: String?

    @State private var gestaltKey = ""
    @State private var gestaltKind: CustomValueKind = .boolean
    @State private var gestaltBool = true
    @State private var gestaltText = ""
    @State private var gestaltRespring = true
    @State private var gestaltError: String?

    var body: some View {
        List {
            preferenceSection
            gestaltSection
            statusSection
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Custom Keys")
    }

    // MARK: - SpringBoard / GlobalPreferences

    private var preferenceSection: some View {
        Section {
            Picker("Domain", selection: $prefDomain) {
                Text("com.apple.springboard").tag(0)
                Text(".GlobalPreferences").tag(1)
            }
            .pickerStyle(.segmented)

            TextField("Key name (e.g. SBShowRSSI)", text: $prefKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())

            Picker("Type", selection: $prefKind) {
                ForEach(CustomValueKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }

            switch prefKind {
            case .boolean:
                Toggle("Value", isOn: $prefBool)
            case .integer, .real, .string:
                TextField(prefKind == .string ? "Value" : "Numeric value", text: $prefText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                    .keyboardType(prefKind == .string ? .default : .numbersAndPunctuation)
            }

            Toggle("Respring after write", isOn: $prefRespring)

            HStack(spacing: 12) {
                Button {
                    applyPreference(remove: false)
                } label: {
                    Label("Set Key", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Plug.accent)
                .disabled(!model.escapeActive || model.busy)

                Button(role: .destructive) {
                    applyPreference(remove: true)
                } label: {
                    Label("Remove", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!model.escapeActive || model.busy)
            }

            if let error = prefError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
            }
        } header: {
            Text("SpringBoard / GlobalPreferences")
        } footer: {
            Text("Writes an arbitrary key through mdc_set_plist_key into the mobile Library preference domain. Use Remove to delete a key. Domain defaults follow the active MDC lease.")
        }
    }

    // MARK: - MobileGestalt

    private var gestaltSection: some View {
        Section {
            TextField("CacheExtra key (e.g. UIParallaxCapability)", text: $gestaltKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())

            Picker("Type", selection: $gestaltKind) {
                ForEach(CustomValueKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }

            switch gestaltKind {
            case .boolean:
                Toggle("Value", isOn: $gestaltBool)
            case .integer, .real, .string:
                TextField(gestaltKind == .string ? "Value" : "Numeric value", text: $gestaltText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                    .keyboardType(gestaltKind == .string ? .default : .numbersAndPunctuation)
            }

            Toggle("Respring after write", isOn: $gestaltRespring)

            HStack(spacing: 12) {
                Button {
                    applyGestalt(remove: false)
                } label: {
                    Label("Set Key", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Plug.accent)
                .disabled(!model.escapeActive || model.busy)

                Button(role: .destructive) {
                    applyGestalt(remove: true)
                } label: {
                    Label("Remove", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!model.escapeActive || model.busy)
            }

            if let error = gestaltError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
            }
        } header: {
            Text("MobileGestalt CacheExtra")
        } footer: {
            Text("Writes or removes any CacheExtra key using the worse_query/hotd0g MobileGestalt grant or MDC fallback. Key names are plain plist keys; common known presets live under MobileGestalt.")
        }
    }

    private var statusSection: some View {
        Section {
            HStack(alignment: .top, spacing: 10) {
                if model.busy { ProgressView().tint(Plug.accent) }
                Text(model.lastMessage)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Status")
        }
    }

    // MARK: - Actions

    private func parsedValue(kind: CustomValueKind, boolValue: Bool, text: String) -> (Any?, String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .boolean:
            return (boolValue, nil)
        case .integer:
            guard let value = Int(trimmed) else { return (nil, "Enter a valid integer.") }
            return (value, nil)
        case .real:
            guard let value = Double(trimmed) else { return (nil, "Enter a valid number.") }
            return (value, nil)
        case .string:
            return (text, nil)
        }
    }

    private func applyPreference(remove: Bool) {
        prefError = nil
        let key = prefKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            prefError = "Enter a preference key name."
            return
        }
        var value: Any?
        if !remove {
            let parsed = parsedValue(kind: prefKind, boolValue: prefBool, text: prefText)
            if let error = parsed.1 {
                prefError = error
                return
            }
            value = parsed.0
        }
        model.applyCustomPreference(key: key, value: value, globalDomain: prefDomain == 1, respring: prefRespring)
    }

    private func applyGestalt(remove: Bool) {
        gestaltError = nil
        let key = gestaltKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            gestaltError = "Enter a MobileGestalt key name."
            return
        }
        var value: Any?
        if !remove {
            let parsed = parsedValue(kind: gestaltKind, boolValue: gestaltBool, text: gestaltText)
            if let error = parsed.1 {
                gestaltError = error
                return
            }
            value = parsed.0
        }
        model.applyCustomGestalt(key: key, value: value, respring: gestaltRespring)
    }
}
