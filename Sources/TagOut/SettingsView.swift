import SwiftUI
import AppKit
import UserNotifications

// MARK: - Graphite Console: hairline seams, lamps, small caps, mono figures.
// World: graphite ground, panels one step up, state accents only.

enum Console {
  static let ground = Color(red: 0x23/255, green: 0x26/255, blue: 0x2b/255)
  static let panel = Color(red: 0x2a/255, green: 0x2e/255, blue: 0x34/255)
  static let seam = Color(red: 0x3a/255, green: 0x3f/255, blue: 0x46/255)
  static let ink = Color(red: 0xdd/255, green: 0xe1/255, blue: 0xe6/255)
  static let inkDim = Color(red: 0x9a/255, green: 0xa3/255, blue: 0xad/255)
  static let inkFaint = Color(red: 0x92/255, green: 0x9a/255, blue: 0xa4/255)
  static let action = Color(red: 0x7f/255, green: 0xb4/255, blue: 0xff/255)
  static let ok = Color(red: 0x7f/255, green: 0xd4/255, blue: 0x8a/255)
  static let warn = Color(red: 0xe5/255, green: 0xb5/255, blue: 0x67/255)
  static let bad = Color(red: 0xff/255, green: 0x8a/255, blue: 0x7a/255)
}

struct Lamp: View {
  var color: Color
  var body: some View {
    Circle().fill(color).frame(width: 8, height: 8)
  }
}

/// Lamp + text colour for a per-repo tag state.
func stateLamp(_ state: RepoTagState) -> Color {
  switch state {
  case .error: return Console.bad
  case .skippedBudget: return Console.warn
  default: return Console.ok
  }
}

func stateInk(_ state: RepoTagState) -> Color {
  switch state {
  case .error: return Console.bad
  case .skippedBudget: return Console.warn
  default: return Console.inkDim
  }
}

/// VoiceOver announcement for async completions that land as plain Text.
func announce(_ message: String) {
  DispatchQueue.main.async {
    NSAccessibility.post(
      element: NSApp as Any,
      notification: .announcementRequested,
      userInfo: [.announcement: message]
    )
  }
}

struct SmallCaps: View {
  var text: String
  var body: some View {
    Text(text.uppercased())
      .font(.system(size: 11, weight: .semibold))
      .tracking(0.8)
      .foregroundStyle(Console.inkDim)
  }
}

struct ConsolePanel<Content: View>: View {
  var title: String
  @ViewBuilder var content: Content
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SmallCaps(text: title)
      VStack(alignment: .leading, spacing: 8) {
        content
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Console.panel)
      .overlay(RoundedRectangle(cornerRadius: 6).stroke(Console.seam, lineWidth: 1))
    }
  }
}

// MARK: - Settings, Graphite Console: rail + persistent seamed panels.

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
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 8) {
          RoundedRectangle(cornerRadius: 2).fill(Color(red: 0xb5/255, green: 0x34/255, blue: 0x1f/255))
            .frame(width: 10, height: 14)
          Text("TAGOUT")
            .font(.system(size: 11, weight: .semibold)).tracking(1.2)
            .foregroundStyle(Console.inkDim)
          Spacer()
          Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
            .font(.system(.caption, design: .monospaced)).foregroundStyle(Console.inkFaint)
            .monospacedDigit()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        ForEach(SettingsPage.allCases) { p in
          Button {
            page = p
          } label: {
            HStack {
              Image(systemName: p.icon).frame(width: 20)
              Text(p.title)
              Spacer()
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(
              RoundedRectangle(cornerRadius: 6)
                .fill(page == p ? Console.panel : Color.clear)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 6)
                .stroke(page == p ? Console.seam : Color.clear, lineWidth: 1)
            )
            .foregroundStyle(page == p ? Console.ink : Console.inkDim)
          }
          .buttonStyle(.plain)
          .padding(.horizontal, 8)
          .padding(.vertical, 1)
        }
        Spacer()
      }
      .frame(minWidth: 172)
      .background(Console.ground)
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
      .background(Console.ground)
    }
    .frame(width: 680, height: 480)
    .preferredColorScheme(.dark)
    .tint(Console.action)
    .background(Console.ground)
  }
}

