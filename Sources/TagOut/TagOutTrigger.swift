import Foundation

// MARK: - Lid path: must not depend on the main runloop.
//
// During the willSleep sequence the main thread can already be shutting
// down, so anything gated on @MainActor (RepoStore, Task { @MainActor })
// may never run. This trigger does everything off-main: hold, read,
// push, stash results, release. UI catches up on wake.

struct StoredResult: Codable {
  var repoPath: String
  var state: String
  var detail: String
}

enum TagOutTrigger {
  private static let runLock = NSLock()
  private static var running = false

  /// True while a background tag-out push is in flight.
  static var isRunning: Bool {
    runLock.lock(); defer { runLock.unlock() }
    return running
  }

  /// Wait (up to `timeout`) for an in-flight push to finish. A push can be
  /// frozen through sleep and complete just after wake; the wake handler
  /// waits for it before adopting results.
  static func waitUntilIdle(timeout: TimeInterval) async {
    let deadline = Date().addingTimeInterval(timeout)
    while isRunning && Date() < deadline {
      try? await Task.sleep(nanoseconds: 200_000_000)
    }
  }

  static func fire() async {
    runLock.lock()
    if running { runLock.unlock(); return }
    running = true
    runLock.unlock()
    defer {
      runLock.lock(); running = false; runLock.unlock()
      SleepHold.release()
    }
    let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
    let mode = defaults.string(forKey: "triggerMode") ?? "sleep"
    let lid = Clamshell.state()
    SleepWakeLogger.shared.log(
      "willSleep: mode=\(mode) clamshell=\(lid.map { $0.closed ? "closed" : "open" } ?? "unknown") " +
      "causesSleep=\(lid.map { $0.causesSleep ? "yes" : "no" } ?? "unknown")"
    )
    // Lid-closes-only mode: an idle/menu sleep with the lid open is skipped.
    // (Clamshell mode never sleeps, so it never reaches here.)
    if mode == "lid", let lid, !lid.closed {
      SleepWakeLogger.shared.log("lid-only: sleeping with the lid open — skipped")
      return
    }
    SleepHold.take(reason: "TagOut pushing work to runner")
    let repos = (defaults.string(forKey: "allowlist") ?? "")
      .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    let warmRepos = (defaults.string(forKey: "warmRepos") ?? "")
      .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    let host = defaults.string(forKey: "runnerHost") ?? ""
    guard !repos.isEmpty else { return }
    if let reason = BatteryGuard.skipReason() {
      save([TagOutResult(repoPath: repos.joined(separator: ", "), state: .error, detail: reason)])
      return
    }
    let adapter: any HarnessAdapter
    do {
      adapter = try OpenCodeAdapter()
    } catch {
      save([TagOutResult(repoPath: repos.joined(separator: ", "), state: .error, detail: "no opencode: \(error.localizedDescription)")])
      return
    }
    let results = await SyncEngine.shared.tagOutAll(repos: repos, warm: warmRepos, adapter: adapter, host: host)
    save(results)
    NotificationCenter.default.post(name: .tagOutDidFinish, object: nil)
  }

  static func save(_ results: [TagOutResult]) {
    let stored = results.map { StoredResult(repoPath: $0.repoPath, state: $0.state.rawValue, detail: $0.detail) }
    let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut/pending-results.json", isDirectory: false)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? JSONEncoder().encode(stored).write(to: url)
  }

  static func load() -> [TagOutResult] {
    let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut/pending-results.json", isDirectory: false)
    guard let data = try? Data(contentsOf: url),
          let stored = try? JSONDecoder().decode([StoredResult].self, from: data) else { return [] }
    try? FileManager.default.removeItem(at: url)
    return stored.map { TagOutResult(repoPath: $0.repoPath, state: RepoTagState(rawValue: $0.state) ?? .error, detail: $0.detail) }
  }
}

extension Notification.Name {
  static let tagOutDidFinish = Notification.Name("com.zhephree.tagout.finished")
  static let tagOutDidWake = Notification.Name("com.zhephree.tagout.didWake")
  static let tagOutWillSleep = Notification.Name("com.zhephree.tagout.willSleep")
}

/// Don'"'"'t tag out on a dying battery: the runner keeps working but the
/// wake-pull needs a Mac that actually wakes up. v1: hard 20% line, AC
/// always passes. Best-effort parse; unknown state never blocks.
enum BatteryGuard {
  static func skipReason() -> String? {
    guard let pmset = which("/usr/bin/pmset") else { return nil }
    guard let out = try? runShell(pmset, args: ["-g", "batt"], timeout: 5),
          let text = String(data: out, encoding: .utf8) else { return nil }
    guard text.contains("discharging") else { return nil }
    for line in text.split(separator: "\n") {
      for tok in line.split(separator: ";") {
        let t = String(tok).trimmingCharacters(in: .whitespaces)
        if t.hasSuffix("%"), let n = Int(t.dropLast()), n < 20 {
          return "battery guard: \(n)% and unplugged, staying local"
        }
      }
    }
    return nil
  }
}
