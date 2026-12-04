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
        Text("No tag-out yet. Use the window to configure, then tag out.")
          .font(.caption).foregroundStyle(Console.inkDim)
      } else {
        ForEach(store.rows) { row in
          HStack(spacing: 8) {
            Lamp(color: row.state == .error ? Console.bad : Console.ok)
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
    .background(Console.ground)
    .preferredColorScheme(.dark)
  }
}

struct StatusView: View {
  @ObservedObject var store: RepoStore
  @Environment(\.openWindow) private var openWindow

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
      if store.rows.isEmpty {
        Text("No tag-out yet. Add repos in Settings, then lid-close or Tag out now.")
          .font(.caption).foregroundStyle(Console.inkDim)
      } else {
        ForEach(store.rows) { row in
          HStack(spacing: 8) {
            Lamp(color: row.state == .error ? Console.bad : Console.ok)
            VStack(alignment: .leading) {
              Text("\((row.repoPath as NSString).lastPathComponent): \(row.state.rawValue)")
                .foregroundStyle(Console.ink)
              Text(row.detail).font(.caption).foregroundStyle(Console.inkDim)
            }
          }
          Divider().background(Console.seam)
        }
      }
      Divider().background(Console.seam)
      SmallCaps(text: "Config")
      Text("allowlist: \(store.allowlist.joined(separator: ", "))").font(.system(.body, design: .monospaced)).foregroundStyle(Console.ink)
      Text("host: \(store.runnerHost.isEmpty ? "(empty — stages locally)" : store.runnerHost)").font(.system(.body, design: .monospaced)).foregroundStyle(Console.ink)
      Text("defaults write com.zhephree.tagout allowlist\ndefaults write com.zhephree.tagout runnerHost \"mediabox\"")
        .font(.system(.caption, design: .monospaced)).foregroundStyle(Console.inkFaint)
      HStack {
        Button("Reload config") {
          store.objectWillChange.send()
          print("[TagOut] config reloaded")
        }
        Button(store.isWorking ? "Working…" : "Tag out now") { store.runTagOut() }
          .disabled(store.isWorking)
          .buttonStyle(.borderedProminent)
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