// MARK: - General: who/where, launch, guardrails.

struct GeneralPane: View {
  @ObservedObject var store: RepoStore
  @State private var hostText = ""
  @State private var testResult = ""
  @State private var testing = false
  @State private var loginItem = false
  @State private var knownHosts: [String] = []
  @State private var triggerMode = "sleep"

  private var lamp: Color {
    if testing { return Console.warn }
    if testResult.hasPrefix("reachable") { return Console.ok }
    if testResult.hasPrefix("failed") { return Console.bad }
    return Console.inkFaint
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text("General").font(.system(size: 15, weight: .semibold)).foregroundStyle(Console.ink)
          Text("Runner link, launch, and the battery guard.").font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "Runner") {
          HStack(spacing: 8) {
            Lamp(color: lamp)
            TextField("Tailscale host (empty = stage locally)", text: $hostText, prompt: Text("homeserver"))
              .textFieldStyle(.roundedBorder)
              .onAppear { hostText = store.runnerHost }
              .onChange(of: hostText) { _, v in
                store.runnerHost = v.trimmingCharacters(in: .whitespaces)
                testResult = ""
              }
          }
          HStack {
            Button(testing ? "Testing…" : "Test connection") { testConnection() }
              .buttonStyle(.borderedProminent)
              .disabled(testing || hostText.trimmingCharacters(in: .whitespaces).isEmpty)
              .keyboardShortcut("t", modifiers: .command)
            if !testResult.isEmpty {
              Text(testResult).font(.caption).foregroundStyle(testResult.hasPrefix("reachable") ? Console.ok : Console.bad)
                .monospacedDigit()
            }
          }
          if !knownHosts.filter({ $0 != hostText.trimmingCharacters(in: .whitespaces) }).isEmpty {
            HStack {
              Text("Previously tested:").font(.caption).foregroundStyle(Console.inkFaint)
              ForEach(knownHosts.filter({ $0 != hostText.trimmingCharacters(in: .whitespaces) }), id: \.self) { h in
                Button(h) { hostText = h }
                  .font(.system(.caption, design: .monospaced)).foregroundStyle(Console.action)
                  .buttonStyle(.plain)
                  .help("Use \(h) as the runner host")
                  .accessibilityLabel("Use \(h) as the runner host")
              }
            }
          }
          Text("Your home server's Tailscale name (e.g. homeserver). Leave empty to stage locally without sending.")
            .font(.caption).foregroundStyle(Console.inkDim)
          Text("TagOut shells out over SSH — rsync deltas, session export/import, remote resume. No ports, no HTTP.")
            .font(.caption).foregroundStyle(Console.inkFaint)
        }
        ConsolePanel(title: "Trigger") {
          Picker("Tag out when", selection: $triggerMode) {
            Text("Any sleep").tag("sleep")
            Text("Lid closes only").tag("lid")
          }
          .pickerStyle(.segmented)
          .onAppear { triggerMode = store.triggerMode }
          .onChange(of: triggerMode) { _, v in store.triggerMode = v }
          Text("Any sleep hands off on idle sleep, menu Sleep, or lid close. Lid closes only skips sleep with the lid open; clamshell mode (external display, Mac awake) never sleeps and isn't detected.")
            .font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "System") {
          Toggle("Open at login", isOn: $loginItem)
            .onAppear { checkLoginItem() }
            .onChange(of: loginItem) { _, v in setLoginItem(v) }
          HStack {
            Text("Battery guard").foregroundStyle(Console.inkDim)
            Spacer()
            Text("skips tag-out below 20% unplugged").font(.caption).foregroundStyle(Console.inkFaint)
              .monospacedDigit()
          }
          Text("Power users: prefs live under `defaults read com.zhephree.tagout` (runnerHost, allowlist).")
            .font(.caption).foregroundStyle(Console.inkFaint).textSelection(.enabled)
          .onAppear { knownHosts = storedHosts() }
        }
      }
      .padding()
    }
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

