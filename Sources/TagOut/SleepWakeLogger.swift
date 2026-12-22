import AppKit
import Foundation
import IOKit
import IOKit.pwr_mgt

/// Holds a power assertion across tag-out so macOS doesn't suspend us
/// mid-push on lid close. willSleep alone buys almost nothing — without
/// this, the process freezes ~1s after the lid shuts and the queue dies
/// silently (no "tagOut finished" line, exactly what the first live
/// lid test showed). Released when the queue finishes or after 25s,
/// whichever comes first. Never blocks sleep indefinitely.
enum SleepHold {
  private static var id: IOPMAssertionID = 0
  private static let lock = NSLock()

  @discardableResult
  static func take(reason: String) -> Bool {
    lock.lock(); defer { lock.unlock() }
    if id != 0 { return true }
    var aid: IOPMAssertionID = 0
    let r = IOPMAssertionCreateWithName(
      kIOPMAssertionTypePreventSystemSleep as CFString,
      UInt32(kIOPMAssertionLevelOn),
      reason as CFString, &aid)
    guard r == kIOReturnSuccess else {
      print("[TagOut] sleep assertion DENIED (0x\(String(r, radix: 16))) — push races the lid")
      return false
    }
    id = aid
    print("[TagOut] sleep assertion held")
    DispatchQueue.global().asyncAfter(deadline: .now() + 25) { release() }
    return true
  }

  static func release() {
    lock.lock(); defer { lock.unlock() }
    if id != 0 {
      IOPMAssertionRelease(id)
      id = 0
      print("[TagOut] sleep assertion released")
    }
  }
}

/// Clamshell state from IOPMrootDomain (readable as a normal user, no
/// entitlements). There is no public notification for lid state changes, so
/// we read it at sleep/wake to tell a lid-close sleep from an idle/menu one.
enum Clamshell {
  /// nil when the clamshell property can't be read.
  static func state() -> (closed: Bool, causesSleep: Bool, lastSleepReason: String?)? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    func prop(_ key: String) -> Any? {
      guard let cf = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() else { return nil }
      return cf
    }
    func bool(_ key: String) -> Bool? {
      if let b = prop(key) as? Bool { return b }
      return (prop(key) as? NSNumber)?.boolValue
    }
    guard let closed = bool("AppleClamshellState") else { return nil }
    let reason = prop("Last Sleep Reason") as? String
    return (closed, bool("AppleClamshellCausesSleep") ?? false, reason)
  }
}

enum SleepWakeEvent: String {
  case launch, willSleep, didWake
}

final class SleepWakeLogger {
  static let shared = SleepWakeLogger()
  private var observers: [NSObjectProtocol] = []
  private let queue = DispatchQueue(label: "com.zhephree.tagout.sleepwake", qos: .utility)
  var onEvent: ((SleepWakeEvent) -> Void)?

  private var logURL: URL {
    let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Logs/TagOut", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("sleep-wake.log")
  }

  func start() {
    let center = NSWorkspace.shared.notificationCenter
    observers = [
      center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: nil) { [weak self] _ in
        self?.record(event: .willSleep)
      },
      center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
        self?.record(event: .didWake)
      }
    ]
    record(event: .launch)
  }

  func log(_ message: String) {
    queue.async { [weak self] in
      guard let self else { return }
      let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
      if let data = line.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: self.logURL.path) {
          if let handle = try? FileHandle(forWritingTo: self.logURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
          }
        } else {
          try? data.write(to: self.logURL)
        }
      }
      print("[TagOut] \(line)", terminator: "")
    }
  }

  private func record(event: SleepWakeEvent) {
    let start = Date()
    queue.async { [weak self] in
      self?.log(event.rawValue)
      let elapsed = Date().timeIntervalSince(start)
      print(String(format: "[TagOut] handler returned in %.3fs (budget ~15-30s)", elapsed))
    }
    onEvent?(event)
  }
}
