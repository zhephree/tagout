import Foundation

// MARK: - Phase 3: local-wins patch apply
//
// Proven sequence (validated against git 2.x behavior):
//   1. snapshot local tracked diff (git diff HEAD), unstage, move all
//      untracked aside
//   2. restore tracked tree to HEAD, apply remote patch, stage it
//      (tree == index, so --3way can fire)
//   3. git apply --3way local-patch: non-overlapping hunks merge cleanly,
//      overlapping hunks land as conflict markers (parsed pre-reset)
//   4. reset (unstage; markers stay in workdir), restore asided untracked
//      over the top with remote versions backed up, flag overlaps
//
// Local always wins: untracked-vs-untracked keeps your file and backs up
// the remote one under Application Support for recovery.

enum ApplyOutcome: String {
  case clean
  case conflicts
}

struct ApplyResult: Sendable {
  var outcome: ApplyOutcome
  var conflictedPaths: [String]
  var detail: String
}

enum PatchEngine {
  static func applyLocalWins(repoPath: String, patch: Data) throws -> ApplyResult {
    guard let git = which("git") else { throw ShellError.launchFailed("git not on PATH") }
    func git_(_ args: String...) throws -> String {
      String(data: try runShell(git, args: ["-C", repoPath] + args, timeout: 15), encoding: .utf8) ?? ""
    }
    func gitData(_ args: String...) throws -> Data {
      try runShell(git, args: ["-C", repoPath] + args, timeout: 15)
    }

    if patch.isEmpty {
      return ApplyResult(outcome: .clean, conflictedPaths: [], detail: "empty patch, nothing to apply")
    }
    guard (try? runShell(git, args: ["-C", repoPath, "rev-parse", "--verify", "HEAD"], timeout: 10)) != nil else {
      throw ShellError.launchFailed("tag-in needs an initial commit first (no merge base)")
    }

    let fm = FileManager.default
    let asideDir = fm.temporaryDirectory.appendingPathComponent("tagout-aside-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: asideDir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: asideDir) }

    // 1. Snapshot local tracked work, unstage (staged-new become untracked).
    let localDiff = try gitData("diff", "HEAD", "--")
    _ = try? git_("reset", "-q")

    // 2. Move untracked files aside — EXCEPT ones the remote patch
    // touches. Those stay in the tree so plain apply can merge them;
    // if they conflict we keep local and back up the remote version.
    let remoteTouched = (try? touchedPaths(repoPath: repoPath, patch: patch)) ?? []
    var asided: [String] = []
    let status0 = try git_("status", "--porcelain")
    for line in status0.split(separator: "\n") {
      let s = String(line)
      if s.hasPrefix("??") {
        let rel = String(s.dropFirst(3))
        if remoteTouched.contains(rel) { continue }
        asided.append(rel)
        let src = URL(fileURLWithPath: repoPath).appendingPathComponent(rel)
        let dst = asideDir.appendingPathComponent(rel)
        try? fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: src, to: dst)
      }
    }

    // 3. Pristine tracked tree, apply remote, stage it (tree == index).
    // Full apply first (fast path, keeps --3way marker behavior below).
    // On failure, fall back per file: apply what merges, flag the rest
    // (local stands, remote content backed up for review).
    _ = try git_("checkout", "-q", "--", ".")
    let patchFile = fm.temporaryDirectory.appendingPathComponent("tagout-\(UUID().uuidString).patch")
    try patch.write(to: patchFile)
    defer { try? fm.removeItem(at: patchFile) }
    var perFileConflicts: [String] = []
    do {
      _ = try runShell(git, args: ["-C", repoPath, "apply", "--whitespace=fix", patchFile.path], timeout: 15)
    } catch {
      for (path, section) in splitByFile(patch) {
        let sf = fm.temporaryDirectory.appendingPathComponent("tagout-\(UUID().uuidString).patch")
        try? section.write(to: sf)
        defer { try? fm.removeItem(at: sf) }
        if (try? runShell(git, args: ["-C", repoPath, "apply", "--whitespace=fix", sf.path], timeout: 15)) == nil {
          perFileConflicts.append(path)
          if let data = remoteFileFetcher?(path) {
            backupRemoteData(repoPath: repoPath, rel: path, data: data)
          }
        }
      }
    }
    _ = try git_("add", "-A")

    // 4. Re-apply local work with 3-way merge. Exit code is expected to be
    // non-zero when hunks conflict — parse status, don't throw.
    var conflicted = statusConflicts(try git_("status", "--porcelain"))
    if !localDiff.isEmpty {
      let localFile = fm.temporaryDirectory.appendingPathComponent("tagout-local-\(UUID().uuidString).patch")
      try localDiff.write(to: localFile)
      defer { try? fm.removeItem(at: localFile) }
      _ = try? runShell(git, args: ["-C", repoPath, "apply", "--3way", "--whitespace=fix", localFile.path], timeout: 15)
      conflicted = statusConflicts(try git_("status", "--porcelain"))
    }

    // 5. Unstage (markers stay in workdir), relabel markers remote/local.
    _ = try? git_("reset", "-q")
    for path in conflicted { relabelMarkers(repoPath: repoPath, rel: path) }
    for path in perFileConflicts where !conflicted.contains(path) { conflicted.append(path) }

    // 6. Restore asided untracked (local wins). Remote versions that lose
    // get backed up for recovery.
    var flagged = conflicted
    for rel in asided {
      let current = URL(fileURLWithPath: repoPath).appendingPathComponent(rel)
      let saved = asideDir.appendingPathComponent(rel)
      let exists = fm.fileExists(atPath: current.path)
      if exists, remoteTouched.contains(rel),
         fm.contentsEqual(atPath: current.path, andPath: saved.path) == false
      {
        try? backupRemote(repoPath: repoPath, rel: rel)
        try? fm.removeItem(at: current)
        try? fm.moveItem(at: saved, to: current)
        if !flagged.contains(rel) { flagged.append(rel) }
      } else if !exists {
        try? fm.createDirectory(at: current.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: saved, to: current)
      }
      // else: identical content or remote never touched it — local stands.
    }

    if flagged.isEmpty {
      return ApplyResult(outcome: .clean, conflictedPaths: [], detail: "remote changes applied, local edits preserved")
    }
    return ApplyResult(
      outcome: .conflicts,
      conflictedPaths: flagged,
      detail: "both sides touched \(flagged.count) file(s); your version stands, markers/backups kept for review"
    )
  }

