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
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: repoPath, isDirectory: &isDir), isDir.boolValue else {
      return TagOutResult(repoPath: repoPath, state: .error, detail: "folder not found — remove it from watched folders")
    }
    let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      return TagOutResult(repoPath: repoPath, state: .local, detail: "tag-in needs the runner; staged snapshot kept")
    }

    // Session transcript tree: pull the runner's newer messages/subagents home
    // and push local-only children up. Runs even when the patch is empty — a
    // remote turn can be pure conversation (no file changes).
    let root = SyncEngine.lastSession(for: repoPath)
    var sessionNote = ""
    var sessionFailed = false
    if let root {
      do {
        let note = try await reconcileSessionTree(repoPath: repoPath, host: trimmed, root: root)
        if !note.isEmpty { sessionNote = " · " + note }
      } catch {
        sessionFailed = true
        sessionNote = " · session sync failed: \(error.localizedDescription)"
      }
    }

    // Patch outcome first; the local resume nudge runs only after the workspace
    // is in its final state.
    var state: RepoTagState = .local
    var detail = ""
    var conflicted = false
    do {
      let patch: Data
      do {
        patch = try await fetchRemotePatch(repoPath: repoPath, host: trimmed)
      } catch {
        throw ShellError.launchFailed("tagin-fetch: \(error.localizedDescription)")
      }
      if patch.isEmpty {
        detail = "remote made no changes — clear"
      } else {
        let base = (repoPath as NSString).lastPathComponent
        PatchEngine.remoteFileFetcher = { [trimmed, base] rel in
          (try? self.fetchRemoteFile(host: trimmed, base: base, rel: rel))
        }
        defer { PatchEngine.remoteFileFetcher = nil }
        let applied: ApplyResult
        do {
          applied = try PatchEngine.applyLocalWins(repoPath: repoPath, patch: patch)
        } catch {
          throw ShellError.launchFailed("tagin-apply: \(error.localizedDescription)")
        }
        switch applied.outcome {
        case .clean:
          detail = "clear — \(applied.detail)"
        case .conflicts:
          conflicted = true
          state = .error
          detail = "ATTENTION — \(applied.detail): \(applied.conflictedPaths.joined(separator: ", "))"
        }
      }
    } catch {
      return TagOutResult(repoPath: repoPath, state: .error, detail: error.localizedDescription + sessionNote)
    }

    // Tell the local session to continue where the runner left off (same nudge
    // the runner gets on tag-out). Skipped on conflicts, when the session
    // sync failed, or while the runner is still working (would fork the work).
    if let root, !sessionFailed {
      if conflicted {
        sessionNote += " · not resumed (conflicts)"
      } else if await remoteResumeRunning(host: trimmed, base: (repoPath as NSString).lastPathComponent, sessionId: root) {
        sessionNote += " · runner still working — not resumed locally"
      } else {
        do {
          try startLocalResume(id: root, in: repoPath, nudge: SyncEngine.resumeNudge)
          sessionNote += " · resumed locally"
        } catch {
          sessionNote += " · local resume failed: \(error.localizedDescription)"
        }
      }
    }
    if sessionFailed { state = .error }
    return TagOutResult(repoPath: repoPath, state: state, detail: detail + sessionNote)
  }

  /// Ask the RUNNER for `git diff HEAD` on its workdir. The base was
  /// committed at tag-out, so this is clean by construction: .git
  /// internals never appear, paths are already a/b-relative, and
  /// untracked files show up via intent-to-add. No tar pipe, no
  /// relativize step, no volume-boundary gymnastics.
  private func fetchRemotePatch(repoPath: String, host: String) async throws -> Data {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    let base = (repoPath as NSString).lastPathComponent
    let workdir = "\(SyncEngine.remoteRepos)/\(base)"
    // Two separate calls: a bare && would split across the ssh boundary
    // and run git diff on the HOST instead of in the container.
    _ = try runShell(ssh, args: tagoutSSHOptions + [
      host,
      "docker exec -u tagout -w \(workdir) tagout-runner git add -A -N",
    ], timeout: 30)
    let out = try runShell(ssh, args: tagoutSSHOptions + [
      host,
      "docker exec -u tagout -w \(workdir) tagout-runner git diff HEAD --src-prefix=a/ --dst-prefix=b/ -- .",
    ], timeout: 30)
    return PatchEngine.stripExcludedHunks(out)
  }

  /// Cat one remote file to bytes (for conflict backups).
  func fetchRemoteFile(host: String, base: String, rel: String) throws -> Data {
    guard let ssh = which("ssh") else { throw ShellError.launchFailed("ssh not on PATH") }
    guard !rel.contains("\"") && !rel.contains("'") else {
      throw ShellError.launchFailed("path with quotes unsupported")
    }
    return try runShell(ssh, args: tagoutSSHOptions + [
      host,
      "docker exec tagout-runner cat \(SyncEngine.remoteRepos)/\(base)/\(rel)",
    ], timeout: 15)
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

/// Presents banners even when TagOut is the frontmost app. Without this,
/// macOS silently files foreground notifications into Notification
/// Center with no banner or sound — exactly the "test does nothing"
/// symptom when clicking Send test with Settings focused.
final class NotifDelegate: NSObject, UNUserNotificationCenterDelegate {
  static let shared = NotifDelegate()
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .sound, .list]
  }
}

enum Notify {
  /// Raw SPM binaries have no .app bundle, and UNUserNotificationCenter
  /// *crashes* (bundleProxyForCurrentProcess is nil) instead of failing
  /// gracefully. Gate everything on a real bundle; log-only otherwise.
  /// Phase 4 (proper Xcode .app target) removes this gate.
  static var enabled: Bool {
    Bundle.main.bundleURL.pathExtension == "app"
  }

  static func request() {
    UNUserNotificationCenter.current().delegate = NotifDelegate.shared
    guard enabled else {
      print("[TagOut] notifications unavailable (unbundled binary) — log-only mode")
      return
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
      print("[TagOut] notifications granted=\(granted)")
    }
  }

  enum Kind { case finished, attention }

  static func send(_ title: String, _ body: String, kind: Kind = .finished, force: Bool = false) {
    print("[TagOut] notify: \(title) — \(body)")
    guard enabled else { return }
    if !force {
      let d = UserDefaults(suiteName: "com.zhephree.tagout") ?? .standard
      switch kind {
      case .finished: guard d.object(forKey: "notifyOnFinish") as? Bool ?? true else { return }
      case .attention: guard d.object(forKey: "notifyOnAttention") as? Bool ?? true else { return }
      }
    }
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    UNUserNotificationCenter.current().add(req)
  }
}
