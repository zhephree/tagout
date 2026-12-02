import AppKit
import Foundation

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
