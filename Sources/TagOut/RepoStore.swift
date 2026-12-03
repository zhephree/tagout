import Foundation

/// Per-repo tag state + settings. UI reads on MainActor; push runs off-main.
@MainActor
final class RepoStore: ObservableObject {
  struct Row: Identifiable {
    var id: String { repoPath }
    var repoPath: String
    var state: RepoTagState
    var detail: String
  }

  @Published var aggregate: String = "Local"
  @Published var rows: [Row] = []
  @Published var isWorking = false

  private let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard

  var allowlist: [String] {
    get { defaults.string(forKey: "allowlist")?.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? [] }
    set { defaults.set(newValue.joined(separator: "\n"), forKey: "allowlist") }
  }

  var runnerHost: String {
    get { defaults.string(forKey: "runnerHost") ?? "" }
    set { defaults.set(newValue, forKey: "runnerHost") }
  }

  /// Manual trigger (Settings "Tag out now") + willSleep path share this.
  /// Manual trigger (button). The lid path (willSleep) goes through
  /// TagOutTrigger directly because the main runloop may already be
  /// shutting down when the lid closes.
  func runTagOut() {
    guard !isWorking else { return }
    guard !allowlist.isEmpty else {
      aggregate = "Local (no repos allowlisted)"
      return
    }
    isWorking = true
    aggregate = "Tagging out…"
    Task.detached {
      await TagOutTrigger.fire()
      await MainActor.run { [weak self] in
        self?.finish(results: TagOutTrigger.load())
      }
    }
  }

  /// Pick up results from a lid-triggered run (fired while UI was idle).
  func adoptBackgroundResults() {
    guard !isWorking else {
      SleepWakeLogger.shared.log("adopt skipped: push still running")
      return
    }
    let results = TagOutTrigger.load()
    guard !results.isEmpty else { return }
    SleepWakeLogger.shared.log("adopting background tag-out: \(results.count) repo(s)")
    finish(results: results)
  }

  /// Manual trigger (Settings/test) + didWake path share this.
  func runTagIn() {
    guard !isWorking else { return }
    let repos = allowlist
    guard !repos.isEmpty else {
      aggregate = "Local (no repos allowlisted)"
      return
    }
    isWorking = true
    aggregate = "Syncing back…"
    let host = runnerHost
    Task.detached { [repos, host] in
      let results = await SyncEngine.shared.tagInAll(repos: repos, host: host)
      await MainActor.run { [weak self] in self?.finishTagIn(results: results) }
    }
  }

  func markAwake() {
    // Wake pulls back remote work when a runner is configured; with local
    // staging only there is nothing remote to fetch.
    let needsPull = rows.contains { $0.state == .taggedOut }
    if !runnerHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, needsPull {
      runTagIn()
    } else if aggregate.hasPrefix("Tagged out") || aggregate.hasPrefix("Tagging") {
      aggregate = "Local (tag-in needs the runner)"
    }
  }

  private func finishTagIn(results: [TagOutResult]) {
    rows = results.map { Row(repoPath: $0.repoPath, state: $0.state, detail: $0.detail) }
    let attention = results.filter { $0.state == .error }.count
    aggregate = attention > 0 ? "Attention (\(attention))" : "Clear"
    isWorking = false
    for r in results { SleepWakeLogger.shared.log("\(r.repoPath): \(r.state.rawValue) — \(r.detail)") }
    if attention > 0 {
      Notify.send("TagOut needs you", "\(attention) repo(s) need conflict resolution", kind: .attention)
    } else {
      Notify.send("TagOut clear", "remote changes synced back, local edits intact", kind: .finished)
    }
  }

  private func finish(results: [TagOutResult]) {
    SleepHold.release()
    rows = results.map { Row(repoPath: $0.repoPath, state: $0.state, detail: $0.detail) }
    let tagged = results.filter { $0.state == .taggedOut }.count
    let errors = results.filter { $0.state == .error }.count
    aggregate = errors > 0 ? "Attention (\(errors) error)" : tagged > 0 ? "Tagged out (\(tagged))" : "Local"
    isWorking = false
    SleepWakeLogger.shared.log("tagOut finished: \(tagged) tagged, \(errors) errors")
    if errors > 0 {
      Notify.send("TagOut handoff issue", "\(errors) repo(s) failed to tag out -- see status", kind: .attention)
    }
    for r in results { SleepWakeLogger.shared.log("\(r.repoPath): \(r.state.rawValue) — \(r.detail)") }
  }
}
