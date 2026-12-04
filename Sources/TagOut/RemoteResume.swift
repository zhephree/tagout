import Foundation

// MARK: - Phase 2 completion: remote resume trigger
//
// Path layout (host vs container are DIFFERENT filesystems — named volumes):
//   Mac --rsync--> mediabox:~/tagout/staging/<repo>/ --docker cp--> container:/home/tagout/tagout/repos/<repo>/
//   Mac --rsync--> mediabox:~/tagout/staging/<id>.json --docker cp--> container:/tmp/<id>.json
// Then: import (foreground, throws) + resume detached with pgrep verify.
// Every step carries its own timeout so the 20s global lid budget holds.

extension SyncEngine {
  /// Nudge text sent as the resume message. v1: fixed string; the remote
  /// agent already has full session context from the import.
  static let resumeNudge =
    "Continue exactly where you left off. The workspace was synced as-is; finish the pending work and stop when done."

  private func step<T>(_ name: String, _ body: () async throws -> T) async throws -> T {
    do {
      return try await body()
    } catch {
      throw ShellError.launchFailed("\(name): \(error.localizedDescription)")
    }
  }

  static let remoteRepos = "/home/tagout/tagout/repos"

  /// Ship workdir + snapshot, import, resume detached. Returns remote log path.
  /// Must be called off-main.
  func triggerRemoteResume(
    repoPath: String, host: String, sessionId: String, snapshot: Data
  ) async throws -> String {
    return try await step("triggerRemoteResume") { try await self.triggerInner(
      repoPath: repoPath, host: host, sessionId: sessionId, snapshot: snapshot) }
  }

  /// Warm-only prepare: workdir delta + git base on the runner, no session
  /// import or resume. Keeps a repo ready for the phone app.
  /// Must be called off-main.
  func prepareRemoteBase(repoPath: String, host: String) async throws {
    try await step("warm-prepare") { [self] in
      guard let rsync = which("rsync") else { throw ShellError.launchFailed("rsync not on PATH") }
      guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
      let base = (repoPath as NSString).lastPathComponent
      let sshBase = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host]
      _ = try runShell(ssh, args: sshBase + ["mkdir -p tagout/staging/\(base)"], timeout: 15)
      _ = try runShell(rsync, args: [
        "-az", "--delete",
        "-e", "ssh -o BatchMode=yes -o ConnectTimeout=10",
      ] + SyncProfile.excludes.flatMap { ["--exclude", $0] } + [
        repoPath.hasSuffix("/") ? repoPath : repoPath + "/",
        "\(host):tagout/staging/\(base)/",
      ], timeout: 15)
      _ = try runShell(ssh, args: sshBase + [
        "docker exec tagout-runner mkdir -p \(Self.remoteRepos)/\(base) && docker cp tagout/staging/\(base)/. tagout-runner:\(Self.remoteRepos)/\(base)/ " +
        "&& docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner bash -c " +
        "'git rev-parse --verify HEAD >/dev/null 2>&1 || git init -q -b tagout; " +
        "git add -A; " +
        "if [ -n \"$(git status --porcelain)\" ]; then " +
        "git -c user.email=tagout@local -c user.name=tagout commit -qm tagout-base; else echo base-clean; fi; " +
        "git rev-parse --verify HEAD'",
      ], timeout: 30)
    }
  }

  private func triggerInner(
    repoPath: String, host: String, sessionId: String, snapshot: Data
  ) async throws -> String {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    guard let rsync = which("rsync") else { throw ShellError.launchFailed("rsync not on PATH") }
    let base = (repoPath as NSString).lastPathComponent
    let sshBase = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host]

    // 1+3. Workdir delta to host staging, then into the container with a git base.
    try await prepareRemoteBase(repoPath: repoPath, host: host)

    // 2. Snapshot JSON to host staging.
    let local = FileManager.default.temporaryDirectory.appendingPathComponent("tagout-\(sessionId).json")
    try snapshot.write(to: local)
    defer { try? FileManager.default.removeItem(at: local) }
    _ = try runShell(rsync, args: [
      "-az", "-e", "ssh -o BatchMode=yes -o ConnectTimeout=10",
      local.path, "\(host):tagout/staging/\(sessionId).json",
    ], timeout: 15)

    // 3. Session JSON into the container for import.
    _ = try runShell(ssh, args: sshBase + [
      "docker cp tagout/staging/\(sessionId).json tagout-runner:/tmp/\(sessionId).json",
    ], timeout: 15)

    // 4. Import (foreground — must succeed before resume).
    _ = try runShell(ssh, args: sshBase + [
      "docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner " +
      "opencode session import /tmp/\(sessionId).json",
    ], timeout: 20)

    // 5. Resume detached via `docker exec -d` (no shell nesting, nohup,
    // or PID games), then VERIFY via the session's own timestamps:
    // a live turn bumps time.updated. This also accepts fast no-op turns.
    let nudge = Self.resumeNudge.replacingOccurrences(of: "'", with: "’")
    let remoteLog = "/tmp/tagout-\(sessionId).log"
    let t0 = Int64(Date().timeIntervalSince1970 * 1000)
    _ = try runShell(ssh, args: sshBase + [
      "docker exec -d -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner " +
      "opencode run --session \(sessionId) '\(nudge)'",
    ], timeout: 20)
    Thread.sleep(forTimeInterval: 3)
    let verify = try runShell(ssh, args: sshBase + [
      "docker exec -u tagout tagout-runner opencode api session.list",
    ], timeout: 20)
    guard let upd = Self.sessionUpdatedMs(id: sessionId, in: verify), upd >= t0 else {
      throw ShellError.launchFailed("remote resume did not start a turn (log: \(remoteLog))")
    }
    return "container:\(remoteLog)"
  }
}


extension SyncEngine {
  ///-envelope: {"data":[{id,time:{updated},...}]} — returns updated ms for id.
  static func sessionUpdatedMs(id: String, in data: Data) -> Int64? {
    struct Env: Decodable { struct S: Decodable {
      var id: String
      struct T: Decodable { var updated: Int64? }
      var time: T?
    }; var data: [S] }
    guard let env = try? JSONDecoder().decode(Env.self, from: data) else { return nil }
    return env.data.first(where: { $0.id == id })?.time?.updated
  }
}