// MARK: - Repositories: what to watch, and what happened last.

struct SuggestedRepo: Identifiable {
  var id: String { path }
  var path: String
  var detail: String
}

struct ReposPane: View {
  @ObservedObject var store: RepoStore
  @State private var suggestions: [SuggestedRepo] = []
  @State private var scanning = false
  @State private var scanError: String? = nil
  @State private var dropHighlight = false
  @State private var pendingUnwatch: String? = nil

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Repositories").font(.system(size: 15, weight: .semibold)).foregroundStyle(Console.ink)
          Text("Folders TagOut may hand off when the lid closes.").font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "Watched folders") {
          if store.watched.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
              Text("Nothing watched yet — add a folder below.").foregroundStyle(Console.ink)
              Text("When you close the lid, TagOut hands off active coding sessions in these folders to your runner, and brings the work back on wake. Only listed folders ever move.")
                .font(.caption).foregroundStyle(Console.inkDim)
            }
          }
          ForEach(store.watched, id: \.self) { path in
            let missing = !FileManager.default.fileExists(atPath: path)
            HStack {
              Lamp(color: missing ? Console.bad : Console.ok)
              VStack(alignment: .leading) {
                Text((path as NSString).lastPathComponent).foregroundStyle(Console.ink)
                Text(missing ? "\(path) — folder not found" : path)
                  .font(.system(.caption, design: .monospaced))
                  .foregroundStyle(missing ? Console.bad : Console.inkFaint)
              }
              Spacer()
              Button { store.setWarm(path, on: !store.isWarm(path)) } label: {
                Image(systemName: store.isWarm(path) ? "flame.fill" : "flame")
                  .foregroundStyle(store.isWarm(path) ? Console.warn : Console.inkFaint)
              }.buttonStyle(.plain)
                .help(store.isWarm(path) ? "Stop keeping \(path) warm on the runner" : "Keep \(path) warm on the runner for the phone app")
                .accessibilityLabel(store.isWarm(path) ? "Stop keeping \(path) warm" : "Keep \(path) warm on the runner")
              Button { pendingUnwatch = path } label: {
                Image(systemName: "minus.circle")
              }.buttonStyle(.plain)
                .help("Stop watching \(path)")
                .accessibilityLabel("Stop watching \(path)")
            }
            .padding(.vertical, 2)
            Divider().background(Console.seam)
          }
          HStack {
            Button("Add folder…") { pickFolders() }.keyboardShortcut("o", modifiers: .command)
            Spacer()
            Text("or drag folders here").foregroundStyle(Console.inkFaint).font(.caption)
          }
          Text("Flame = keep warm: the runner dir stays ready for the phone app on every tag-out, even with no session running.")
            .font(.caption).foregroundStyle(Console.inkFaint)
        }
        .onDrop(of: [.fileURL], isTargeted: $dropHighlight) { providers in
          _ = addDropped(providers)
          return true
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(dropHighlight ? Console.action : Color.clear, lineWidth: 1))

        ConsolePanel(title: "Suggestions") {
          if scanning {
            Text("Scanning for opencode sessions…").foregroundStyle(Console.inkDim)
          } else if suggestions.isEmpty {
            Button("Scan for active repos") { scan() }.keyboardShortcut("r", modifiers: .command)
            Text("A session is a running coding-agent conversation. Scan finds folders with recent sessions so you do not have to type paths.")
              .font(.caption).foregroundStyle(Console.inkDim)
          } else {
            ForEach(suggestions) { s in
              HStack {
                Image(systemName: "sparkles").foregroundStyle(Console.action)
                VStack(alignment: .leading) {
                  Text((s.path as NSString).lastPathComponent).foregroundStyle(Console.ink)
                  Text(s.detail).font(.caption).foregroundStyle(Console.inkFaint)
                }
                Spacer()
                Button("Add") { add(path: s.path) }
              }
              .padding(.vertical, 2)
              Divider().background(Console.seam)
            }
            Button("Rescan") { scan() }.font(.caption)
          }
          if let e = scanError { Text(e).font(.caption).foregroundStyle(Console.bad) }
        }

        ConsolePanel(title: "Last handoff") {
          if store.rows.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
              Text("Nothing handed off yet.").foregroundStyle(Console.ink)
              Text("Close the lid mid-turn or hit Tag out now — the result lands here with per-repo status.")
                .font(.caption).foregroundStyle(Console.inkDim)
            }
          } else {
            ForEach(store.rows) { row in
              VStack(alignment: .leading) {
                HStack {
                  Lamp(color: stateLamp(row.state))
                  Text((row.repoPath as NSString).lastPathComponent).font(.headline).foregroundStyle(Console.ink)
                  Spacer()
                  Text(row.state.rawValue).font(.system(.caption, design: .monospaced))
                    .foregroundStyle(stateInk(row.state))
                }
                Text(row.detail).font(.caption).foregroundStyle(Console.inkDim)
              }
              .padding(.vertical, 2)
              Divider().background(Console.seam)
            }
          }
        }
      }
      .padding()
    }
    .alert("Stop watching this folder?", isPresented: Binding(
      get: { pendingUnwatch != nil },
      set: { if !$0 { pendingUnwatch = nil } }
    )) {
      Button("Stop watching", role: .destructive) { if let p = pendingUnwatch { remove(p) }; pendingUnwatch = nil }
      Button("Keep watching", role: .cancel) { pendingUnwatch = nil }
    } message: {
      Text("TagOut will no longer hand off sessions here. Files are untouched — you can re-add the folder anytime.")
    }
  }

  private func add(path: String) { store.addWatched(path) }

  private func remove(_ path: String) { store.removeWatched(path) }

  private func pickFolders() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = true
    panel.prompt = "Watch"
    panel.message = "TagOut will hand off active sessions in these folders when the lid closes."
    if panel.runModal() == .OK {
      for url in panel.urls { add(path: url.path) }
    }
  }

  private func addDropped(_ providers: [NSItemProvider]) -> Bool {
    for p in providers {
      _ = p.loadObject(ofClass: URL.self) { url, _ in
        guard let url, url.hasDirectoryPath || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return }
        DispatchQueue.main.async { add(path: url.path) }
      }
    }
    return true
  }

  private func scan() {
    scanning = true
    suggestions = []
    scanError = nil
    Task.detached {
      var found: [SuggestedRepo] = []
      defer { Task { @MainActor in scanning = false } }
      do {
        let adapter = try OpenCodeAdapter()
        let sessions = try await adapter.allSessions()
        var latest: [String: (title: String, when: Date?)] = [:]
        for s in sessions {
          if let cur = latest[s.directory] {
            if let w = s.updated, (cur.when ?? .distantPast) < w { latest[s.directory] = (s.title, w) }
          } else {
            latest[s.directory] = (s.title, s.updated)
          }
        }
        let watched = await MainActor.run { Set(store.watched) }
        found = latest
          .filter { !watched.contains($0.key) }
          .sorted { ($0.value.when ?? .distantPast) > ($1.value.when ?? .distantPast) }
          .prefix(5)
          .map { SuggestedRepo(path: $0.key, detail: $0.value.title) }
      } catch {
        await MainActor.run { scanError = error.localizedDescription }
        found = []
      }
      let out = found
      let note: String
      if let e = await MainActor.run(body: { @MainActor in scanError }) {
        note = "Scan failed: \(e)"
      } else {
        note = out.isEmpty ? "Scan done, no new sessions" : "Scan done, \(out.count) folder\(out.count == 1 ? "" : "s") suggested"
      }
      await MainActor.run { suggestions = out; scanning = false }
      announce(note)
    }
  }
}

