import SwiftUI
import SwiftData
import UserNotifications

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil }) private var clips: [Clip]
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var syncOn = true
    @State private var showCode = false
    @State private var restoreCode = ""
    @State private var showRestore = false
    @State private var confirmWipe = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Settings")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)

                group("Reminders") {
                    row(title: "Notifications", detail: notificationText) {
                        if notificationStatus == .denied {
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                            .buttonStyle(SecondaryButtonStyle(height: 36))
                        } else if notificationStatus == .notDetermined {
                            Button("Turn on") {
                                Task {
                                    _ = await ReminderScheduler.requestAuthorization()
                                    await refreshStatus()
                                }
                            }
                            .buttonStyle(SecondaryButtonStyle(height: 36))
                        }
                    }
                }

                group("Backup") {
                    Toggle(isOn: $syncOn) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Back up clips").font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.text)
                            Text(syncDetail).font(.system(size: 13)).foregroundStyle(Palette.muted)
                        }
                    }
                    .toggleStyle(CopycatToggleStyle())
                    .padding(.horizontal, 14)
                    .frame(minHeight: 64)
                    .onChange(of: syncOn) { _, on in
                        model.sync.isEnabled = on
                        if on { Task { await model.syncNow() } }
                    }
                    divider
                    actionRow("Back up now", symbol: "arrow.clockwise") { Task { await model.syncNow() } }
                        .disabled(!syncOn || model.syncState == .syncing)
                    divider
                    actionRow(showCode ? "Hide recovery code" : "Show recovery code", symbol: "key") {
                        withAnimation { showCode.toggle() }
                    }
                    if showCode {
                        let code = RecoveryCode.make(CredentialStore.load())
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Keep this somewhere safe. Enter it on a new phone, or after reinstalling, to get your clips back.")
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.muted)
                            Text(code)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(Palette.text)
                                .textSelection(.enabled)
                            Button("Copy code") {
                                UIPasteboard.general.string = code
                                model.show(Toast(text: "Copied", style: .copied))
                            }
                            .buttonStyle(SecondaryButtonStyle(height: 36))
                        }
                        .padding(14)
                    }
                    divider
                    actionRow("Restore from a recovery code", symbol: "arrow.down.circle") { showRestore = true }
                }

                group("Data") {
                    row(title: "Clips saved", detail: "\(clips.count)") { EmptyView() }
                    divider
                    Button { confirmWipe = true } label: {
                        HStack {
                            Text("Delete everything").font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.danger)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 54)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Text("Copycat \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Palette.background)
        .task { await refreshStatus() }
        .onAppear { syncOn = model.sync.isEnabled }
        .alert("Restore from a recovery code", isPresented: $showRestore) {
            TextField("CC1-…", text: $restoreCode)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Restore") {
                let code = restoreCode
                restoreCode = ""
                Task { if await model.restore(code: code) { syncOn = true } }
            }
            Button("Cancel", role: .cancel) { restoreCode = "" }
        } message: {
            Text("Clips from that backup are added to this phone. Nothing here is removed.")
        }
        .confirmationDialog("Delete everything?", isPresented: $confirmWipe, titleVisibility: .visible) {
            Button("Delete all clips and backup", role: .destructive) { Task { await model.deleteEverything() } }
        } message: {
            Text("This removes every clip and category from this phone and from the backup. It can't be undone.")
        }
    }

    private var notificationText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return "On"
        case .denied: return "Off. Turn on in iOS Settings to get reminders."
        default: return "Asked the first time you set a reminder"
        }
    }

    private var syncDetail: String {
        guard syncOn else { return "Off. Clips stay only on this phone." }
        switch model.syncState {
        case .syncing: return "Backing up…"
        case .failed(let message): return message
        case .idle:
            if let last = model.sync.lastSyncedAt {
                return "Last backed up \(last.formatted(.relative(presentation: .named))). Images stay on this phone."
            }
            return "Text and links are backed up. Images stay on this phone."
        }
    }

    private func refreshStatus() async {
        notificationStatus = await ReminderScheduler.authorizationStatus()
    }

    private var divider: some View {
        Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 14)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: title)
            VStack(spacing: 0) { content() }
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func row<Trailing: View>(title: String, detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.text)
                Text(detail).font(.system(size: 13)).foregroundStyle(Palette.muted)
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 60)
    }

    private func actionRow(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Palette.muted).frame(width: 22)
                Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.text)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
