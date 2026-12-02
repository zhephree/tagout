import Foundation

// MARK: - Phase 2: tag-out push (delta capture + stage / rsync)

/// Shared rsync exclusion profile. Secrets are denied, never synced.
enum SyncProfile {
  static let excludes = [
    ".git/",
    "node_modules/",
    ".next/",
    "dist/",
    "build/",
    ".turbo/",
    ".parcel-cache/",
    "*.o",
    "*.a",
    // Secrets — inject on the runner, never sync (plan decision 2026-12-01).
    ".env",
    ".env.*",
    "*.pem",
    "*.key",
  ]
}

struct TagOutResult: Sendable {
  var repoPath: String
  var state: RepoTagState
  var detail: String
}

actor SyncEngine {
  static let shared = SyncEngine()

  /// Global lid-close budget: never hold sleep past this.
  static let globalBudget: TimeInterval = 20

  private func appSupport() throws -> URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let dir = base.appendingPathComponent("TagOut", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// Capture tracked diff + untracked list. Throws if not a git repo.
  /// Handles unborn HEAD (fresh repo, no commits yet): diff is empty and
  /// everything shows up in the untracked list instead.
  func captureWorkspace(repoPath: String) throws -> (diff: Data, untracked: String) {
    guard let git = which("git") else { throw ShellError.launchFailed("git not on PATH") }
    do {
      _ = try runShell(git, args: ["-C", repoPath, "rev-parse", "--git-dir"], timeout: 10)
    } catch {
      throw ShellError.launchFailed("not a git repo: \(repoPath)")
    }
    let status = try runShell(git, args: ["-C", repoPath, "status", "--porcelain"], timeout: 10)
    let hasHead = (try? runShell(git, args: ["-C", repoPath, "rev-parse", "--verify", "HEAD"], timeout: 10)) != nil
    let diff = hasHead
      ? (try runShell(git, args: ["-C", repoPath, "diff", "HEAD", "--"], timeout: 10))
      : Data()
    return (diff, String(data: status, encoding: .utf8) ?? "")
  }

  /// Stage snapshot locally (used when no runner host is configured yet).
  func stageLocally(repoPath: String, sessionData: Data, diff: Data, untracked: String) throws -> URL {
    let base = try appSupport().appendingPathComponent("staged", isDirectory: true)
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    let name = (repoPath as NSString).lastPathComponent
    let dir = base.appendingPathComponent("\(name)-\(stamp)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try sessionData.write(to: dir.appendingPathComponent("session.json"))
    try diff.write(to: dir.appendingPathComponent("workspace.diff"))
    try (untracked).write(to: dir.appendingPathComponent("untracked.txt"), atomically: true, encoding: .utf8)
    return dir
  }

  /// Push one repo. Returns final per-repo state. Must be called off-main.
  func tagOutRepo(
    repoPath: String,
    adapter: any HarnessAdapter,
    host: String
  ) async -> TagOutResult {
    let basename = (repoPath as NSString).lastPathComponent
    do {
      let sessions = try await adapter.sessions(in: repoPath)
      let active = sessions.filter { $0.liveness == .active }
      guard let session = active.first else {
        return TagOutResult(repoPath: repoPath, state: .skippedIdle, detail: "no active sessions")
      }
      let snapshot = try await adapter.exportSession(id: session.id, in: repoPath)
      let (diff, untracked) = try captureWorkspace(repoPath: repoPath)
      if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let url = try stageLocally(repoPath: repoPath, sessionData: snapshot, diff: diff, untracked: untracked)
        return TagOutResult(
          repoPath: repoPath,
          state: .taggedOut,
          detail: "staged locally (\(session.id), \(snapshot.count + diff.count) bytes): \(url.path)"
        )
      }
      try pushViaRsync(repoPath: repoPath, host: host)
      return TagOutResult(repoPath: repoPath, state: .taggedOut, detail: "pushed \(basename), session \(session.id)")
    } catch {
      return TagOutResult(repoPath: repoPath, state: .error, detail: error.localizedDescription)
    }
  }

  private func pushViaRsync(repoPath: String, host: String) throws {
    guard let rsync = which("rsync") else { throw ShellError.launchFailed("rsync not on PATH") }
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    // Fail fast if the host is unreachable (10s), so we never eat the lid budget.
    _ = try runShell(ssh, args: ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, "mkdir -p tagout/repos/\((repoPath as NSString).lastPathComponent)"], timeout: 15)
    var args = ["-az", "--delete"]
    for pattern in SyncProfile.excludes { args += ["--exclude", pattern] }
    args += ["-e", "ssh -o BatchMode=yes -o ConnectTimeout=10"]
    args += [repoPath.hasSuffix("/") ? repoPath : repoPath + "/"]
    args += ["\(host):tagout/repos/\((repoPath as NSString).lastPathComponent)/"]
    _ = try runShell(rsync, args: args, timeout: 15)
  }

  /// Sequential queue across repos with a global 20s deadline (plan: queued, not parallel).
  func tagOutAll(
    repos: [String],
    adapter: any HarnessAdapter,
    host: String
  ) async -> [TagOutResult] {
    let deadline = Date().addingTimeInterval(Self.globalBudget)
    var results: [TagOutResult] = []
    for repo in repos {
      if Date() > deadline {
        results.append(TagOutResult(repoPath: repo, state: .error, detail: "skipped: lid budget exhausted"))
        continue
      }
      results.append(await tagOutRepo(repoPath: repo, adapter: adapter, host: host))
    }
    return results
  }
}
