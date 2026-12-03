import SwiftUI
import AppKit

@main
struct TagOutApp: App {
  @StateObject private var store = RepoStore()

  var body: some Scene {
    // Status window: usable even when the notch eats the menu icon.
    WindowGroup("TagOut", id: "status") {
      StatusView(store: store)
        .frame(minWidth: 420, minHeight: 280)
    }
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
    SleepWakeLogger.shared.onEvent = { [weak store] event in
      switch event {
      case .willSleep:
        // Deliberately NOT @MainActor: the main runloop may be shutting
        // down. TagOutTrigger does everything off-main.
        Task.detached { await TagOutTrigger.fire() }
      case .didWake:
        Task { @MainActor in
          store?.adoptBackgroundResults()
          store?.markAwake()
        }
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
    SleepWakeLogger.shared.start()
    Notify.request()
    if let attrs = try? FileManager.default.attributesOfItem(atPath: Bundle.main.executablePath ?? ""),
       let mtime = attrs[.modificationDate] as? Date {
      print("[TagOut] binary built: \(ISO8601DateFormatter().string(from: mtime))")
    }
    print("[TagOut] ready - status window should open; menu icon may hide under the notch")
  }
}

struct MenuView: View {
  @ObservedObject var store: RepoStore
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("TagOut — \(store.aggregate)").font(.headline)
        .onAppear { store.adoptBackgroundResults() }
      if store.rows.isEmpty {
        Text("No tag-out yet. Use the window to configure, then tag out.")
          .foregroundStyle(.secondary)
      } else {
        ForEach(store.rows) { row in
          VStack(alignment: .leading) {
            Text("\((row.repoPath as NSString).lastPathComponent): \(row.state.rawValue)")
            Text(row.detail).font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      HStack {
        Button(store.isWorking ? "Working…" : "Tag out now") { store.runTagOut() }
          .disabled(store.isWorking)
        Button("Tag in now") { store.runTagIn() }
          .disabled(store.isWorking)
        SettingsLink { Text("Settings…") }
        Button("Show window") {
          NSApp.activate(ignoringOtherApps: true)
          if NSApp.windows.contains(where: { $0.title == "TagOut" }) {
            for w in NSApp.windows where w.title == "TagOut" { w.makeKeyAndOrderFront(nil) }
          } else {
            openWindow(id: "status")
          }
        }
      }
    }
    .padding()
  }
}

struct StatusView: View {
  @ObservedObject var store: RepoStore
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("TagOut — \(store.aggregate)").font(.headline)
      if store.rows.isEmpty {
        Text("No tag-out yet. Add repos in Settings, then lid-close or Tag out now.")
          .foregroundStyle(.secondary)
      } else {
        ForEach(store.rows) { row in
          VStack(alignment: .leading) {
            Text("\((row.repoPath as NSString).lastPathComponent): \(row.state.rawValue)")
            Text(row.detail).font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      Divider()
      Text("Config lives in UserDefaults (unbundled binary can't take keyboard):").font(.headline)
      Text("allowlist: \(store.allowlist.joined(separator: ", "))").font(.system(.body, design: .monospaced))
      Text("host: \(store.runnerHost.isEmpty ? "(empty — stages locally)" : store.runnerHost)").font(.system(.body, design: .monospaced))
      Text("defaults write com.zhephree.tagout allowlist\ndefaults write com.zhephree.tagout runnerHost \"mediabox\"")
        .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
      HStack {
        Button("Reload config") {
          store.objectWillChange.send()
          print("[TagOut] config reloaded")
        }
        Button(store.isWorking ? "Working…" : "Tag out now") { store.runTagOut() }
          .disabled(store.isWorking)
        Button("Tag in now") { store.runTagIn() }
          .disabled(store.isWorking)
        Button("Show window") {
          for w in NSApp.windows {
            print("[TagOut] window: title=\(w.title) visible=\(w.isVisible) frame=\(w.frame)")
          }
          NSApp.activate(ignoringOtherApps: true)
          if NSApp.windows.contains(where: { $0.title == "TagOut" }) {
            for w in NSApp.windows where w.title == "TagOut" {
              w.makeKeyAndOrderFront(nil)
              print("[TagOut] focused existing window")
            }
          } else {
            openWindow(id: "status")
            print("[TagOut] opened new window")
          }
        }
      }
    }
    .padding()
  }
}
