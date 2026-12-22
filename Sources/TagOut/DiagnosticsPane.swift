import SwiftUI
import AppKit

// MARK: - Diagnostics: logs, staged data, escape hatches.

struct DiagnosticsPane: View {
  @ObservedObject var store: RepoStore
  var openRunnerSetup: () -> Void
  @State private var logTail = ""
  @State private var lastSleepReason = "unknown"
  @State private var lidState = "unknown"
  @State private var confirmReset = false
  @State private var confirmClear = false

  private static var version: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Logs, staged data, and escape hatches.")
          .font(.system(size: 13))
          .foregroundStyle(Theme.textSecondary)
        logSection
        helpSection
        aboutSection
      }
      .padding(.horizontal, 26)
      .padding(.top, 2)
      .padding(.bottom, 20)
    }
    .onAppear { loadLog() }
    .alert("Clear all staged snapshots?", isPresented: $confirmClear) {
      Button("Clear everything", role: .destructive) { clearStaged() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Snapshots that have not been applied yet will be deleted. Applied files are untouched.")
    }
    .alert("Reset all TagOut settings?", isPresented: $confirmReset) {
      Button("Reset everything", role: .destructive) { resetAll() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Watched repos, runner host, exclusions, lid budget and notification prefs return to defaults.")
    }
  }

  // MARK: Sleep/wake log

  private var logSection: some View {
    SectionBlock(title: "Sleep/wake log") {
      SettingsCard {
        CardRow(vertical: 10) {
          HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
              Text("Last sleep")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("\(lastSleepReason) · lid \(lidState)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            MutedIconTile(symbol: "moon.stars.fill", tint: Theme.accent)
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          ZStack(alignment: .bottom) {
            ScrollView {
              Text(logTail.isEmpty ? "(empty)" : logTail)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .frame(height: 160)
            .padding(9)
            LinearGradient(
              colors: [Theme.fieldFill.opacity(0), Theme.fieldFill],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 22)
            .allowsHitTesting(false)
          }
          .frame(maxWidth: .infinity)
          .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.fieldFill))
          .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.fieldBorder, lineWidth: 1))
        }
        RowDivider()
        CardRow(vertical: 10) {
          HStack(spacing: 8) {
            Button("Refresh") { loadLog() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
            Button("Reveal staged snapshots") { revealStaged() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
            Spacer(minLength: 8)
            Button("Clear staged", role: .destructive) { confirmClear = true }
              .buttonStyle(PillButtonStyle(kind: .destructive))
          }
        }
      }
    }
  }

  // MARK: Help

  private var helpSection: some View {
    SectionBlock(title: "Help") {
      SettingsCard {
        CardRow {
          VStack(alignment: .leading, spacing: 10) {
            Text("Set up a runner, add folders, then close the lid mid-turn.")
              .font(.system(size: 13))
              .foregroundStyle(Theme.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
              Button("Runner setup…") { openRunnerSetup() }
                .buttonStyle(PillButtonStyle(kind: .primary))
              Button("Open README…") { openREADME() }
                .buttonStyle(PillButtonStyle(kind: .secondary))
              Button("Reveal log folder") { revealLogs() }
                .buttonStyle(PillButtonStyle(kind: .secondary))
              Spacer(minLength: 0)
            }
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          Text("Log: ~/Library/Logs/TagOut/sleep-wake.log · Prefs: defaults read com.zhephree.tagout")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
      }
    }
  }

  // MARK: About

  private var aboutSection: some View {
    SectionBlock(title: "About") {
      SettingsCard {
        CardRow(vertical: 10) {
          HStack {
            Text("Bundle")
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Theme.text)
            Spacer()
            Text("com.zhephree.tagout")
              .font(.system(size: 12, design: .monospaced))
              .foregroundStyle(Theme.textSecondary)
              .textSelection(.enabled)
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          HStack {
            Text("Version")
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Theme.text)
            Spacer()
            Text(Self.version)
              .font(.system(size: 12, design: .monospaced))
              .foregroundStyle(Theme.textSecondary)
              .monospacedDigit()
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          HStack {
            Button("Reset all TagOut settings…", role: .destructive) { confirmReset = true }
              .buttonStyle(PillButtonStyle(kind: .destructive))
            Spacer(minLength: 0)
          }
        }
      }
    }
  }

  // MARK: Actions

  private func supportDir() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut", isDirectory: true)
  }

  private func loadLog() {
    if let lid = Clamshell.state() {
      lastSleepReason = lid.lastSleepReason ?? "unknown"
      lidState = lid.closed ? "closed" : "open"
    } else {
      lastSleepReason = "unknown"
      lidState = "unknown"
    }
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

  private func revealLogs() {
    NSWorkspace.shared.open(FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Logs/TagOut", isDirectory: true))
  }

  private func openREADME() {
    let fm = FileManager.default
    let candidates = [
      Bundle.main.url(forResource: "README", withExtension: "md"),
      fm.homeDirectoryForCurrentUser.appendingPathComponent("tools/handoff/README.md"),
    ].compactMap { $0 }
    for u in candidates where fm.fileExists(atPath: u.path) { NSWorkspace.shared.open(u); return }
    revealLogs()
  }

  private func clearStaged() {
    try? FileManager.default.removeItem(at: supportDir().appendingPathComponent("staged", isDirectory: true))
    loadLog()
  }

  private func resetAll() {
    let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
    for key in [
      "allowlist", "warmRepos", "runnerHost", "customExcludes", "lidBudgetSeconds",
      "notifyOnFinish", "notifyOnAttention",
    ] {
      defaults.removeObject(forKey: key)
    }
    store.reloadFromDefaults()
  }
}
