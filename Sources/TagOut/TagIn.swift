import Foundation
import UserNotifications

// MARK: - Phase 3: tag-in pull (remote patch -> local-wins apply)
//
// Remote contract (runs on the runner when the Optiplex lands):
//   git add -A -N && git diff
// Intent-to-add includes untracked files in the diff without staging
// anything, and works with no commits. TagOut captures that stdout over
// SSH and feeds it to PatchEngine.

extension SyncEngine {
  /// Pull one repo's remote changes and apply with local-wins.
  /// Empty host = nothing remote to pull (local staging only).
  func tagInRepo(repoPath: String, host: String) async -> TagOutResult {
    let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      return TagOutResult(repoPath: repoPath, state: .local, detail: "tag-in needs the runner; staged snapshot kept")
    }
    do {
      let patch = try await fetchRemotePatch(repoPath: repoPath, host: trimmed)
      if patch.isEmpty {
        return TagOutResult(repoPath: repoPath, state: .local, detail: "remote made no changes — clear")
      }
      let applied = try PatchEngine.applyLocalWins(repoPath: repoPath, patch: patch)
      switch applied.outcome {
      case .clean:
        return TagOutResult(repoPath: repoPath, state: .local, detail: "clear — \(applied.detail)")
      case .conflicts:
        return TagOutResult(
          repoPath: repoPath, state: .error,
          detail: "ATTENTION — \(applied.detail): \(applied.conflictedPaths.joined(separator: ", "))"
        )
      }
    } catch {
      return TagOutResult(repoPath: repoPath, state: .error, detail: error.localizedDescription)
    }
  }

  private func fetchRemotePatch(repoPath: String, host: String) async throws -> Data {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    let base = (repoPath as NSString).lastPathComponent
    // Intent-to-add first so untracked remote files appear in the diff.
    let script = "cd tagout/repos/\(base) && git add -A -N && git diff"
    return try runShell(ssh, args: ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, script], timeout: 30)
  }

  /// Sequential tag-in across repos. No OS sleep budget on wake, but each
  /// SSH call carries its own timeout so one dead host can't hang the queue.
  func tagInAll(repos: [String], host: String) async -> [TagOutResult] {
    var results: [TagOutResult] = []
    for repo in repos {
      results.append(await tagInRepo(repoPath: repo, host: host))
    }
    return results
  }
}

// MARK: - Notifications (best effort: raw binary has no bundle record yet,
// delivery becomes reliable with the signed Phase 4 bundle)

enum Notify {
  static func request() {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
      print("[TagOut] notifications granted=\(granted)")
    }
  }

  static func send(_ title: String, _ body: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    UNUserNotificationCenter.current().add(req)
    print("[TagOut] notify: \(title) — \(body)")
  }
}
