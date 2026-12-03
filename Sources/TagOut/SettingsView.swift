import SwiftUI
import AppKit

// MARK: - Real settings window (Phase 4)
// Agent apps (LSUIElement) have no app-menu Settings item, so this opens
// via SettingsLink in the menu bar dropdown. Source of truth stays
// UserDefaults (suite com.zhephree.tagout) so `defaults` CLI keeps working.

struct SettingsView: View {
  @ObservedObject var store: RepoStore
  @State private var allowlistText: String = ""
  @State private var hostText: String = ""
  @State private var testResult: String = ""
  @State private var testing = false
  @State private var logTail: String = ""

  var body: some View {
    Form {
      Section("Runner") {
        TextField("Tailscale host (empty = stage locally)", text: $hostText)
          .textFieldStyle(.roundedBorder)
        HStack {
          Button(testing ? "Testing…" : "Test connection") { testConnection() }
            .disabled(testing || hostText.trimmingCharacters(in: .whitespaces).isEmpty)
          Text(testResult).foregroundStyle(.secondary)
        }
        Text("SSH as your user with key auth. TagOut runs rsync + docker over it — no ports, no HTTP.")
          .font(.caption).foregroundStyle(.secondary)
      }
      Section("Watched repos (one path per line)") {
        TextEditor(text: $allowlistText)
          .frame(height: 110)
          .font(.system(.body, design: .monospaced))
          .border(invalidPaths.isEmpty ? Color.clear : .red)
        if !invalidPaths.isEmpty {
          Text("Not folders: \(invalidPaths.joined(separator: ", "))")
            .foregroundStyle(.red).font(.caption)
        }
        Text("Only allowlisted repos hand off on lid close. v1 tracks all of them, pushes one at a time.")
          .font(.caption).foregroundStyle(.secondary)
      }
      Section("Sync policy (fixed in v1)") {
        LabeledContent("Exclusions", value: SyncProfile.excludes.joined(separator: ", "))
        LabeledContent("Lid budget", value: "20s global, then sleep wins")
        LabeledContent("Secrets", value: ".env never synced — injected on runner")
        LabeledContent("Battery guard", value: "skip below 20% unplugged")
      }
      Section("Logs") {
        ScrollView {
          Text(logTail.isEmpty ? "(empty)" : logTail)
            .font(.system(.caption, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 120)
        HStack {
          Button("Refresh") { loadLog() }
          Button("Reveal staged snapshots") { revealStaged() }
        }
      }
      HStack {
        Button("Save") { save() }.keyboardShortcut(.defaultAction)
        Spacer()
        Text("Bundle com.zhephree.tagout").font(.caption).foregroundStyle(.secondary)
      }
    }
    .padding()
    .frame(width: 560)
    .onAppear {
      allowlistText = store.allowlist.joined(separator: "\n")
      hostText = store.runnerHost
      loadLog()
    }
  }

  private var invalidPaths: [String] {
    allowlistText.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.filter {
      var isDir: ObjCBool = false
      return !FileManager.default.fileExists(atPath: $0, isDirectory: &isDir) || !isDir.boolValue
    }
  }

  private func save() {
    store.allowlist = allowlistText.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    store.runnerHost = hostText.trimmingCharacters(in: .whitespaces)
  }

  private func testConnection() {
    testing = true
    testResult = ""
    let host = hostText.trimmingCharacters(in: .whitespaces)
    Task.detached {
      let ok: String
      do {
        guard let ssh = which("ssh") else { throw ShellError.launchFailed("no ssh") }
        _ = try runShell(ssh, args: ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, "echo ok"], timeout: 15)
        ok = "reachable ✓"
      } catch {
        ok = "failed: \(error.localizedDescription)"
      }
      await MainActor.run {
        testResult = ok
        testing = false
      }
    }
  }

  private func loadLog() {
    let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Logs/TagOut/sleep-wake.log")
    guard let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .utf8) else {
      logTail = "(no log yet — tag out once)"
      return
    }
    logTail = text.split(separator: "\n").suffix(40).joined(separator: "\n")
  }

  private func revealStaged() {
    let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut/staged", isDirectory: true)
    NSWorkspace.shared.open(url)
  }
}
