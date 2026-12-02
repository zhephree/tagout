import SwiftUI
import AppKit

@main
struct TagOutApp: App {
  @StateObject private var store = RepoStore()
  @State private var allowlistText: String = ""
  @State private var hostText: String = ""

  var body: some Scene {
    // Status window: usable even when the notch eats the menu icon.
    WindowGroup("TagOut") {
      StatusView(store: store)
        .frame(minWidth: 420, minHeight: 280)
    }
    MenuBarExtra("TagOut: \(store.aggregate)", systemImage: "tag") {
      StatusView(store: store)
      Divider()
      Button("Quit") { NSApplication.shared.terminate(nil) }
    }
    Settings {
      Form {
        Text("Repos (one path per line)").font(.headline)
        TextEditor(text: $allowlistText)
          .frame(height: 120)
          .font(.system(.body, design: .monospaced))
          .onAppear { allowlistText = store.allowlist.joined(separator: "\n") }
        Text("Only allowlisted repos are handed off on lid close.").font(.caption).foregroundStyle(.secondary)
        Text("Runner host (Tailscale)").font(.headline)
        TextField("e.g. optiplex.tailnet.ts.net — empty stages locally", text: $hostText)
          .textFieldStyle(.roundedBorder)
          .onAppear { hostText = store.runnerHost }
        Text("Empty host = snapshot staged to Application Support, no SSH. Remote resume needs the Optiplex on the tailnet.").font(.caption).foregroundStyle(.secondary)
        HStack {
          Button("Save") {
            store.allowlist = allowlistText.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            store.runnerHost = hostText.trimmingCharacters(in: .whitespaces)
          }
          Button("Tag out now") { store.runTagOut() }.disabled(store.isWorking)
        }
        Divider()
        Text("Bundle: com.zhephree.tagout — Phase 2: push only, tag-in is manual").font(.caption)
      }
      .padding()
      .frame(width: 460)
    }
  }

  init() {
    SleepWakeLogger.shared.onEvent = { [weak store] event in
      switch event {
      case .willSleep:
        Task { @MainActor in store?.runTagOut() }
      case .didWake:
        Task { @MainActor in store?.markAwake() }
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
    print("[TagOut] ready - status window should open; menu icon may hide under the notch")
  }
}

struct StatusView: View {
  @ObservedObject var store: RepoStore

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
      HStack {
        Button(store.isWorking ? "Working…" : "Tag out now") { store.runTagOut() }
          .disabled(store.isWorking)
      }
    }
    .padding()
  }
}
