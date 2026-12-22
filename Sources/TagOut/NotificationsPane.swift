import SwiftUI
import AppKit
import UserNotifications

// MARK: - Notifications: status, permission, and which pings you get.

struct NotificationsPane: View {
  @State private var notifStatus = "unknown"
  @State private var requesting = false
  @AppStorage("notifyOnFinish", store: UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard) private var notifyOnFinish = true
  @AppStorage("notifyOnAttention", store: UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard) private var notifyOnAttention = true

  private var authorized: Bool { notifStatus.hasPrefix("authorized") }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Which pings you get when handoffs finish or need you.")
          .font(.system(size: 13))
          .foregroundStyle(Theme.textSecondary)
        permissionSection
        tellMeAboutSection
      }
      .padding(.horizontal, 26)
      .padding(.top, 2)
      .padding(.bottom, 20)
    }
    .onAppear { refreshNotifStatus() }
  }

  private var permissionSection: some View {
    SectionBlock(title: "Permission") {
      SettingsCard {
        CardRow {
          HStack(alignment: .top, spacing: 12) {
            MutedIconTile(symbol: "bell.badge.fill", tint: authorized ? Theme.ok : Theme.warn)
            VStack(alignment: .leading, spacing: 3) {
              Text("Notifications")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("Status: \(notifStatus)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(notifStatus.hasPrefix("denied") ? Theme.destructive : Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Lamp(color: authorized ? Theme.ok : Theme.warn)
              .padding(.top, 5)
          }
        }
        RowDivider()
        CardRow {
          permissionButtons
        }
      }
    }
  }

  @ViewBuilder
  private var permissionButtons: some View {
    HStack(spacing: 8) {
      if notifStatus.hasPrefix("denied") {
        Button("Open System Settings") { openNotifSettings() }
          .buttonStyle(PillButtonStyle(kind: .primary))
        Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }
          .buttonStyle(PillButtonStyle(kind: .secondary))
          .disabled(requesting)
      } else if authorized {
        Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }
          .buttonStyle(PillButtonStyle(kind: .secondary))
          .disabled(requesting)
        Button("Send test") { Notify.send("TagOut test", "If you see this, notifications work.", force: true) }
          .buttonStyle(PillButtonStyle(kind: .primary))
      } else {
        Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }
          .buttonStyle(PillButtonStyle(kind: .primary))
          .disabled(requesting)
        Button("Send test") { Notify.send("TagOut test", "If you see this, notifications work.", force: true) }
          .buttonStyle(PillButtonStyle(kind: .secondary))
      }
      Spacer(minLength: 0)
    }
  }

  private var tellMeAboutSection: some View {
    SectionBlock(title: "Tell me about") {
      SettingsCard {
        CardRow {
          ToggleRow(title: "Finished handoffs", isOn: $notifyOnFinish)
        }
        RowDivider()
        CardRow {
          ToggleRow(title: "Conflicts and errors", isOn: $notifyOnAttention)
        }
      }
    }
  }

  private func refreshNotifStatus() {
    UNUserNotificationCenter.current().getNotificationSettings { s in
      DispatchQueue.main.async {
        switch s.authorizationStatus {
        case .authorized: notifStatus = "authorized"
        case .denied: notifStatus = "denied — enable in System Settings → Notifications → TagOut"
        case .notDetermined: notifStatus = "not asked yet"
        case .provisional: notifStatus = "provisional"
        case .ephemeral: notifStatus = "ephemeral"
        @unknown default: notifStatus = "unknown"
        }
      }
    }
  }

  private func requestNotif() {
    requesting = true
    Notify.request()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { refreshNotifStatus(); requesting = false }
  }

  private func openNotifSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }
}
