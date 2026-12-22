import SwiftUI
import AppKit

// MARK: - General: runner link, trigger, launch, battery guard.

struct GeneralPane: View {
  @ObservedObject var store: RepoStore
  @State private var hostText = ""
  @State private var testResult = ""
  @State private var testing = false
  @State private var loginItem = false
  @State private var knownHosts: [String] = []
  @State private var triggerMode = "sleep"

  private var lamp: Color {
    if testing { return Theme.warn }
    if testResult.hasPrefix("reachable") { return Theme.ok }
    if testResult.hasPrefix("failed") { return Theme.destructive }
    return Theme.textTertiary
  }

  private var previousHosts: [String] {
    let current = hostText.trimmingCharacters(in: .whitespaces)
    return knownHosts.filter { $0 != current }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        runnerSection
        triggerSection
        systemSection
      }
      .padding(.horizontal, 26)
      .padding(.top, 2)
      .padding(.bottom, 20)
    }
    .onAppear {
      hostText = store.runnerHost
      knownHosts = storedHosts()
      triggerMode = store.triggerMode
    }
  }

  // MARK: Runner

  private var runnerSection: some View {
    SectionBlock(title: "Runner") {
      SettingsCard {
        CardRow {
          HStack(alignment: .top, spacing: 12) {
            MutedIconTile(symbol: "server.rack", tint: Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
              Text("Runner host")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("Your home server's Tailscale name (e.g. homeserver). Leave empty to stage locally without sending.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Lamp(color: lamp)
              .padding(.top, 5)
          }
        }
        RowDivider()
        CardRow {
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
              ChromeField(placeholder: "homeserver", text: $hostText, mono: true, axLabel: "Runner host")
                .onChange(of: hostText) { _, v in
                  store.runnerHost = v.trimmingCharacters(in: .whitespaces)
                  testResult = ""
                }
              Button(testing ? "Testing…" : "Test connection") { testConnection() }
                .buttonStyle(PillButtonStyle(kind: .primary))
                .disabled(testing || hostText.trimmingCharacters(in: .whitespaces).isEmpty)
                .keyboardShortcut("t", modifiers: .command)
            }
            if !testResult.isEmpty {
              let reachable = testResult.hasPrefix("reachable")
              HStack(spacing: 6) {
                Image(systemName: reachable ? "checkmark.circle.fill" : "xmark.circle.fill")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(reachable ? Theme.ok : Theme.destructive)
                Text(testResult)
                  .font(.system(size: 12, weight: .medium, design: .monospaced))
                  .foregroundStyle(reachable ? Theme.ok : Theme.destructive)
                  .textSelection(.enabled)
              }
            }
            if !previousHosts.isEmpty {
              HStack(spacing: 8) {
                Text("Previously tested")
                  .font(.system(size: 12))
                  .foregroundStyle(Theme.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                  HStack(spacing: 6) {
                    ForEach(previousHosts, id: \.self) { h in
                      Button(h) { hostText = h }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                        .help("Use \(h) as the runner host")
                        .accessibilityLabel("Use \(h) as the runner host")
                    }
                  }
                }
              }
            }
            Text("TagOut shells out over SSH — rsync deltas, session export/import, remote resume. No ports, no HTTP.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }
  }

  // MARK: Trigger

  private var triggerSection: some View {
    SectionBlock(title: "Trigger") {
      SettingsCard {
        CardRow {
          HStack(alignment: .center, spacing: 12) {
            Text("Tag out when")
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            Picker("Tag out when", selection: $triggerMode) {
              Text("Any sleep").tag("sleep")
              Text("Lid closes only").tag("lid")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
            .onChange(of: triggerMode) { _, v in store.triggerMode = v }
          }
        }
        RowDivider()
        CardRow {
          Text("Any sleep hands off on idle sleep, menu Sleep, or lid close. Lid closes only skips sleep with the lid open; clamshell mode (external display, Mac awake) never sleeps and isn't detected.")
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  // MARK: System

  private var systemSection: some View {
    SectionBlock(title: "System") {
      SettingsCard {
        CardRow {
          ToggleRow(title: "Open at login", isOn: $loginItem)
            .onChange(of: loginItem) { _, v in setLoginItem(v) }
        }
        RowDivider()
        CardRow {
          HStack(alignment: .center, spacing: 12) {
            Text("Battery guard")
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            Text("skips tag-out below 20% unplugged")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textSecondary)
          }
        }
        RowDivider()
        CardRow {
          (Text("Power users: prefs live under ")
            + Text("defaults read com.zhephree.tagout").font(.system(size: 12, design: .monospaced))
            + Text(" (runnerHost, allowlist)."))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
      }
    }
  }

  // MARK: Actions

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
      await MainActor.run {
        testResult = ok; testing = false
        if ok == "reachable" { self.rememberHost(host) }
        announce(ok == "reachable" ? "Runner \(host) reachable" : "Connection failed: \(ok)")
      }
    }
  }

  private func storedHosts() -> [String] {
    (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard).stringArray(forKey: "knownHosts") ?? []
  }

  private func rememberHost(_ host: String) {
    var list = storedHosts().filter { $0 != host }
    list.insert(host, at: 0)
    list = Array(list.prefix(5))
    (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard).set(list, forKey: "knownHosts")
    knownHosts = list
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