  // MARK: - helpers

  /// Unmerged paths from `git status --porcelain`.
  static func statusConflicts(_ status: String) -> [String] {
    status.split(separator: "\n").compactMap { line -> String? in
      let s = String(line)
      return ["UU", "AA", "DD", "UD", "DU", "AU", "UA"].contains(String(s.prefix(2)))
        ? String(s.dropFirst(3)) : nil
    }
  }

  /// Rename git's ours/theirs labels to remote/local so markers read correctly.
  /// (ours = remote snapshot staged first, theirs = your re-applied work.)
  static func relabelMarkers(repoPath: String, rel: String) {
    let url = URL(fileURLWithPath: repoPath).appendingPathComponent(rel)
    guard var text = try? String(contentsOf: url, encoding: .utf8),
          text.contains("<<<<<<< ours") else { return }
    text = text.replacingOccurrences(of: "<<<<<<< ours", with: "<<<<<<< remote-snapshot")
    text = text.replacingOccurrences(of: ">>>>>>> theirs", with: ">>>>>>> local-yours")
    try? text.write(to: url, atomically: true, encoding: .utf8)
  }

  static func restoreAsided(repoPath: String, asideDir: URL, asided: [String], remoteTouched: [String]) throws {
    let fm = FileManager.default
    for rel in asided {
      let dst = URL(fileURLWithPath: repoPath).appendingPathComponent(rel)
      let src = asideDir.appendingPathComponent(rel)
      if !fm.fileExists(atPath: dst.path) {
        try? fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: src, to: dst)
      }
    }
  }

  /// Save the losing remote version before local overwrites it.
  static func backupRemote(repoPath: String, rel: String) throws {
    let fm = FileManager.default
    let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut/backups", isDirectory: true)
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    let name = (repoPath as NSString).lastPathComponent
    let dir = base.appendingPathComponent("\(name)-\(stamp)", isDirectory: true)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    try? fm.copyItem(
      at: URL(fileURLWithPath: repoPath).appendingPathComponent(rel),
      to: dir.appendingPathComponent((rel as NSString).lastPathComponent)
    )
  }

  /// Drop hunks for paths we never sync (`.git/`, build caches,
  /// secrets). The remote tree lacks them by construction, so without
  /// this every pull looks like a mass deletion. Matches SyncProfile.
  /// Rewrite absolute diff roots to repo-relative paths so `git apply -C repo`
  /// resolves them. `git diff --no-index` was run on absolute dirs, so headers
  /// read `a/<localRoot>/…`; the applier needs `a/…`.
  static func relativizePatch(_ patch: Data, localRoot: String, remoteRoot: String) -> Data {
    // Basename-anchored rewrite: git renders absolute roots unpredictably
    // (/tmp vs /private/tmp vs /var/... - symlinks get canonicalized), so
    // match `a/.../<base>/` and `b/.../<base>/` instead of exact roots.
    let text = String(decoding: patch, as: UTF8.self)
    let base = NSRegularExpression.escapedPattern(for: (localRoot as NSString).lastPathComponent)
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { raw -> String in
      var line = String(raw)
      let isHeader = line.hasPrefix("diff --git ") || line.hasPrefix("--- ") ||
        line.hasPrefix("+++ ") || line.hasPrefix("rename from ") || line.hasPrefix("rename to ") ||
        line.hasPrefix("copy from ") || line.hasPrefix("copy to ")
      guard isHeader else { return line }
      if let r = try? NSRegularExpression(pattern: "a/.*?/" + base + "/") {
        line = r.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "a/")
      }
      if let r = try? NSRegularExpression(pattern: "b/.*?/" + base + "/") {
        line = r.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "b/")
      }
      return line
    }
    return (lines.joined(separator: "\n") + "\n").data(using: .utf8) ?? patch
  }

  static func stripExcludedHunks(_ patch: Data) -> Data {
    let text = String(decoding: patch, as: UTF8.self)
    var kept: [String] = []
    var current: [String]? = nil
    var currentExcluded = false
    func flush() {
      if let c = current, !currentExcluded { kept.append(contentsOf: c) }
      current = nil
      currentExcluded = false
    }
    for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
      if line.hasPrefix("diff --git ") {
        flush()
        current = [line]
        currentExcluded = isExcludedDiffPath(line)
      } else if current != nil {
        current!.append(line)
      } else {
        kept.append(line)
      }
    }
    flush()
    return (kept.joined(separator: "\n") + "\n").data(using: .utf8) ?? patch
  }

  static func isExcludedDiffPath(_ header: String) -> Bool {
    // header: "diff --git a/<path> b/<path>" (paths may be absolute).
    let parts = header.split(separator: " ")
    guard parts.count >= 4 else { return false }
    let raw = String(parts[2])
    let path = raw.hasPrefix("a/") ? String(raw.dropFirst(2)) : raw
    let components = path.split(separator: "/").map(String.init)
    for pattern in SyncProfile.excludes {
      let p = pattern.hasSuffix("/") ? String(pattern.dropLast()) : pattern
      if p.contains("*") {
        // Simple glob: prefix/suffix/contains around a single *.
        let segs = p.split(separator: "*", omittingEmptySubsequences: false).map(String.init)
        let hit = components.contains { c in
          if segs.count == 2 {
            return c.hasPrefix(segs[0]) && c.hasSuffix(segs[1])
          }
          return c.contains(segs.joined())
        }
        if hit { return true }
      } else if components.contains(p) {
        return true
      }
    }
    if components.contains(".git") { return true }
    return false
  }

  /// Set by tag-in so conflicted REMOTE content can be backed up for
  /// review (local always wins). Nil in tests / offline paths.
  static var remoteFileFetcher: ((String) -> Data?)?

  /// Back up fetched remote bytes for a conflicted path.
  static func backupRemoteData(repoPath: String, rel: String, data: Data) {
    let fm = FileManager.default
    let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TagOut/backups", isDirectory: true)
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    let name = (repoPath as NSString).lastPathComponent
    let dir = base.appendingPathComponent("\(name)-\(stamp)", isDirectory: true)
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    try? data.write(to: dir.appendingPathComponent((rel as NSString).lastPathComponent))
  }

  /// Split a patch into per-file sections keyed by a/ path.
  static func splitByFile(_ patch: Data) -> [(path: String, data: Data)] {
    guard let text = String(decoding: patch, as: UTF8.self) as String? else { return [] }
    var out: [(String, Data)] = []
    var cur: [String] = []
    var curPath: String? = nil
    func flush() {
      if let p = curPath, !cur.isEmpty {
        out.append((p, (cur.joined(separator: "\n") + "\n").data(using: .utf8) ?? Data()))
      }
      cur = []; curPath = nil
    }
    for raw in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
      if raw.hasPrefix("diff --git ") {
        flush()
        let parts = raw.split(separator: " ")
        if parts.count >= 3 {
          var a = String(parts[2])
          if a.hasPrefix("a/") { a = String(a.dropFirst(2)) }
          curPath = a; cur = [raw]
        }
      } else if curPath != nil {
        cur.append(raw)
      }
    }
    flush()
    return out
  }

  /// Which paths a patch touches (via `git apply --numstat`).
  static func touchedPaths(repoPath: String, patch: Data) throws -> [String] {
    guard let git = which("git") else { throw ShellError.launchFailed("git not on PATH") }
    let patchFile = FileManager.default.temporaryDirectory.appendingPathComponent("tagout-\(UUID().uuidString).patch")
    try patch.write(to: patchFile)
    defer { try? FileManager.default.removeItem(at: patchFile) }
    let out = try runShell(git, args: ["-C", repoPath, "apply", "--numstat", patchFile.path], timeout: 15)
    return String(data: out, encoding: .utf8)?
      .split(separator: "\n")
      .compactMap { $0.split(separator: "\t").last.map(String.init) } ?? []
  }
}