// MARK: - Sync: what moves, and your knobs on it.

struct SyncPane: View {
  @State private var customs: [String] = []
  @State private var newPattern = ""
  @State private var budget: Double = 20
  @State private var pendingUnExclude: String? = nil

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Sync").font(.system(size: 15, weight: .semibold)).foregroundStyle(Console.ink)
          Text("What moves to the runner, and your knobs on it.").font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "Lid budget") {
          Stepper("\(Int(budget)) seconds", value: $budget, in: 5...30, step: 5)
            .monospacedDigit()
            .onAppear { budget = SyncProfile.lidBudget }
            .onChange(of: budget) { _, v in SyncProfile.setLidBudget(v) }
          Text("Longest a tag-out may delay sleep. When it trips, the Mac sleeps and the repo reports an error instead.")
            .font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "Extra exclusions") {
          if customs.isEmpty {
            Text("None — only the built-ins below apply.").foregroundStyle(Console.inkDim)
          }
          ForEach(customs, id: \.self) { p in
            HStack {
              Text(p).font(.system(.body, design: .monospaced)).foregroundStyle(Console.ink)
              Spacer()
              Button { pendingUnExclude = p } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                .help("Remove exclusion \(p)")
                .accessibilityLabel("Remove exclusion \(p)")
            }
            .padding(.vertical, 2)
            Divider().background(Console.seam)
          }
          VStack(alignment: .leading, spacing: 4) {
            Text("Pattern, e.g. *.log or coverage/")
              .font(.caption).foregroundStyle(Console.inkFaint)
            HStack {
              TextField("", text: $newPattern, prompt: Text("*.log"))
                .textFieldStyle(.roundedBorder)
                .onSubmit { add() }
              Button("Add") { add() }.disabled(newPattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
          }
          Text("Same syntax as .gitignore.")
            .font(.caption).foregroundStyle(Console.inkFaint)
          DisclosureGroup("Built-ins always applied") {
            Text(SyncProfile.builtins.joined(separator: "\n"))
              .font(.system(.caption, design: .monospaced)).foregroundStyle(Console.inkDim)
          }.font(.caption)
        }
        .onAppear { customs = SyncProfile.customPatterns() }
        ConsolePanel(title: "Fixed policy") {
          policyRow("Direction", "delta out on sleep, patch back on wake")
          policyRow("Secrets", ".env and keys never leave the Mac")
          policyRow("Conflicts", "local edits win; remote side is backed up")
        }
      }
      .padding()
    }
    .alert("Remove this exclusion?", isPresented: Binding(
      get: { pendingUnExclude != nil },
      set: { if !$0 { pendingUnExclude = nil } }
    )) {
      Button("Remove", role: .destructive) { if let q = pendingUnExclude { remove(q) }; pendingUnExclude = nil }
      Button("Keep", role: .cancel) { pendingUnExclude = nil }
    } message: {
      Text("That pattern will sync again on the next tag-out. Built-ins still apply.")
    }
  }

  private func policyRow(_ k: String, _ v: String) -> some View {
    HStack {
      Text(k).foregroundStyle(Console.inkDim)
      Spacer()
      Text(v).font(.caption).foregroundStyle(Console.inkFaint)
    }
  }

  private func add() {
    let p = newPattern.trimmingCharacters(in: .whitespaces)
    guard !p.isEmpty, !customs.contains(p) else { return }
    customs.append(p)
    SyncProfile.setCustoms(customs)
    newPattern = ""
  }

  private func remove(_ p: String) {
    customs.removeAll(where: { $0 == p })
    SyncProfile.setCustoms(customs)
  }
}

