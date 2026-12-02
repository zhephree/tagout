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

    // 2. Move every untracked file aside (record relative paths).
    var asided: [String] = []
    let status0 = try git_("status", "--porcelain")
    for line in status0.split(separator: "\n") {
      let s = String(line)
      if s.hasPrefix("??") {
        let rel = String(s.dropFirst(3))
        asided.append(rel)
        let src = URL(fileURLWithPath: repoPath).appendingPathComponent(rel)
        let dst = asideDir.appendingPathComponent(rel)
        try? fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: src, to: dst)
      }
    }

    // 3. Pristine tracked tree, apply remote, stage it (tree == index).
    _ = try git_("checkout", "-q", "--", ".")
    let patchFile = fm.temporaryDirectory.appendingPathComponent("tagout-\(UUID().uuidString).patch")
    try patch.write(to: patchFile)
    defer { try? fm.removeItem(at: patchFile) }
    do {
      _ = try runShell(git, args: ["-C", repoPath, "apply", "--whitespace=fix", patchFile.path], timeout: 15)
    } catch {
      try? restoreAsided(repoPath: repoPath, asideDir: asideDir, asided: asided, remoteTouched: [])
      throw ShellError.launchFailed("remote patch failed to apply: \(error.localizedDescription)")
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

    // 6. Restore asided untracked (local wins). Remote versions that lose
    // get backed up for recovery.
    let remoteTouched = (try? touchedPaths(repoPath: repoPath, patch: patch)) ?? []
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
