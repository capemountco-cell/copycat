import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var confirmDeleteAll = false
    @State private var exportURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Settings")
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PrivacyCard()

                    group(title: "Reminders") {
                        SettingsRow(symbol: "bell.badge", title: "Notifications", value: statusText) {
                            Task { await handleNotificationTap() }
                        }
                        Divider().overlay(Theme.divider)
                        SettingsRow(symbol: "clock", title: "Upcoming reminders", value: "\(store.upcomingReminders.count)", action: nil)
                    }

                    group(title: "Library") {
                        SettingsRow(symbol: "folder", title: "Categories", value: "\(store.categories.count)") {
                            app.selectedTab = .categories
                        }
                        Divider().overlay(Theme.divider)
                        SettingsRow(symbol: "doc.on.doc", title: "Clips", value: "\(store.clips.count)", action: nil)
                    }

                    if !store.tagCounts.isEmpty {
                        group(title: "Tags") {
                            ForEach(Array(store.tagCounts.enumerated()), id: \.element.tag) { index, item in
                                if index > 0 { Divider().overlay(Theme.divider) }
                                HStack {
                                    Text("#\(item.tag)").font(.system(size: 16)).foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    Text("\(item.count)").font(.system(size: 15)).foregroundStyle(Theme.textSecondary)
                                    Button { store.removeTag(item.tag) } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(Theme.textTertiary)
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove tag \(item.tag)")
                                }
                                .padding(.leading, 16)
                                .padding(.trailing, 4)
                                .frame(minHeight: 48)
                            }
                        }
                    }

                    group(title: "Data") {
                        if let exportURL {
                            ShareLink(item: exportURL) {
                                rowLabel(symbol: "square.and.arrow.up", title: "Export backup (JSON)", value: nil, tint: Theme.textPrimary)
                            }
                            .buttonStyle(.plain)
                        }
                        Divider().overlay(Theme.divider)
                        Button { confirmDeleteAll = true } label: {
                            rowLabel(symbol: "trash", title: "Delete all clips", value: nil, tint: Theme.danger)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.clips.isEmpty)
                    }

                    if let error = store.lastError {
                        Text(error).font(.system(size: 14)).foregroundStyle(Theme.danger)
                    }

                    Text("Copycat \(appVersion)")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
                .padding(Theme.pagePadding)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.background)
        .task { await refreshStatus(); prepareExport() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshStatus() } }
        }
        .onChange(of: store.clips) { _, _ in prepareExport() }
        .confirmationDialog("Delete all clips?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete \(store.clips.count) clips", role: .destructive) { store.deleteAllClips() }
        } message: {
            Text("This removes every clip and reminder from this iPhone. Categories are kept. This can't be undone.")
        }
    }

    private var statusText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return "On"
        case .denied: return "Off · Open Settings"
        default: return "Turn on"
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private func refreshStatus() async {
        notificationStatus = await NotificationPermission.status()
    }

    private func handleNotificationTap() async {
        switch notificationStatus {
        case .notDetermined:
            if await NotificationPermission.request() { store.rescheduleAll() }
            await refreshStatus()
        default:
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                _ = await UIApplication.shared.open(url)
            }
        }
    }

    private func prepareExport() {
        guard let data = try? store.exportData() else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Copycat-backup.json")
        do {
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            exportURL = nil
        }
    }

    private func group<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: title, symbol: nil)
            VStack(spacing: 0) { content() }
                .background(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
    }

    private func rowLabel(symbol: String, title: String, value: String?, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 24)
            Text(title).font(.system(size: 16))
            Spacer()
            if let value { Text(value).font(.system(size: 15)).foregroundStyle(Theme.textSecondary) }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

private struct SettingsRow: View {
    var symbol: String
    var title: String
    var value: String?
    var action: (() -> Void)?

    var body: some View {
        let label = HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 24).foregroundStyle(Theme.accent)
            Text(title).font(.system(size: 16)).foregroundStyle(Theme.textPrimary)
            Spacer()
            if let value { Text(value).font(.system(size: 15)).foregroundStyle(Theme.textSecondary) }
            if action != nil {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { label }.buttonStyle(.plain)
        } else {
            label
        }
    }
}

/// The dark green privacy statement from the reference design.
struct PrivacyCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 26, weight: .regular))
            Text("Safe, private, and 100% offline.")
                .font(.system(size: 24, weight: .bold))
            VStack(alignment: .leading, spacing: 8) {
                Text("Your data never leaves your device.")
                Text("No servers. No sign-in. No tracking.")
                Text("Nothing is uploaded — ever. It all lives on your phone.")
            }
            .font(.system(size: 17, weight: .medium))
            .opacity(0.9)
        }
        .foregroundStyle(Theme.privacyText)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Theme.privacyTop, Theme.privacyBottom], startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
