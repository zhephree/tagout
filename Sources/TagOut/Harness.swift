import Foundation

// MARK: - TagOut harness seam (Phase 2: OpenCode only, future: Claude/Codex)

/// A repo TagOut tracks. v1: local path allowlist, one entry per repo.
struct TrackedRepo: Identifiable, Hashable, Codable {
  var id: String { path }
  var path: String
}

/// Session state as TagOut sees it. Refined with live events in Phase 3.
enum SessionLiveness: String, Codable {
  case active   // no outcome yet — turn may still be running
  case done     // outcome recorded (succeeded / failed / interrupted)
}

struct HarnessSession: Identifiable, Hashable, Codable {
  var id: String
  var title: String
  var directory: String
  var liveness: SessionLiveness
  var updated: Date?
  /// Parent session id for subagent (child) sessions.
  var parentID: String? = nil
  /// Last turn-completion time. Stable under viewing (unlike `updated`),
  /// so it is what session-tree sync compares.
  var idle: Date? = nil
}

/// Per-repo tag state surfaced in the menu bar.
enum RepoTagState: String {
  case local
  case checking
  case taggingOut = "tagging out"
  case taggedOut = "tagged out"
  case skippedIdle = "idle, skipped"
  case skippedBudget = "budget, skipped"
  case error
}

protocol HarnessAdapter {
  var id: String { get } // "opencode"
  func sessions(in directory: String) async throws -> [HarnessSession]
  func allSessions() async throws -> [HarnessSession]
  func exportSession(id: String, in directory: String) async throws -> Data
  func importSession(data: Data, in directory: String) async throws
  func deleteSession(id: String, in directory: String) async throws
}

// MARK: - Shell helper (synchronous; call off-main)

/// One multiplexed ssh connection per tag-out: every ssh/rsync call reuses
/// the same handshake instead of paying ~0.25s per call (~9 calls per repo).
let tagoutSSHOptions = [
  "-o", "BatchMode=yes",
  "-o", "ConnectTimeout=10",
  "-o", "ControlMaster=auto",
  "-o", "ControlPath=/tmp/tagout-ssh-%C",
  "-o", "ControlPersist=60",
]

/// rsync's `-e` value: the same flags as tagoutSSHOptions, space-joined.
let tagoutSSHCommand = "ssh " + tagoutSSHOptions.joined(separator: " ")

enum ShellError: Error, LocalizedError {
  case launchFailed(String)
  case nonZero(Int32, String)
  case timedOut(String)
  case noOutput(String)

  var errorDescription: String? {
    switch self {
    case .launchFailed(let s): return "launch failed: \(s)"
    case .nonZero(let c, let s): return "exit \(c): \(s)"
    case .timedOut(let s): return "timed out: \(s)"
    case .noOutput(let s): return "no output: \(s)"
    }
  }
}

/// Run a binary synchronously, returning (stdout, exit code).
/// Launch failures and timeouts throw; plain non-zero exits are DATA
/// (e.g. `git diff --no-index` exits 1 when files differ — with the
/// diff on stdout). Must be called off the main thread.
func runShellStatus(
  _ executable: String,
  args: [String],
  cwd: String? = nil,
  timeout seconds: TimeInterval = 15
) throws -> (data: Data, err: String, status: Int32) {
  // NOTE: stdout goes to a temp file, not a Pipe. A Pipe's ~64KB buffer
  // deadlocks children that write more than that (e.g. session export
  // at 800KB+) because we only read after exit. Files don't block.
  let tmp = FileManager.default.temporaryDirectory
    .appendingPathComponent("tagout-\(UUID().uuidString).out")
  FileManager.default.createFile(atPath: tmp.path, contents: nil)
  defer { try? FileManager.default.removeItem(at: tmp) }
  let process = Process()
  process.executableURL = URL(fileURLWithPath: executable)
  process.arguments = args
  if let cwd { process.currentDirectoryURL = URL(fileURLWithPath: cwd) }
  let outHandle = try FileHandle(forWritingTo: tmp)
  let errPipe = Pipe()
  process.standardOutput = outHandle
  process.standardError = errPipe
  do { try process.run() } catch {
    throw ShellError.launchFailed("\(executable) \(error)")
  }
  let deadline = Date().addingTimeInterval(seconds)
  while process.isRunning {
    if Date() > deadline {
      process.terminate()
      throw ShellError.timedOut("\(executable) \(args.joined(separator: " "))")
    }
    Thread.sleep(forTimeInterval: 0.05)
  }
  try? outHandle.close()
  let out = (try? Data(contentsOf: tmp)) ?? Data()
  let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
  return (out, err, process.terminationStatus)
}

/// runShellStatus, but non-zero exits throw with stderr attached.
func runShell(
  _ executable: String,
  args: [String],
  cwd: String? = nil,
  timeout seconds: TimeInterval = 15
) throws -> Data {
  let (out, err, status) = try runShellStatus(executable, args: args, cwd: cwd, timeout: seconds)
  if status != 0 {
    throw ShellError.nonZero(status, err)
  }
  return out
}

func which(_ name: String) -> String? {
  if let hit = (try? runShell("/usr/bin/which", args: [name], timeout: 5))
    .flatMap({ String(data: $0, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) })
    .flatMap({ $0.isEmpty ? nil : $0 }) { return hit }
  // GUI apps (Finder/LaunchAgent) get a skeletal PATH without Homebrew dirs,
  // so fall back to well-known install locations before giving up.
  let fm = FileManager.default
  var dirs = ["/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/local/sbin", "/opt/local/bin"]
  if let home = ProcessInfo.processInfo.environment["HOME"] {
    dirs += [home + "/.local/bin", home + "/.cargo/bin", home + "/.magnitude/bin"]
  }
  for d in dirs {
    let p = d + "/" + name
    if fm.isExecutableFile(atPath: p) { return p }
  }
  return nil
}
