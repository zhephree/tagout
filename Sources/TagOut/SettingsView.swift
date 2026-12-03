import SwiftUI
import AppKit
import UserNotifications

// MARK: - Settings, Mac-style: sidebar + detail, one job per page.

enum SettingsPage: String, CaseIterable, Identifiable {
  case general, repositories, sync, notifications, diagnostics
  var id: String { rawValue }
  var title: String {
    switch self {
    case .general: return "General"
    case .repositories: return "Repositories"
    case .sync: return "Sync"
    case .notifications: return "Notifications"
    case .diagnostics: return "Diagnostics"
    }
  }
  var icon: String {
    switch self {
    case .general: return "gear"
    case .repositories: return "folder"
    case .sync: return "arrow.left.arrow.right"
    case .notifications: return "bell"
    case .diagnostics: return "stethoscope"
    }
  }
}

struct SettingsView: View {
  @ObservedObject var store: RepoStore
  @State private var page: SettingsPage = .general

  var body: some View {
    NavigationSplitView {
      VStack(alignment: .leading, spacing: 2) {
        ForEach(SettingsPage.allCases) { p in
          Button {
            page = p
          } label: {
            HStack {
              Image(systemName: p.icon).frame(width: 20)
              Text(p.title)
              Spacer()
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .background(
              RoundedRectangle(cornerRadius: 7)
                .fill(page == p ? Color.accentColor.opacity(0.85) : Color.clear)
            )
            .foregroundStyle(page == p ? .white : .primary)
          }
          .buttonStyle(.plain)
        }
        Spacer()
      }
      .padding(8)
      .frame(minWidth: 170)
    } detail: {
      Group {
        switch page {
        case .general: GeneralPane(store: store)
        case .repositories: ReposPane(store: store)
        case .sync: SyncPane()
        case .notifications: NotificationsPane()
        case .diagnostics: DiagnosticsPane(store: store)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding()
    }
    .frame(width: 680, height: 480)
  }
}

// MARK: - General: who/where, launch, guardrails.

struct GeneralPane: View {
  @ObservedObject var store: RepoStore
  @State private var hostText = ""
  @State private var testResult = ""
  @State private var testing = false
  @State private var loginItem = false

  var body: some View {
    Form {
      HStack(spacing: 12) {
        if let icon = NSApp.applicationIconImage {
          Image(nsImage: icon).resizable().frame(width: 56, height: 56)
        }
        VStack(alignment: .leading) {
          Text("TagOut").font(.title2)
          Text("Lid-close handoff for coding agents").foregroundStyle(.secondary)
        }
      }
      .padding(.bottom, 4)

      Section("Runner") {
        TextField("Tailscale host (empty = stage locally)", text: $hostText, prompt: Text("mediabox"))
          .textFieldStyle(.roundedBorder)
          .onAppear { hostText = store.runnerHost }
          .onSubmit { saveHost() }
        HStack {
          Button("Save") { saveHost() }
          Button(testing ? "Testing…" : "Test connection") { testConnection() }
            .disabled(testing || hostText.trimmingCharacters(in: .whitespaces).isEmpty)
          Text(testResult).foregroundStyle(.secondary)
        }
        Text("TagOut shells out over SSH — rsync deltas, session export/import, remote resume. No ports, no HTTP.")
          .font(.caption).foregroundStyle(.secondary)
      }

      Section("System") {
        Toggle("Open at login", isOn: $loginItem)
          .onAppear { checkLoginItem() }
          .onChange(of: loginItem) { _, v in setLoginItem(v) }
        LabeledContent("Battery guard", value: "skips tag-out below 20% unplugged")
        LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
      }
    }
    .formStyle(.grouped)
  }

  private func saveHost() {
    store.runnerHost = hostText.trimmingCharacters(in: .whitespaces)
  }

  private func testConnection() {
    testing = true; testResult = ""
    let host = hostText.trimmingCharacters(in: .whitespaces)
    Task.detached {
      let ok: String
      do {
        guard let ssh = which("ssh") else { throw ShellError.launchFailed("no ssh") }
        _ = try runShell(ssh, args: ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, "echo ok"], timeout: 15)
        ok = "reachable"
      } catch { ok = "failed: \(error.localizedDescription)" }
      await MainActor.run { testResult = ok; testing = false }
    }
  }

  private func checkLoginItem() {
    Task.detached {
      let on = (try? runShell("/bin/launchctl", args: ["list"], timeout: 5))
        .flatMap { String(data: $0, encoding: .utf8) }?
        .split(separator: "\n").contains(where: { $0.hasPrefix("com.zhephree.tagout\t") || $0 == "com.zhephree.tagout" }) ?? false
      await MainActor.run { loginItem = on }
    }
  }

  private func setLoginItem(_ on: Bool) {
    Task.detached {
      let fm = FileManager.default
      let dest = fm.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LaunchAgents/com.zhephree.tagout.plist")
      if on {
        if !fm.fileExists(atPath: dest.path),
           let src = Bundle.main.url(forResource: "com.zhephree.tagout", withExtension: "plist") {
          try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
          try? fm.copyItem(at: src, to: dest)
        }
        _ = try? runShell("/bin/launchctl", args: ["load", dest.path], timeout: 10)
      } else {
        _ = try? runShell("/bin/launchctl", args: ["unload", dest.path], timeout: 10)
      }
    }
  }
}

// MARK: - Repositories: what to watch, and what happened last.

struct ReposPane: View {
  @ObservedObject var store: RepoStore
  @State private var allowlistText = ""
  @State private var savedFlash = false

  var body: some View {
    Form {
      Section("Watched folders") {
        TextEditor(text: $allowlistText)
          .frame(height: 120)
          .font(.system(.body, design: .monospaced))
          .border(invalidPaths.isEmpty ? Color.clear : .red)
          .onAppear { allowlistText = store.allowlist.joined(separator: "\n") }
        if !invalidPaths.isEmpty {
          Text("Not folders: \(invalidPaths.joined(separator: ", "))").foregroundStyle(.red).font(.caption)
        }
        HStack {
          Button("Save") {
            store.allowlist = allowlistText.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            savedFlash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { savedFlash = false }
          }
          if savedFlash { Text("Saved").foregroundStyle(.secondary) }
        }
        Text("Only allowlisted repos hand off on lid close. v1 tracks all of them, pushes one at a time.")
          .font(.caption).foregroundStyle(.secondary)
      }
      Section("Last handoff") {
        if store.rows.isEmpty {
          Text("Nothing yet — close the lid mid-turn or hit Tag out now.").foregroundStyle(.secondary)
        } else {
          ForEach(store.rows) { row in
            VStack(alignment: .leading) {
              HStack {
                Text((row.repoPath as NSString).lastPathComponent).font(.headline)
                Spacer()
                Text(row.state.rawValue).foregroundStyle(row.state == .error ? .red : .secondary)
              }
              Text(row.detail).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }
    }
    .formStyle(.grouped)
  }

  private var invalidPaths: [String] {
    allowlistText.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.filter {
      var isDir: ObjCBool = false
      return !FileManager.default.fileExists(atPath: $0, isDirectory: &isDir) || !isDir.boolValue
    }
  }
}

// MARK: - Sync: the fixed policy, stated plainly.

struct SyncPane: View {
  var body: some View {
    Form {
      Section("What moves") {
        LabeledContent("Direction", value: "delta out on sleep, patch back on wake")
        LabeledContent("Lid budget", value: "20s global — then sleep wins, never blocked")
        LabeledContent("Secrets", value: ".env and keys never leave the Mac")
      }
      Section("Excluded from sync") {
        Text(SyncProfile.excludes.joined(separator: "  ·  ")).font(.caption).foregroundStyle(.secondary)
      }
      Section("Conflicts") {
        Text("Local edits always win. Remote losers are backed up under Application Support/TagOut/backups with a timestamp, and the menu flags every file that needs your eyes.")
          .font(.callout)
      }
    }
    .formStyle(.grouped)
  }
}

// MARK: - Notifications: status, permission, and which pings you get.

struct NotificationsPane: View {
  @State private var notifStatus = "unknown"
  @State private var requesting = false
  @AppStorage("notifyOnFinish", store: UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard) private var notifyOnFinish = true
  @AppStorage("notifyOnAttention", store: UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard) private var notifyOnAttention = true

  var body: some View {
    Form {
      Section("Permission") {
        HStack {
          Text("Status: \(notifStatus)")
          Spacer()
          Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }.disabled(requesting)
          Button("Send test") { Notify.send("TagOut test", "If you see this, notifications work.", force: true) }
        }
        .onAppear { refreshNotifStatus() }
      }
      Section("Tell me about") {
        Toggle("Finished handoffs", isOn: $notifyOnFinish)
        Toggle("Conflicts and errors", isOn: $notifyOnAttention)
      }
    }
    .formStyle(.grouped)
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
}

// MARK: - Diagnostics: logs, staged data, escape hatches.

struct DiagnosticsPane: View {
  @ObservedObject var store: RepoStore
  @State private var logTail = ""

  var body: some View {
    Form {
      Section("Sleep/wake log") {
        ScrollView {
          Text(logTail.isEmpty ? "(empty)" : logTail)
            .font(.system(.caption, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 150)
        HStack {
          Button("Refresh") { loadLog() }
          Button("Reveal staged snapshots") { revealStaged() }
          Button("Clear staged") { clearStaged() }
        }
      }
      Section("About") {
        LabeledContent("Bundle", value: "com.zhephree.tagout")
        LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
        Button("Reset all TagOut settings…") { resetAll() }
      }
    }
    .formStyle(.grouped)
    .onAppear { loadLog() }
  }

  private func supportDir() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut", isDirectory: true)
  }

  private func loadLog() {
    let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Logs/TagOut/sleep-wake.log")
    guard let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .utf8) else {
      logTail = "(no log yet — tag out once)"
      return
    }
    logTail = text.split(separator: "\n").suffix(60).joined(separator: "\n")
  }

  private func revealStaged() {
    NSWorkspace.shared.open(supportDir().appendingPathComponent("staged", isDirectory: true))
  }

  private func clearStaged() {
    try? FileManager.default.removeItem(at: supportDir().appendingPathComponent("staged", isDirectory: true))
    loadLog()
  }

  private func resetAll() {
    for key in ["allowlist", "runnerHost", "notifyOnFinish", "notifyOnAttention"] {
      (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard).removeObject(forKey: key)
    }
    store.objectWillChange.send()
  }
}
