import Foundation

// MARK: - Session tree sync (parent + subagent children), both directions.
//
// opencode export/import moves ONE session; subagent children are separate
// sessions with a parentID. `session import` refuses an existing id, so
// updating a session means delete (which cascades to children) then import
// the parent followed by its children.
//
// Runner files are staged under ~/tagout/staging/sessions/<root>/ which is
// bind-mounted into the container, so the container imports them directly
// (no docker cp).

struct TreeSession {
  let id: String
  let parentID: String?
  let data: Data
}

struct RemoteSessionInfo: Decodable {
  struct T: Decodable { var updated: Int64?; var idle: Int64? }
  struct Location: Decodable { var directory: String? }
  var id: String
  var parentID: String?
  var time: T?
  var location: Location?
  var title: String?
  var outcome: String?
}

extension SyncEngine {
  static let remoteStaging = "/home/tagout/tagout/staging"

  // MARK: Tree shape

  /// BFS order: root (if present) first, then children, parents before children.
  static func treeParts(root: String, sessions: [HarnessSession]) -> (root: HarnessSession?, kids: [HarnessSession]) {
    var byParent: [String: [HarnessSession]] = [:]
    for s in sessions { if let p = s.parentID { byParent[p, default: []].append(s) } }
    let r = sessions.first(where: { $0.id == root })
    var kids: [HarnessSession] = []
    var seen: Set<String> = [root]
    var queue = [root]
    while !queue.isEmpty {
      let cur = queue.removeFirst()
      for c in byParent[cur] ?? [] where !seen.contains(c.id) {
        seen.insert(c.id); kids.append(c); queue.append(c.id)
      }
    }
    return (r, kids)
  }

  static func remoteTreeParts(root: String, sessions: [RemoteSessionInfo]) -> (root: RemoteSessionInfo?, kids: [RemoteSessionInfo]) {
    var byParent: [String: [RemoteSessionInfo]] = [:]
    for s in sessions { if let p = s.parentID { byParent[p, default: []].append(s) } }
    let r = sessions.first(where: { $0.id == root })
    var kids: [RemoteSessionInfo] = []
    var seen: Set<String> = [root]
    var queue = [root]
    while !queue.isEmpty {
      let cur = queue.removeFirst()
      for c in byParent[cur] ?? [] where !seen.contains(c.id) {
        seen.insert(c.id); kids.append(c); queue.append(c.id)
      }
    }
    return (r, kids)
  }

  // MARK: Merge

