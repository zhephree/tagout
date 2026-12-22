import SwiftUI
import AppKit

/// Two copies (e.g. /Applications + a local build) would each fire on
/// willSleep and race the same push. Only the first instance stays alive.
final class SingleInstanceGuard: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    let args = CommandLine.arguments
    // Headless test hooks run alongside the menu-bar instance.
    if args.contains("--tag-in") || args.contains("--tag-out") || args.contains("--apply-patch") { return }
    guard let bid = Bundle.main.bundleIdentifier else { return }
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: bid)
      .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    if !others.isEmpty {
      print("[TagOut] another instance is already running — exiting")
      NSApp.terminate(nil)
    }
  }
}

@main
struct TagOutApp: App {
  @NSApplicationDelegateAdaptor(SingleInstanceGuard.self) private var singleInstance
  @StateObject private var store = RepoStore()

  var body: some Scene {
    MenuBarExtra("TagOut: \(store.aggregate)", systemImage: "tag") {
      MenuView(store: store)
      Divider()
      Button("Quit") { NSApplication.shared.terminate(nil) }
    }
    Settings {
      SettingsView(store: store)
    }
  }

  init() {
    SleepWakeLogger.shared.onEvent = { event in
      switch event {
      case .willSleep:
        // Cancel any wake retry that's still waiting on the runner.
        NotificationCenter.default.post(name: .tagOutWillSleep, object: nil)
        // Deliberately NOT @MainActor: the main runloop may be shutting
        // down. TagOutTrigger does everything off-main.
        Task.detached { await TagOutTrigger.fire() }
      case .didWake:
        let lid = Clamshell.state()
        SleepWakeLogger.shared.log(
          "didWake: clamshell=\(lid.map { $0.closed ? "closed" : "open" } ?? "unknown") " +
          "lastSleepReason=\(lid?.lastSleepReason ?? "unknown")"
        )
        // Post instead of touching `store` here: the store captured in
        // App.init can be a discarded StateObject instance (SwiftUI creates
        // its own), so calling it directly silently did nothing on wake.
        // RepoStore observes this notification.
        NotificationCenter.default.post(name: .tagOutDidWake, object: nil)
      case .launch:
        break
      }
    }
    // Headless test hook for the local-wins engine (no server needed):
    //   TagOut --apply-patch <patchfile> --repo <dir>
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--apply-patch"),
       i + 1 < args.count,
       let j = args.firstIndex(of: "--repo"), j + 1 < args.count
    {
      let patchURL = URL(fileURLWithPath: args[i + 1])
      let repo = args[j + 1]
      Task.detached {
        do {
          let patch = try Data(contentsOf: patchURL)
          let r = try PatchEngine.applyLocalWins(repoPath: repo, patch: patch)
          print("[TagOut] apply-test: \(r.outcome.rawValue) — \(r.detail)")
          if !r.conflictedPaths.isEmpty { print("[TagOut] conflicted: \(r.conflictedPaths.joined(separator: ", "))") }
        } catch {
          print("[TagOut] apply-test ERROR: \(error.localizedDescription)")
        }
        NSApplication.shared.terminate(nil)
      }
      return
    }
    // Headless hook for the tag-out path (tree push + resume):
    //   TagOut --tag-out [<repoPath>]
    if let i = args.firstIndex(of: "--tag-out") {
      let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
      let only: String? = (i + 1 < args.count && !args[i + 1].hasPrefix("--")) ? args[i + 1] : nil
      let repos: [String] = only.map { [$0] } ?? (defaults.string(forKey: "allowlist") ?? "")
        .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      let warm: [String] = (defaults.string(forKey: "warmRepos") ?? "")
        .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      let host = defaults.string(forKey: "runnerHost") ?? ""
      Task.detached {
        do {
          let adapter = try OpenCodeAdapter()
          let results = await SyncEngine.shared.tagOutAll(repos: repos, warm: warm, adapter: adapter, host: host)
          for r in results {
            print("[TagOut] tag-out: \(r.repoPath): \(r.state.rawValue) — \(r.detail)")
          }
        } catch {
          print("[TagOut] tag-out ERROR: \(error.localizedDescription)")
        }
        NSApplication.shared.terminate(nil)
      }
      return
    }
    // Headless hook for the tag-in path (patch + session-tree reconcile):
    //   TagOut --tag-in [<repoPath>]
    if let i = args.firstIndex(of: "--tag-in") {
      let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
      let only: String? = (i + 1 < args.count && !args[i + 1].hasPrefix("--")) ? args[i + 1] : nil
      let repos: [String] = only.map { [$0] } ?? (defaults.string(forKey: "allowlist") ?? "")
        .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      let host = defaults.string(forKey: "runnerHost") ?? ""
      Task.detached {
        let results = await SyncEngine.shared.tagInAll(repos: repos, host: host)
        for r in results {
          print("[TagOut] tag-in: \(r.repoPath): \(r.state.rawValue) — \(r.detail)")
        }
        NSApplication.shared.terminate(nil)
      }
      return
    }
    SleepWakeLogger.shared.start()
    Notify.request()
    if let attrs = try? FileManager.default.attributesOfItem(atPath: Bundle.main.executablePath ?? ""),
       let mtime = attrs[.modificationDate] as? Date {
      print("[TagOut] binary built: \(ISO8601DateFormatter().string(from: mtime))")
    }
    print("[TagOut] ready - menu-bar agent; Settings from the menu")
  }
}

struct MenuView: View {
  @ObservedObject var store: RepoStore
  @Environment(\.openSettings) private var openSettings

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        RoundedRectangle(cornerRadius: 2).fill(Color(red: 0xb5/255, green: 0x34/255, blue: 0x1f/255))
          .frame(width: 10, height: 14)
        Text("TAGOUT").font(.system(size: 11, weight: .semibold)).tracking(1.2)
          .foregroundStyle(Console.inkDim)
        Spacer()
        Lamp(color: store.isWorking ? Console.warn : Console.ok)
        Text(store.aggregate).font(.system(.caption, design: .monospaced))
          .foregroundStyle(Console.inkFaint).monospacedDigit()
      }
      .onAppear { store.adoptBackgroundResults() }
      if store.rows.isEmpty {
        Text("No tag-out yet. Open Settings to add repos, then tag out.")
          .font(.caption).foregroundStyle(Console.inkDim)
      } else {
        ForEach(store.rows) { row in
          HStack(spacing: 8) {
            Lamp(color: stateLamp(row.state))
            VStack(alignment: .leading) {
              Text("\((row.repoPath as NSString).lastPathComponent): \(row.state.rawValue)")
                .foregroundStyle(Console.ink)
              Text(row.detail).font(.caption).foregroundStyle(Console.inkDim)
            }
          }
          Divider().background(Console.seam)
        }
      }
      HStack {
        Button(store.isWorking ? "Working…" : "Tag out now") { store.runTagOut() }
          .disabled(store.isWorking)
          .buttonStyle(.borderedProminent)
        Button("Tag in now") { store.runTagIn() }
          .disabled(store.isWorking)
        Button("Settings…") {
          openSettings()
          NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut(",", modifiers: .command)
      }
    }
    .padding()
    .background(Console.ground)
    .preferredColorScheme(.dark)
  }
}
