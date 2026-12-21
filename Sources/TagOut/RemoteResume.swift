import Foundation

// MARK: - Phase 2 completion: remote resume trigger
//
// Path layout: host ~/tagout/repos is bind-mounted at the container's
// remoteRepos, so the workdir rsync lands straight in the dir the container
// sees — no staging hop, no docker cp, deletes propagate. The session JSON
// still takes the small hop: Mac --rsync--> host staging --docker cp--> /tmp.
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

  /// Clamp a step's timeout to what's left of the lid budget (at least 1s so
  /// a fast command still gets a chance).
  private func budgetTimeout(_ seconds: TimeInterval, _ deadline: Date) -> TimeInterval {
    min(seconds, max(1, deadline.timeIntervalSinceNow))
  }

  static let remoteRepos = "/home/tagout/tagout/repos"

  /// Ship workdir + session tree, import, resume detached. Returns remote log path.
  /// Must be called off-main.
  func triggerRemoteResume(
    repoPath: String, host: String, sessionId: String, snapshot: Data,
    adapter: any HarnessAdapter, deadline: Date
  ) async throws -> String {
    return try await step("triggerRemoteResume") { try await self.triggerInner(
      repoPath: repoPath, host: host, sessionId: sessionId, snapshot: snapshot,
      adapter: adapter, deadline: deadline) }
  }

  /// Warm-only prepare: workdir delta + git base on the runner, no session
  /// import or resume. Keeps a repo ready for the phone app.
  /// Must be called off-main.
  func prepareRemoteBase(repoPath: String, host: String, deadline: Date) async throws {
    try await step("warm-prepare") {
      guard let rsync = which("rsync") else { throw ShellError.launchFailed("rsync not on PATH") }
      guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
      let base = (repoPath as NSString).lastPathComponent
      let sshBase = tagoutSSHOptions + [host]
      // Host ~/tagout/repos is bind-mounted at remoteRepos in the container:
      // rsync writes straight into the dir the container sees. Excluded paths
      // (including .git/) are protected from --delete, so the runner's git
      // base survives the sync.
      _ = try runShell(rsync, args: [
        "-az", "--delete",
        "-e", tagoutSSHCommand,
      ] + SyncProfile.excludes.flatMap { ["--exclude", $0] } + [
        repoPath.hasSuffix("/") ? repoPath : repoPath + "/",
        "\(host):tagout/repos/\(base)/",
      ], timeout: budgetTimeout(15, deadline))
      _ = try runShell(ssh, args: sshBase + [
        "docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner bash -c " +
        "'git rev-parse --verify HEAD >/dev/null 2>&1 || git init -q -b tagout; " +
        "git add -A; " +
        "if [ -n \"$(git status --porcelain)\" ]; then " +
        "git -c user.email=tagout@local -c user.name=tagout commit -qm tagout-base; else echo base-clean; fi; " +
        "git rev-parse --verify HEAD'",
      ], timeout: budgetTimeout(30, deadline))
    }
  }

  private func triggerInner(
    repoPath: String, host: String, sessionId: String, snapshot: Data,
    adapter: any HarnessAdapter, deadline: Date
  ) async throws -> String {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    let base = (repoPath as NSString).lastPathComponent
    let sshBase = tagoutSSHOptions + [host]

    // 1. Workdir delta + git base on the runner.
    try await prepareRemoteBase(repoPath: repoPath, host: host, deadline: deadline)

    // 2. Session tree: root (already exported as `snapshot`) + children that
    //    are new or newer locally. Files land in ~/tagout/staging/sessions/<root>/
    //    (bind-mounted into the container); previously staged children stay put.
    let remoteAll = try await remoteSessionList(host: host)
    let remoteKids = Self.remoteTreeParts(root: sessionId, sessions: remoteAll).kids
    let localKids = Self.treeParts(root: sessionId, sessions: try await adapter.allSessions()).kids
    var staged: [TreeSession] = [TreeSession(id: sessionId, parentID: nil, data: snapshot)]
    for k in localKids {
      let rk = remoteKids.first { $0.id == k.id }
      let lIdle = k.idle?.timeIntervalSince1970 ?? 0
      let rIdle = rk?.time?.idle.map { Double($0) / 1000 } ?? 0
      if rk == nil || lIdle > rIdle {
        staged.append(TreeSession(id: k.id, parentID: k.parentID, data: try await adapter.exportSession(id: k.id, in: repoPath)))
      }
    }
    // Runner-only children (spawned by a remote turn not yet pulled) must be
    // staged too, or replacing the runner tree would drop them.
    for rk in remoteKids where !localKids.contains(where: { $0.id == rk.id }) {
      staged.append(TreeSession(id: rk.id, parentID: rk.parentID, data: try await remoteExportSession(host: host, base: base, id: rk.id)))
    }
    try stageTree(staged, root: sessionId, host: host, timeout: budgetTimeout(25, deadline))

    // Replace the runner's tree and resume in ONE detached runner script:
    // delete cascades children, so root + all children are re-imported from
    // staging in parent-before-child order, then the resume turn starts.
    // (Synchronous import of a big tree overruns the lid budget.)
    let ids = [sessionId] + localKids.map(\.id) + remoteKids.map(\.id).filter { id in !localKids.contains { $0.id == id } }
    let nudge = Self.resumeNudge.replacingOccurrences(of: "'", with: "’")
    let remoteLog = "/tmp/tagout-\(sessionId).log"
    let t0 = Int64(Date().timeIntervalSince1970 * 1000)
    try remoteApplyAndResume(
      host: host, base: base, root: sessionId, ids: ids, nudge: nudge, logPath: remoteLog,
      timeout: budgetTimeout(10, deadline)
    )

    // VERIFY: the apply script is alive (imports running), or the resume turn
    // is running, or the session timestamp bumped. A model can take minutes
    // before it writes anything, so a short timestamp-only check reported
    // false failures while the turn was actually running.
    var verified = false
    for _ in 0..<10 {
      if let r = try? runShellStatus(ssh, args: sshBase + [
        "docker exec -u tagout tagout-runner sh -c \"pgrep -f 'opencode run --session \(sessionId)' >/dev/null && echo RUN; pgrep -f 'tagout-apply-\(sessionId)' >/dev/null && echo APPLY\"",
      ], timeout: budgetTimeout(10, deadline)), r.status == 0 {
        let out = String(data: r.data, encoding: .utf8) ?? ""
        if out.contains("RUN") || out.contains("APPLY") { verified = true; break }
      }
      if Date() >= deadline { break }
      Thread.sleep(forTimeInterval: 0.4)
    }
    if !verified {
      let verify = try runShell(ssh, args: sshBase + [
        "docker exec -u tagout tagout-runner opencode api session.list",
      ], timeout: budgetTimeout(20, deadline))
      if let upd = Self.sessionUpdatedMs(id: sessionId, in: verify), upd >= t0 {
        verified = true
      }
    }
    guard verified else {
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