// MARK: - Notifications: status, permission, and which pings you get.

struct NotificationsPane: View {
  @State private var notifStatus = "unknown"
  @State private var requesting = false
  @AppStorage("notifyOnFinish", store: UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard) private var notifyOnFinish = true
  @AppStorage("notifyOnAttention", store: UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard) private var notifyOnAttention = true

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Notifications").font(.system(size: 15, weight: .semibold)).foregroundStyle(Console.ink)
          Text("Which pings you get when handoffs finish or need you.").font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "Permission") {
          HStack {
            Lamp(color: notifStatus.hasPrefix("authorized") ? Console.ok : Console.warn)
            Text("Status: \(notifStatus)").font(.system(.body, design: .monospaced)).foregroundStyle(Console.ink)
            Spacer()
            if notifStatus.hasPrefix("denied") {
              Button("Open System Settings") { openNotifSettings() }.buttonStyle(.borderedProminent)
              Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }.disabled(requesting)
            } else if notifStatus.hasPrefix("authorized") {
              Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }.disabled(requesting)
              Button("Send test") { Notify.send("TagOut test", "If you see this, notifications work.", force: true) }.buttonStyle(.borderedProminent)
            } else {
              Button(requesting ? "Requesting…" : "Request permission") { requestNotif() }.disabled(requesting).buttonStyle(.borderedProminent)
              Button("Send test") { Notify.send("TagOut test", "If you see this, notifications work.", force: true) }
            }
          }
          .onAppear { refreshNotifStatus() }
        }
        ConsolePanel(title: "Tell me about") {
          Toggle("Finished handoffs", isOn: $notifyOnFinish)
          Divider().background(Console.seam)
          Toggle("Conflicts and errors", isOn: $notifyOnAttention)
        }
      }
      .padding()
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

