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
  /// Mirrors the allowlist default so lists re-render on change.
  /// Canonical read for the push path; single writer is setAllowlist.
  @Published private(set) var watched: [String] = []
  /// Per-repo warm flag: warm repos get their runner dir prepared on every
  /// tag-out even with no active session, so the phone app can pick them up.
  @Published private(set) var warm: [String] = []

  private let defaults = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
  /// Pending wake retry: polls the runner for repos whose turn was still
  /// running at wake, then re-runs tag-in once it goes idle.
  private var retryTask: Task<Void, Never>?

  init() {
    watched = Self.readAllowlist(defaults)
    warm = Self.readWarm(defaults)
    // A background tag-out can finish after wake (it was frozen mid-push);
    // adopt its results as soon as it lands instead of waiting for the menu.
    NotificationCenter.default.addObserver(
      forName: .tagOutDidFinish, object: nil, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        guard let self, !self.isWorking else { return }
        self.adoptBackgroundResults()
      }
    }
    // Wake: wait for any frozen push to land, adopt results, then pull.
    NotificationCenter.default.addObserver(
      forName: .tagOutDidWake, object: nil, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        await TagOutTrigger.waitUntilIdle(timeout: 25)
        self.adoptBackgroundResults()
        self.markAwake()
      }
    }
    // Sleep/tag-out cancels any pending wake retry.
    NotificationCenter.default.addObserver(
      forName: .tagOutWillSleep, object: nil, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in self?.cancelRunnerRetry() }
    }
  }

  var allowlist: [String] {
    get { watched }
    set { setAllowlist(newValue) }
  }

  func setAllowlist(_ paths: [String]) {
    let clean = paths.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    var seen: [String] = []
    for p in clean where !seen.contains(p) { seen.append(p) }
    defaults.set(seen.joined(separator: "\n"), forKey: "allowlist")
    watched = seen
  }

  func addWatched(_ path: String) {
    setAllowlist(watched + [path])
  }

  func removeWatched(_ path: String) {
    setAllowlist(watched.filter { $0 != path })
    setWarm(path, on: false)
  }

  func isWarm(_ path: String) -> Bool { warm.contains(path) }

  func setWarm(_ path: String, on: Bool) {
    var list = warm.filter { $0 != path }
    if on { list.append(path) }
    defaults.set(list.joined(separator: "\n"), forKey: "warmRepos")
    warm = list
  }

  private static func readWarm(_ d: UserDefaults) -> [String] {
    d.string(forKey: "warmRepos")?.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
  }

  private static func readAllowlist(_ d: UserDefaults) -> [String] {
    d.string(forKey: "allowlist")?.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
  }

  func reloadFromDefaults() {
    watched = Self.readAllowlist(defaults)
    warm = Self.readWarm(defaults)
    objectWillChange.send()
  }

  var runnerHost: String {
    get { defaults.string(forKey: "runnerHost") ?? "" }
    set { defaults.set(newValue, forKey: "runnerHost") }
  }

  /// "sleep" (any system sleep) or "lid" (lid-close sleeps only).
  var triggerMode: String {
    get { defaults.string(forKey: "triggerMode") ?? "sleep" }
    set { defaults.set(newValue, forKey: "triggerMode"); objectWillChange.send() }
  }

  /// Manual trigger (Settings "Tag out now") + willSleep path share this.
  /// Manual trigger (button). The lid path (willSleep) goes through
  /// TagOutTrigger directly because the main runloop may already be
  /// shutting down when the lid closes.
  func runTagOut() {
    cancelRunnerRetry()
    guard !isWorking, !TagOutTrigger.isRunning else { return }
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
    cancelRunnerRetry()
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
      let n = rows.filter { $0.state == .taggedOut }.count
      SleepWakeLogger.shared.log("wake: pulling back \(n) tagged-out repo(s)")
      runTagIn()
    } else {
      SleepWakeLogger.shared.log("wake: nothing to pull")
      if aggregate.hasPrefix("Tagged out") || aggregate.hasPrefix("Tagging") {
        aggregate = "Local (tag-in needs the runner)"
      }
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
    // Runner still running at wake: wait for it, then pull the rest + resume.
    scheduleRunnerRetry(results.filter { $0.detail.contains("runner still working") }.map(\.repoPath))
  }

  /// Repos whose runner turn was still running at tag-in: poll until it goes
  /// idle, then re-run tag-in for them (pulls the rest + nudges locally).
  /// Cancelled by the next sleep/tag-out or a manual tag-in. Gives up after
  /// 15 minutes.
  private func scheduleRunnerRetry(_ repos: [String]) {
    cancelRunnerRetry()
    guard !repos.isEmpty else { return }
    let host = runnerHost
    SleepWakeLogger.shared.log("retry: waiting for runner on \(repos.count) repo(s)")
    retryTask = Task { [weak self] in
      var waiting = repos
      for _ in 0..<45 {
        try? await Task.sleep(nanoseconds: 20_000_000_000)
        guard !Task.isCancelled, let self else { return }
        guard !self.isWorking else { continue }
        let idle = await self.idleRepos(waiting, host: host)
        guard !Task.isCancelled, !idle.isEmpty else { continue }
        self.isWorking = true
        let results = await SyncEngine.shared.tagInAll(repos: idle, host: host)
        self.isWorking = false
        guard !Task.isCancelled else { return }
        self.mergeTagIn(results)
        let still = Set(results.filter { $0.detail.contains("runner still working") }.map(\.repoPath))
        waiting.removeAll { idle.contains($0) && !still.contains($0) }
        if waiting.isEmpty {
          SleepWakeLogger.shared.log("retry: runner finished — synced \(idle.count) repo(s)")
          return
        }
      }
      SleepWakeLogger.shared.log("retry: gave up waiting for runner on \(waiting.count) repo(s)")
    }
  }

  private func idleRepos(_ repos: [String], host: String) async -> [String] {
    var out: [String] = []
    for repo in repos {
      guard let sid = SyncEngine.lastSession(for: repo) else { continue }
      let running = await SyncEngine.shared.remoteResumeRunning(
        host: host, base: (repo as NSString).lastPathComponent, sessionId: sid)
      if !running { out.append(repo) }
    }
    return out
  }

  private func cancelRunnerRetry() {
    retryTask?.cancel()
    retryTask = nil
  }

  /// Merge retry tag-in results into the existing rows (other repos keep theirs).
  private func mergeTagIn(_ results: [TagOutResult]) {
    for r in results {
      let row = Row(repoPath: r.repoPath, state: r.state, detail: r.detail)
      if let i = rows.firstIndex(where: { $0.repoPath == r.repoPath }) { rows[i] = row } else { rows.append(row) }
      SleepWakeLogger.shared.log("\(r.repoPath): \(r.state.rawValue) — \(r.detail)")
    }
    let attention = rows.filter { $0.state == .error }.count
    aggregate = attention > 0 ? "Attention (\(attention))" : "Clear"
    if results.contains(where: { $0.state == .error }) {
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
