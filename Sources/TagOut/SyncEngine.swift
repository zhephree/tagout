import Foundation

// MARK: - Phase 2: tag-out push (delta capture + stage / rsync)

/// Shared rsync exclusion profile. Secrets are denied, never synced.
enum SyncProfile {
  /// Built-ins always apply; user customs append from defaults.
  static var excludes: [String] {
    builtins + customs
  }

  static func customPatterns() -> [String] { customs }

  private static var customs: [String] {
    let d = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
    return (d.string(forKey: "customExcludes") ?? "").split(separator: "\n")
      .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  }

  static func setCustoms(_ patterns: [String]) {
    let clean = patterns.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    var seen: [String] = []
    for p in clean where !seen.contains(p) { seen.append(p) }
    (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard)
      .set(seen.joined(separator: "\n"), forKey: "customExcludes")
  }

  /// Lid budget, seconds. TagOutTrigger/tagOutAll abort past this so the
  /// Mac always gets to sleep. v1 default 20, clamp 5...30.
  static var lidBudget: TimeInterval {
    let v = (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard).double(forKey: "lidBudgetSeconds")
    if v <= 0 { return 20 }
    return min(30, max(5, v))
  }

  static func setLidBudget(_ seconds: Double) {
    (UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard).set(seconds, forKey: "lidBudgetSeconds")
  }

  static let builtins = [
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
  /// Warm repos with no active session still get their runner dir prepared
  /// (no import, no resume) so the phone app can pick them up.
  func tagOutRepo(
    repoPath: String,
    adapter: any HarnessAdapter,
    host: String,
    warm: Bool = false
  ) async -> TagOutResult {
    let basename = (repoPath as NSString).lastPathComponent
    let (session, snapshot, diff, untracked): (HarnessSession, Data, Data, String)
    do {
      let sessions = try await adapter.sessions(in: repoPath)
      let active = sessions.filter { $0.liveness == .active }
      guard let first = active.first else {
        if warm {
          do {
            try await prepareRemoteBase(repoPath: repoPath, host: host)
            return TagOutResult(repoPath: repoPath, state: .taggedOut, detail: "warmed, no active session — runner ready for phone")
          } catch {
            return TagOutResult(repoPath: repoPath, state: .error, detail: "warm-prepare: \(error.localizedDescription)")
          }
        }
        return TagOutResult(repoPath: repoPath, state: .skippedIdle, detail: "no active sessions")
      }
      session = first
      snapshot = try await adapter.exportSession(id: session.id, in: repoPath)
      (diff, untracked) = try captureWorkspace(repoPath: repoPath)
    } catch {
      return TagOutResult(repoPath: repoPath, state: .error, detail: "local-capture: \(error.localizedDescription)")
    }
    do {
      if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let url = try stageLocally(repoPath: repoPath, sessionData: snapshot, diff: diff, untracked: untracked)
        return TagOutResult(
          repoPath: repoPath,
          state: .taggedOut,
          detail: "staged locally (\(session.id), \(snapshot.count + diff.count) bytes): \(url.path)"
        )
      }
      let remoteLog = try await triggerRemoteResume(
        repoPath: repoPath, host: host, sessionId: session.id, snapshot: snapshot
      )
      return TagOutResult(
        repoPath: repoPath,
        state: .taggedOut,
        detail: "pushed \(basename), resumed \(session.id) on runner (log: \(remoteLog))"
      )
    } catch {
      return TagOutResult(repoPath: repoPath, state: .error, detail: "remote-trigger: \(error.localizedDescription)")
    }
  }


  /// Sequential queue across repos with a global lid budget (plan: queued, not parallel).
  func tagOutAll(
    repos: [String],
    warm: [String] = [],
    adapter: any HarnessAdapter,
    host: String
  ) async -> [TagOutResult] {
    let deadline = Date().addingTimeInterval(SyncProfile.lidBudget)
    var results: [TagOutResult] = []
    for repo in repos {
      if Date() > deadline {
        results.append(TagOutResult(repoPath: repo, state: .error, detail: "skipped: lid budget exhausted"))
        continue
      }
      results.append(await tagOutRepo(repoPath: repo, adapter: adapter, host: host, warm: warm.contains(repo)))
    }
    return results
  }
}