  /// Union two exports of the same session by message id. Shared messages keep
  /// the LOCAL dict (preserves credentialID, which the runner's import strips);
  /// order follows the longer side, extras appended. `info` comes from the
  /// preferred side (the one with the newer idle).
  static func mergeSessionExports(local: Data, remote: Data, preferRemoteInfo: Bool) -> Data {
    guard let l = try? JSONSerialization.jsonObject(with: local) as? [String: Any],
          let r = try? JSONSerialization.jsonObject(with: remote) as? [String: Any] else {
      return preferRemoteInfo ? remote : local
    }
    let lm = (l["messages"] as? [[String: Any]]) ?? []
    let rm = (r["messages"] as? [[String: Any]]) ?? []
    var localByID: [String: [String: Any]] = [:]
    for m in lm { if let id = m["id"] as? String { localByID[id] = m } }

    let base = rm.count >= lm.count ? rm : lm
    let extras = rm.count >= lm.count ? lm : rm
    var merged: [[String: Any]] = []
    var seen: Set<String> = []
    for m in base {
      if let id = m["id"] as? String {
        if seen.contains(id) { continue }
        seen.insert(id)
        merged.append(localByID[id] ?? m)
      } else {
        merged.append(m)
      }
    }
    for m in extras {
      if let id = m["id"] as? String {
        if seen.contains(id) { continue }
        seen.insert(id)
      }
      merged.append(m)
    }

    var out = preferRemoteInfo ? r : l
    out["messages"] = merged
    if out["info"] == nil { out["info"] = l["info"] ?? r["info"] }
    return (try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])) ?? (preferRemoteInfo ? remote : local)
  }

  /// opencode exports are pretty-printed; re-serialize to compact sorted JSON
  /// so staged files stay byte-stable across syncs and rsync delta only ships
  /// the changed tail instead of re-sending the whole transcript.
  static func canonicalJSON(_ data: Data) -> Data {
    guard let obj = try? JSONSerialization.jsonObject(with: data) else { return data }
    return (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? data
  }

  static func messageIDs(_ data: Data) -> Set<String> {
    guard let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let ms = d["messages"] as? [[String: Any]] else { return [] }
    return Set(ms.compactMap { $0["id"] as? String })
  }

  /// Latest message id from an `api get /api/session/<id>/message` page.
  static func latestMessageID(_ data: Data) -> String? {
    guard let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let arr = d["data"] as? [[String: Any]] else { return nil }
    return arr.first?["id"] as? String
  }

  // MARK: Per-repo session memory

  /// Remember which session was handed off for a repo so tag-in can reconcile
  /// its transcript tree back.
  static func rememberSession(_ id: String, for repoPath: String) {
    let d = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
    var map = (d.dictionary(forKey: "tagSessions") as? [String: String]) ?? [:]
    map[repoPath] = id
    d.set(map, forKey: "tagSessions")
  }

  static func lastSession(for repoPath: String) -> String? {
    let d = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
    return (d.dictionary(forKey: "tagSessions") as? [String: String])?[repoPath]
  }

  static func normalizeDir(_ path: String) -> String {
    var s = path.trimmingCharacters(in: .whitespacesAndNewlines)
    while s.count > 1 && s.hasSuffix("/") { s.removeLast() }
    return s
  }

  // MARK: Remote session commands (over ssh, inside the container)

  func remoteSessionList(host: String) async throws -> [RemoteSessionInfo] {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    let out = try runShell(ssh, args: tagoutSSHOptions + [host,
      "docker exec -u tagout tagout-runner opencode api session.list --param limit=1000"], timeout: 30)
    struct Env: Decodable { var data: [RemoteSessionInfo]? }
    return try JSONDecoder().decode(Env.self, from: out).data ?? []
  }

  /// Export one session from the runner. `ssh -C` matters: transcripts are big
  /// JSON and compress ~2x.
  func remoteExportSession(host: String, base: String, id: String) async throws -> Data {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    return try runShell(ssh, args: ["-C"] + tagoutSSHOptions + [host,
      "docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner opencode session export \(id)"], timeout: 180)
  }

  func localLatestMessageID(root: String, repoPath: String) async throws -> String? {
    guard let bin = which("opencode") else { return nil }
    let out = try runShell(bin, args: [
      "api", "get", "/api/session/\(root)/message", "--param", "limit=1", "--param", "order=desc",
    ], cwd: repoPath, timeout: 15)
    return Self.latestMessageID(out)
  }

  func remoteLatestMessageID(host: String, base: String, root: String) async throws -> String? {
    guard let ssh = which("ssh") else { return nil }
    let out = try runShell(ssh, args: tagoutSSHOptions + [host,
      "docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner opencode api get /api/session/\(root)/message --param limit=1 --param order=desc"], timeout: 20)
    return Self.latestMessageID(out)
  }

  /// Is the runner still working on this session (resume turn or the detached
  /// apply script alive)? If so, a local resume would fork the work.
  func remoteResumeRunning(host: String, base: String, sessionId: String) async -> Bool {
    guard let ssh = which("ssh") else { return true }
    let r = try? runShellStatus(ssh, args: tagoutSSHOptions + [host,
      "docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner pgrep -f 'opencode run --session \(sessionId)'"],
      timeout: 15)
    return r?.status == 0
  }

  /// Tag-in: tell the local session to continue where the runner left off
  /// (same nudge the runner gets on tag-out). Detached — the turn runs in
  /// the background, output to ~/Library/Logs/TagOut/tag-in-resume-<id>.log.
  func startLocalResume(id: String, in directory: String, nudge: String) throws {
    guard let bin = which("opencode") else { throw ShellError.launchFailed("opencode not on PATH") }
    let logDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Logs/TagOut", isDirectory: true)
    try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
    let log = logDir.appendingPathComponent("tag-in-resume-\(id).log")
    FileManager.default.createFile(atPath: log.path, contents: nil)
    let handle = try? FileHandle(forWritingTo: log)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: bin)
    p.arguments = ["run", "--session", id, nudge]
    p.currentDirectoryURL = URL(fileURLWithPath: directory)
    if let handle {
      p.standardOutput = handle
      p.standardError = handle
    }
    try p.run()
    try? handle?.close()
  }

  // MARK: Staging + apply

  /// Write tree files to a temp dir and rsync them to the runner staging dir.
  /// No --delete: children staged by an earlier sync stay put.
  func stageTree(_ tree: [TreeSession], root: String, host: String, timeout: TimeInterval) throws {
    guard let rsync = which("rsync") else { throw ShellError.launchFailed("rsync not on PATH") }
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    _ = try runShell(ssh, args: tagoutSSHOptions + [host, "mkdir -p tagout/staging/sessions/\(root)"], timeout: 15)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tagout-tree-\(root)")
    try? FileManager.default.removeItem(at: dir)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    for t in tree { try Self.canonicalJSON(t.data).write(to: dir.appendingPathComponent("\(t.id).json")) }
    _ = try runShell(rsync, args: [
      "-az", "-e", tagoutSSHCommand,
      dir.path + "/", "\(host):tagout/staging/sessions/\(root)/",
    ], timeout: timeout)
  }

  /// Tag-out: replace the runner's tree and resume, DETACHED on the runner.
  /// Big trees take longer to import than the lid budget allows, so the Mac
  /// only stages files and fires this; the script pre-checks every file,
  /// deletes root, imports root + children, then starts the resume turn.
  func remoteApplyAndResume(
    host: String, base: String, root: String, ids: [String], nudge: String,
    logPath: String, timeout: TimeInterval
  ) throws {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    let dir = "\(Self.remoteStaging)/sessions/\(root)"
    let list = ids.joined(separator: " ")
    // The whole script is single-quoted for the remote shell, so the nudge
    // (which contains a semicolon) must be double-quoted and escaped.
    let safeNudge = nudge
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
      .replacingOccurrences(of: "$", with: "\\$")
      .replacingOccurrences(of: "`", with: "\\`")
    let script =
      "D=\(dir); " +
      "for id in \(list); do [ -f $D/$id.json ] || exit 1; done; " +
      "opencode session delete \(root) >/dev/null 2>&1; " +
      "for id in \(list); do opencode session import $D/$id.json >/dev/null || exit 1; done; " +
      "opencode run --session \(root) \"\(safeNudge)\" > \(logPath) 2>&1"
    _ = try runShell(ssh, args: tagoutSSHOptions + [host,
      "docker exec -d -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner sh -c '\(script)' tagout-apply-\(root)"],
      timeout: timeout)
  }

  /// Replace the runner's tree synchronously (wake reconcile; no lid budget):
  /// pre-check every staged file exists, delete root, import root + children.
  func remoteApplyTree(host: String, base: String, root: String, ids: [String], timeout: TimeInterval) throws {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    let dir = "\(Self.remoteStaging)/sessions/\(root)"
    let list = ids.joined(separator: " ")
    let script =
      "D=\(dir); " +
      "for id in \(list); do [ -f $D/$id.json ] || exit 1; done; " +
      "opencode session delete \(root) >/dev/null 2>&1; " +
      "for id in \(list); do opencode session import $D/$id.json >/dev/null || exit 1; done"
    _ = try runShell(ssh, args: tagoutSSHOptions + [host,
      "docker exec -u tagout -w \(Self.remoteRepos)/\(base) tagout-runner sh -c '\(script)'"], timeout: timeout)
  }

  /// Replace the local tree: delete root (cascades local children), import
  /// root + children in order.
  func localApplyTree(_ tree: [TreeSession], root: String, repoPath: String, adapter: OpenCodeAdapter) async throws {
    try? await adapter.deleteSession(id: root, in: repoPath)
    for t in tree { try await adapter.importSession(data: t.data, in: repoPath) }
  }

  // MARK: Tag-in reconcile (runner -> local + local-only -> runner)

  /// Reconcile the session tree after a handoff: pull the runner's newer
  /// messages and subagent children home, keep local children, and push
  /// local-only children up so both sides match. Returns a short note.
  func reconcileSessionTree(repoPath: String, host: String, root: String) async throws -> String {
    guard let adapter = try? OpenCodeAdapter() else {
      throw ShellError.launchFailed("opencode not on PATH")
    }
    let base = (repoPath as NSString).lastPathComponent
    let localAll = try await adapter.allSessions()
    let remoteAll = try await remoteSessionList(host: host)
    let (localRoot, localKids) = Self.treeParts(root: root, sessions: localAll)
    let (remoteRoot, remoteKids) = Self.remoteTreeParts(root: root, sessions: remoteAll)

    var notes: [String] = []
    if localRoot != nil || remoteRoot != nil {
      let note = try await reconcileRootTree(
        repoPath: repoPath, host: host, base: base, root: root,
        localRoot: localRoot, localKids: localKids,
        remoteRoot: remoteRoot, remoteKids: remoteKids,
        adapter: adapter
      )
      if !note.isEmpty { notes.append(note) }
    }

    // Sessions started from the phone/remote server while tagged out are new
    // roots on the runner, not children of the remembered handoff session, so
    // the tree walk above never sees them. Pull each root plus its subtree home.
    let pulled = try await pullRemoteOnlySessions(
      repoPath: repoPath, host: host, base: base, root: root,
      localAll: localAll, remoteAll: remoteAll, adapter: adapter
    )
    if !pulled.isEmpty { notes.append(pulled) }
    return notes.joined(separator: " · ")
  }

  private func reconcileRootTree(
    repoPath: String, host: String, base: String, root: String,
    localRoot: HarnessSession?, localKids: [HarnessSession],
    remoteRoot: RemoteSessionInfo?, remoteKids: [RemoteSessionInfo],
    adapter: OpenCodeAdapter
  ) async throws -> String {
    guard localRoot != nil || remoteRoot != nil else { return "" }

    func localIdle(_ s: HarnessSession) -> Double { s.idle?.timeIntervalSince1970 ?? 0 }
    func remoteIdle(_ s: RemoteSessionInfo) -> Double { s.time?.idle.map { Double($0) / 1000 } ?? 0 }

    // Parent change detection: compare the latest message id on each side
    // (cheap, and catches a turn that is still running — idle doesn't move
    // until the turn ends).
    let localLatest = try? await localLatestMessageID(root: root, repoPath: repoPath)
    let remoteLatest = try? await remoteLatestMessageID(host: host, base: base, root: root)
    let parentNeedsWork = localRoot == nil || remoteRoot == nil || localLatest != remoteLatest

    let pullKids = remoteKids.filter { rk in
      guard let lk = localKids.first(where: { $0.id == rk.id }) else { return true }
      return remoteIdle(rk) > localIdle(lk)
    }
    let pushKids = localKids.filter { lk in
      guard let rk = remoteKids.first(where: { $0.id == lk.id }) else { return true }
      return localIdle(lk) > remoteIdle(rk)
    }
    if !parentNeedsWork && pullKids.isEmpty && pushKids.isEmpty {
      return "session in sync (\(localKids.count + 1) sessions)"
    }

    // Parent exports + merge.
    var localRootData: Data?
    if localRoot != nil { localRootData = try await adapter.exportSession(id: root, in: repoPath) }
    var mergedRootData = Data()
    var pullParent = false
    var pushParent = false
    if parentNeedsWork {
      var remoteRootData: Data?
      if remoteRoot != nil { remoteRootData = try await remoteExportSession(host: host, base: base, id: root) }
      if let lrd = localRootData, let rrd = remoteRootData {
        let preferRemote = (remoteRoot.map(remoteIdle) ?? 0) > (localRoot.map(localIdle) ?? 0)
        mergedRootData = Self.mergeSessionExports(local: lrd, remote: rrd, preferRemoteInfo: preferRemote)
      } else {
        mergedRootData = localRootData ?? remoteRootData ?? Data()
      }
      let localIDs = Self.messageIDs(localRootData ?? Data())
      let remoteIDs = Self.messageIDs(remoteRootData ?? Data())
      let mergedIDs = Self.messageIDs(mergedRootData)
      pullParent = !mergedIDs.isSubset(of: localIDs)
      pushParent = !mergedIDs.isSubset(of: remoteIDs)
    } else {
      mergedRootData = localRootData ?? Data()
    }

    // Merged children: local order, then runner-only children (BFS order).
    struct Kid { let id: String; let parentID: String?; let data: Data }
    var localKidData: [String: Data] = [:]
    var mergedKids: [Kid] = []
    for k in localKids {
      let data = try await adapter.exportSession(id: k.id, in: repoPath)
      localKidData[k.id] = data
      var finalData = data
      if pullKids.contains(where: { $0.id == k.id }), let rk = remoteKids.first(where: { $0.id == k.id }) {
        let rData = try await remoteExportSession(host: host, base: base, id: k.id)
        finalData = Self.mergeSessionExports(local: data, remote: rData, preferRemoteInfo: remoteIdle(rk) > localIdle(k))
      }
      mergedKids.append(Kid(id: k.id, parentID: k.parentID, data: finalData))
    }
    for rk in remoteKids where !localKids.contains(where: { $0.id == rk.id }) {
      let data = try await remoteExportSession(host: host, base: base, id: rk.id)
      mergedKids.append(Kid(id: rk.id, parentID: rk.parentID, data: data))
    }

    let merged: [TreeSession] = [TreeSession(id: root, parentID: nil, data: mergedRootData)]
      + mergedKids.map { TreeSession(id: $0.id, parentID: $0.parentID, data: $0.data) }
    let pullNeeded = pullParent || !pullKids.isEmpty
    let pushNeeded = pushParent || !pushKids.isEmpty

    // Local side: replace the tree when the runner brought something new.
    if pullNeeded {
      let original: [TreeSession] = {
        var t: [TreeSession] = []
        if let lrd = localRootData { t.append(TreeSession(id: root, parentID: nil, data: lrd)) }
        for k in localKids { if let d = localKidData[k.id] { t.append(TreeSession(id: k.id, parentID: k.parentID, data: d)) } }
        return t
      }()
      do {
        try await localApplyTree(merged, root: root, repoPath: repoPath, adapter: adapter)
      } catch {
        try? await localApplyTree(original, root: root, repoPath: repoPath, adapter: adapter)
        throw error
      }
    }

    // Runner side: replace its tree when local brought something new.
    if pushNeeded {
      try stageTree(merged, root: root, host: host, timeout: 240)
      try remoteApplyTree(host: host, base: base, root: root, ids: merged.map { $0.id }, timeout: 240)
    }

    var bits: [String] = []
    let addedMsgs = Self.messageIDs(mergedRootData).count - Self.messageIDs(localRootData ?? Data()).count
    if addedMsgs > 0 { bits.append("+\(addedMsgs) messages") }
    let addedKids = mergedKids.count - localKids.count
    if addedKids > 0 { bits.append("+\(addedKids) subagents") }
    if bits.isEmpty { bits.append("tree synced (\(mergedKids.count + 1) sessions)") }
    return "session synced: " + bits.joined(separator: ", ")
  }

  /// Remote root sessions for this repo that have no local copy (e.g. started
  /// from the phone app while tagged out). Each root and its subtree are pulled
  /// home so their transcripts come back with their file changes.
  private func pullRemoteOnlySessions(
    repoPath: String, host: String, base: String, root: String,
    localAll: [HarnessSession], remoteAll: [RemoteSessionInfo],
    adapter: OpenCodeAdapter
  ) async throws -> String {
    let repoDir = Self.normalizeDir("\(Self.remoteRepos)/\(base)")
    let localIDs = Set(localAll.map(\.id))
    let remoteIDs = Set(remoteAll.map(\.id))
    let roots = remoteAll.filter { r in
      guard r.id != root, !localIDs.contains(r.id) else { return false }
      guard let dir = r.location?.directory, Self.normalizeDir(dir) == repoDir else { return false }
      if let parent = r.parentID, remoteIDs.contains(parent) { return false }
      // Skip untitled failed shells (old probe artifacts, not real work).
      if r.outcome == "failed", (r.title ?? "").isEmpty { return false }
      return true
    }
    guard !roots.isEmpty else { return "" }

    var imported = 0
    for r in roots {
      let (rRoot, rKids) = Self.remoteTreeParts(root: r.id, sessions: remoteAll)
      for part in ([rRoot].compactMap { $0 } + rKids) where !localIDs.contains(part.id) {
        let data = try await remoteExportSession(host: host, base: base, id: part.id)
        try await adapter.importSession(data: data, in: repoPath)
        imported += 1
      }
    }
    guard imported > 0 else { return "" }
    return "pulled \(imported) remote session\(imported == 1 ? "" : "s")"
  }
}
