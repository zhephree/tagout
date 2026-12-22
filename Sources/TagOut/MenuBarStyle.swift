import SwiftUI
import AppKit

// Menu-bar extra palette and helpers (unchanged Graphite Console world).

enum Console {
  static let ground = Color(red: 0x23/255, green: 0x26/255, blue: 0x2b/255)
  static let panel = Color(red: 0x2a/255, green: 0x2e/255, blue: 0x34/255)
  static let seam = Color(red: 0x3a/255, green: 0x3f/255, blue: 0x46/255)
  static let ink = Color(red: 0xdd/255, green: 0xe1/255, blue: 0xe6/255)
  static let inkDim = Color(red: 0x9a/255, green: 0xa3/255, blue: 0xad/255)
  static let inkFaint = Color(red: 0x92/255, green: 0x9a/255, blue: 0xa4/255)
  static let action = Color(red: 0x7f/255, green: 0xb4/255, blue: 0xff/255)
  static let ok = Color(red: 0x7f/255, green: 0xd4/255, blue: 0x8a/255)
  static let warn = Color(red: 0xe5/255, green: 0xb5/255, blue: 0x67/255)
  static let bad = Color(red: 0xff/255, green: 0x8a/255, blue: 0x7a/255)
}

struct Lamp: View {
  var color: Color
  var body: some View {
    Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
  }
}

func stateLamp(_ state: RepoTagState) -> Color {
  switch state {
  case .error: return Console.bad
  case .skippedBudget: return Console.warn
  default: return Console.ok
  }
}

func stateInk(_ state: RepoTagState) -> Color {
  switch state {
  case .error: return Console.bad
  case .skippedBudget: return Console.warn
  default: return Console.inkDim
  }
}

/// VoiceOver announcement for async completions that land as plain Text.
func announce(_ message: String) {
  DispatchQueue.main.async {
    NSAccessibility.post(
      element: NSApp as Any,
      notification: .announcementRequested,
      userInfo: [.announcement: message]
    )
  }
}
