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
  func runTagOut() {
    guard !isWorking else { return }
    let repos = allowlist
    guard !repos.isEmpty else {
      aggregate = "Local (no repos allowlisted)"
      return
    }
    isWorking = true
    aggregate = "Tagging out…"
    let host = runnerHost
    Task.detached { [repos, host] in
      let adapter: any HarnessAdapter
      do {
        adapter = try OpenCodeAdapter()
      } catch {
        await MainActor.run { [weak self] in
          self?.finish(results: repos.map { TagOutResult(repoPath: $0, state: .error, detail: "no opencode: \(error.localizedDescription)") })
        }
        return
      }
      let results = await SyncEngine.shared.tagOutAll(repos: repos, adapter: adapter, host: host)
      await MainActor.run { [weak self] in self?.finish(results: results) }
    }
  }

  func markAwake() {
    // Phase 3 owns the pull. For Phase 2, wake just parks the badge back
    // to Local and keeps last per-repo rows visible for inspection.
    if aggregate.hasPrefix("Tagged out") || aggregate.hasPrefix("Tagging") {
      aggregate = "Local (tag-in is manual in Phase 2)"
    }
  }

  private func finish(results: [TagOutResult]) {
    rows = results.map { Row(repoPath: $0.repoPath, state: $0.state, detail: $0.detail) }
    let tagged = results.filter { $0.state == .taggedOut }.count
    let errors = results.filter { $0.state == .error }.count
    aggregate = errors > 0 ? "Attention (\(errors) error)" : tagged > 0 ? "Tagged out (\(tagged))" : "Local"
    isWorking = false
    SleepWakeLogger.shared.log("tagOut finished: \(tagged) tagged, \(errors) errors")
    for r in results { SleepWakeLogger.shared.log("\(r.repoPath): \(r.state.rawValue) — \(r.detail)") }
  }
}