// MARK: - Diagnostics: logs, staged data, escape hatches.

struct DiagnosticsPane: View {
  @ObservedObject var store: RepoStore
  @State private var logTail = ""
  @State private var lastSleepReason = "unknown"
  @State private var lidState = "unknown"
  @State private var confirmReset = false
  @State private var confirmClear = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Diagnostics").font(.system(size: 15, weight: .semibold)).foregroundStyle(Console.ink)
          Text("Logs, staged data, and escape hatches.").font(.caption).foregroundStyle(Console.inkDim)
        }
        ConsolePanel(title: "Sleep/wake log") {
          HStack {
            Text("Last sleep").foregroundStyle(Console.inkDim)
            Spacer()
            Text("\(lastSleepReason) · lid \(lidState)").font(.caption).foregroundStyle(Console.inkFaint)
          }
          ScrollView {
            Text(logTail.isEmpty ? "(empty)" : logTail)
              .font(.system(.caption, design: .monospaced))
              .foregroundStyle(Console.inkDim)
              .monospacedDigit()
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .frame(height: 150)
          HStack {
            Button("Refresh") { loadLog() }
            Button("Reveal staged snapshots") { revealStaged() }
            Spacer()
            Button("Clear staged", role: .destructive) { confirmClear = true }
          }
        }
        ConsolePanel(title: "Help") {
          Text("Setup path: set the runner host, add folders, then close the lid mid-turn.")
            .font(.caption).foregroundStyle(Console.inkDim)
          HStack {
            Button("Open README…") { openREADME() }
            Button("Reveal log folder") { revealLogs() }
          }
          Text("Log: ~/Library/Logs/TagOut/sleep-wake.log · Prefs: `defaults read com.zhephree.tagout`")
            .font(.system(.caption, design: .monospaced)).foregroundStyle(Console.inkFaint).textSelection(.enabled)
        }
        ConsolePanel(title: "About") {
          HStack {
            Text("Bundle").foregroundStyle(Console.inkDim)
            Spacer()
            Text("com.zhephree.tagout").font(.system(.caption, design: .monospaced)).foregroundStyle(Console.inkFaint)
          }
          HStack {
            Text("Version").foregroundStyle(Console.inkDim)
            Spacer()
            Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
              .font(.system(.caption, design: .monospaced)).foregroundStyle(Console.inkFaint).monospacedDigit()
          }
          Divider().background(Console.seam)
          Button("Reset all TagOut settings…", role: .destructive) { confirmReset = true }
        }
      }
      .padding()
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
    for key in ["allowlist", "runnerHost", "notifyOnFinish", "notifyOnAttention"] {
      (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard).removeObject(forKey: key)
    }
    store.objectWillChange.send()
  }
}
