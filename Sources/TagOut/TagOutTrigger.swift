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
  static func fire() async {
    SleepHold.take(reason: "TagOut pushing work to runner")
    defer { SleepHold.release() }
    let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
    let repos = (defaults.string(forKey: "allowlist") ?? "")
      .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    let host = defaults.string(forKey: "runnerHost") ?? ""
    guard !repos.isEmpty else { return }
    let adapter: any HarnessAdapter
    do {
      adapter = try OpenCodeAdapter()
    } catch {
      save([TagOutResult(repoPath: repos.joined(separator: ", "), state: .error, detail: "no opencode: \(error.localizedDescription)")])
      return
    }
    let results = await SyncEngine.shared.tagOutAll(repos: repos, adapter: adapter, host: host)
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
}
