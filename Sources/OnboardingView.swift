import SwiftUI

struct OnboardingView: View {
    let onDone: () -> Void
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image("PlugMark")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 58, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Welcome to Plug").font(.title3.weight(.bold))
                            Text(IOSRuntime.version.displayVersionWithBuild)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Quick checklist") {
                    checkRow("1. Enable the escape lease", detail: model.escapeActive ? "Escape is active." : "Open Escape or tap below to run Auto.", icon: "lock.open.fill")
                    checkRow("2. Pick a theme", detail: "Icons, passcode keypad, live wallpapers or a Theme Pack.", icon: "app.badge.fill")
                    checkRow("3. Add the Welcome widget", detail: "Choose a wallpaper photo and name in Welcome Widget.", icon: "rectangle.3.group.fill")
                    checkRow("4. Know Panic Restore", detail: "Home → Panic Restore rolls back system tweaks and resprings.", icon: "exclamationmark.triangle.fill")
                }

                Section {
                    Button {
                        model.openEscape(model.preferredEscape)
                    } label: {
                        Label(model.escapeActive ? "Escape active" : "Open Escape", systemImage: "lock.open.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.escapeBusy)

                    Button {
                        openTool(.welcomeWidget)
                    } label: {
                        Label("Set Up Welcome Widget", systemImage: "rectangle.3.group.fill")
                    }

                    Button {
                        openTool(.iconThemer)
                    } label: {
                        Label("Open Icon Themer", systemImage: "app.badge.fill")
                    }
                }

                Section {
                    Button {
                        onDone()
                    } label: {
                        Text("Continue to Plug")
                            .frame(maxWidth: .infinity)
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func openTool(_ tool: PlugTool) {
        onDone()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            model.routeTool = tool
        }
    }

    private func checkRow(_ title: String, detail: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            PlugIconTile(icon: icon, tint: Plug.accent, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
