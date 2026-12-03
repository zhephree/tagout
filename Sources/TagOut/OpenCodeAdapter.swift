import Foundation

// MARK: - OpenCode v2 adapter (CLI-backed, verified against opencode 2.4.3)

/// Raw session shape from `opencode session list --format json` / `opencode api session.list`.
private struct OpenCodeSession: Decodable {
  struct Location: Decodable { var directory: String? }
  struct Time: Decodable { var updated: Int64? }
  var id: String
  var title: String?
  var location: Location?
  var outcome: String?
  var time: Time?
}

struct OpenCodeAdapter: HarnessAdapter {
  let id = "opencode"
  let opencodeBinary: String

  init(opencodeBinary: String? = nil) throws {
    guard let bin = opencodeBinary ?? which("opencode") else {
      throw ShellError.launchFailed("opencode not on PATH")
    }
    self.opencodeBinary = bin
  }

  func sessions(in directory: String) async throws -> [HarnessSession] {
    // `session list` scopes to the current project: run with cwd = repo dir.
    let data = try runShell(
      opencodeBinary,
      args: ["session", "list", "--format", "json"],
      cwd: directory,
      timeout: 15
    )
    let raw = try JSONDecoder().decode([OpenCodeSession].self, from: data)
    return raw.map { s in
      HarnessSession(
        id: s.id,
        title: s.title ?? s.id,
        directory: s.location?.directory ?? directory,
        liveness: s.outcome == nil ? .active : .done,
        updated: s.time?.updated.map { Date(timeIntervalSince1970: Double($0) / 1000) }
      )
    }
  }

  /// All sessions on this Mac (for repo suggestions), newest activity first.
  /// Uses the global `api session.list` — NOT cwd-scoped like `session list`.
  func allSessions() async throws -> [HarnessSession] {
    let data = try runShell(opencodeBinary, args: ["api", "session.list"], timeout: 15)
    struct Env: Decodable { var data: [OpenCodeSession]? }
    let env = try JSONDecoder().decode(Env.self, from: data)
    return (env.data ?? []).map { s in
      HarnessSession(
        id: s.id,
        title: s.title ?? s.id,
        directory: s.location?.directory ?? "",
        liveness: s.outcome == nil ? .active : .done,
        updated: s.time?.updated.map { Date(timeIntervalSince1970: Double($0) / 1000) }
      )
    }.filter { !$0.directory.isEmpty }
  }

  func exportSession(id: String, in directory: String) async throws -> Data {
    // Export contends with a live turn and scales with transcript size
    // (pre-compaction sessions can exceed the default 15s). The global
    // 20s lid budget in SyncEngine still bounds the whole queue.
    try runShell(
      opencodeBinary,
      args: ["session", "export", id],
      cwd: directory,
      timeout: 45
    )
  }
}
