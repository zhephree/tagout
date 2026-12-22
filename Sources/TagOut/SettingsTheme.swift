import SwiftUI
import AppKit

// MARK: - Appearance-resolved tokens (follows the system light / dark setting)

extension Color {
  init(hex: UInt32, alpha: Double = 1) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xff) / 255,
      green: Double((hex >> 8) & 0xff) / 255,
      blue: Double(hex & 0xff) / 255,
      opacity: alpha
    )
  }
}

/// One colour that resolves for the current system light or dark appearance.
func dynamicColor(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) -> Color {
  Color(nsColor: NSColor(name: nil) { appearance in
    let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let hex = isDark ? dark : light
    let a = isDark ? darkAlpha : lightAlpha
    return NSColor(
      srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
      green: CGFloat((hex >> 8) & 0xff) / 255,
      blue: CGFloat(hex & 0xff) / 255,
      alpha: a
    )
  })
}

enum Theme {
  // Surfaces
  static let ground = dynamicColor(light: 0xF2F2F5, dark: 0x1C1C1E)
  static let sidebar = dynamicColor(light: 0xE8E8EC, dark: 0x2B2B2E)
  static let card = dynamicColor(light: 0xFFFFFF, dark: 0x28282B)
  static let cardBorder = dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.07)
  static let separator = dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.09)

  // Text
  static let text = dynamicColor(light: 0x1D1D1F, dark: 0xF5F5F7)
  static let textSecondary = dynamicColor(light: 0x515154, dark: 0xA1A1A6)
  static let textTertiary = dynamicColor(light: 0x636366, dark: 0x97979C)

  // Controls
  static let fieldFill = dynamicColor(light: 0xEFEFF2, dark: 0x303034)
  static let fieldBorder = dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.09)
  static let controlFill = dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.11)
  static let controlFillHover = dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.11, darkAlpha: 0.17)
  static let navSelection = dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.11)

  // Action and state
  static let accent = dynamicColor(light: 0x0B63D6, dark: 0x4DA3FF)
  static let accentFill = dynamicColor(light: 0x0B63D6, dark: 0x166BE4)
  static let accentFillHover = dynamicColor(light: 0x0957BE, dark: 0x1561D6)
  static let ok = dynamicColor(light: 0x1B7F39, dark: 0x30D158)
  static let warn = dynamicColor(light: 0x9B5A00, dark: 0xFFB340)
  static let destructive = dynamicColor(light: 0xC4271A, dark: 0xFF6961)
  static let destructiveFill = dynamicColor(light: 0xFF3B30, dark: 0xFF453A, lightAlpha: 0.10, darkAlpha: 0.16)
  static let brandRed = Color(hex: 0xB5341F)
}

// MARK: - Icon tiles

enum TilePalette {
  static let tagout = [Color(hex: 0xE0523B), Color(hex: 0xA32A18)]
  static let general = [Color(hex: 0x9AA0A8), Color(hex: 0x6B717B)]
  static let runner = [Color(hex: 0x35C6D4), Color(hex: 0x1B8A9E)]
  static let repositories = [Color(hex: 0x4FA3FF), Color(hex: 0x2E6FE6)]
  static let sync = [Color(hex: 0x4ED27A), Color(hex: 0x1DA555)]
  static let notifications = [Color(hex: 0xFF8A65), Color(hex: 0xEE463C)]
  static let diagnostics = [Color(hex: 0xB084FF), Color(hex: 0x7847DB)]
}

struct IconTile: View {
  var symbol: String
  var colors: [Color]
  var size: CGFloat = 28

  var body: some View {
    RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
      .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
      .overlay(
        RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
          .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
      )
      .overlay(
        Image(systemName: symbol)
          .font(.system(size: size * 0.48, weight: .semibold))
          .foregroundStyle(.white)
      )
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

struct MutedIconTile: View {
  var symbol: String
  var tint: Color = Theme.textSecondary
  var size: CGFloat = 30

  var body: some View {
    RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
      .fill(Theme.controlFill)
      .overlay(
        Image(systemName: symbol)
          .font(.system(size: size * 0.45, weight: .semibold))
          .foregroundStyle(tint)
      )
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

// MARK: - Buttons

enum PillKind {
  case primary, secondary, destructive, quiet
}

struct PillButtonStyle: ButtonStyle {
  var kind: PillKind = .secondary

  func makeBody(configuration: Configuration) -> some View {
    PillBody(configuration: configuration, kind: kind)
  }

  struct PillBody: View {
    let configuration: Configuration
    let kind: PillKind
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
      configuration.label
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1)
        .padding(.horizontal, kind == .quiet ? 9 : 14)
        .frame(minHeight: 30)
        .foregroundStyle(foreground)
        .background(Capsule().fill(background))
        .overlay(Capsule().strokeBorder(stroke, lineWidth: 1))
        .contentShape(Capsule())
        .opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1 : 0.45))
        .onHover { hovering = $0 }
    }

    private var foreground: Color {
      switch kind {
      case .primary: return .white
      case .secondary, .quiet: return Theme.text
      case .destructive: return Theme.destructive
      }
    }

    private var background: Color {
      switch kind {
      case .primary: return hovering ? Theme.accentFillHover : Theme.accentFill
      case .secondary: return hovering ? Theme.controlFillHover : Theme.controlFill
      case .destructive: return Theme.destructiveFill.opacity(hovering ? 1 : 0.75)
      case .quiet: return hovering ? Theme.controlFill : .clear
      }
    }

    private var stroke: Color {
      switch kind {
      case .secondary: return Theme.cardBorder
      default: return .clear
      }
    }
  }
}

struct IconActionButton: View {
  var systemName: String
  var tint: Color? = nil
  var label: String
  var action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(tint ?? Theme.textSecondary)
        .frame(width: 28, height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? Theme.controlFill : Color.clear))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .help(label)
    .accessibilityLabel(label)
  }
}

// MARK: - Cards and sections

struct SettingsCard<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) { content }
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
      .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardBorder, lineWidth: 1))
  }
}

struct CardRow<Content: View>: View {
  var vertical: CGFloat = 10
  @ViewBuilder var content: Content

  var body: some View {
    content
      .padding(.horizontal, 16)
      .padding(.vertical, vertical)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct RowDivider: View {
  var body: some View {
    Rectangle()
      .fill(Theme.separator)
      .frame(height: 1)
      .padding(.leading, 16)
  }
}

struct SectionBlock<Content: View>: View {
  var title: String
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(Theme.text)
        .padding(.leading, 12)
      content
    }
  }
}

// MARK: - Rows and controls

struct ToggleRow: View {
  var title: String
  var subtitle: String? = nil
  @Binding var isOn: Bool

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(Theme.text)
        if let subtitle {
          Text(subtitle)
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 8)
      Toggle("", isOn: $isOn)
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel(title)
    }
  }
}

struct ChromeField: View {
  var placeholder: String
  @Binding var text: String
  var mono: Bool = false
  var axLabel: String? = nil
  var onSubmit: (() -> Void)? = nil
  @FocusState private var focused: Bool

  var body: some View {
    TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.textTertiary))
      .textFieldStyle(.plain)
      .font(.system(size: 13, weight: .medium, design: mono ? .monospaced : .default))
      .foregroundStyle(Theme.text)
      .focused($focused)
      .accessibilityLabel(axLabel ?? placeholder)
      .padding(.horizontal, 10)
      .frame(height: 32)
      .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.fieldFill))
      .overlay(
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(focused ? Theme.accent : Theme.fieldBorder, lineWidth: focused ? 1.5 : 1)
      )
      .onSubmit { onSubmit?() }
  }
}

struct SearchField: View {
  @Binding var text: String
  @FocusState private var focused: Bool

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Theme.textTertiary)
      TextField("", text: $text, prompt: Text("Search Settings").foregroundStyle(Theme.textTertiary))
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(Theme.text)
        .focused($focused)
        .accessibilityLabel("Search Settings")
      if !text.isEmpty {
        Button { text = "" } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12))
            .foregroundStyle(Theme.textTertiary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Clear search")
      }
    }
    .padding(.horizontal, 9)
    .frame(height: 30)
    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.fieldFill))
    .overlay(
      RoundedRectangle(cornerRadius: 8, style: .continuous)
        .strokeBorder(focused ? Theme.accent : Theme.fieldBorder, lineWidth: focused ? 1.5 : 1)
    )
  }
}

struct StatusBadge: View {
  var text: String
  var color: Color

  var body: some View {
    Text(text)
      .font(.system(size: 11, weight: .semibold, design: .monospaced))
      .foregroundStyle(color)
      .padding(.horizontal, 8)
      .frame(height: 20)
      .background(Capsule().fill(color.opacity(0.14)))
  }
}

struct ChevronPill: View {
  var canBack: Bool
  var canForward: Bool
  var back: () -> Void
  var forward: () -> Void

  var body: some View {
    HStack(spacing: 0) {
      chevron("chevron.left", enabled: canBack, help: "Back", action: back)
      Rectangle().fill(Theme.separator).frame(width: 1, height: 16)
      chevron("chevron.right", enabled: canForward, help: "Forward", action: forward)
    }
    .frame(height: 30)
    .background(Capsule().fill(Theme.controlFill))
    .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 1))
  }

  private func chevron(_ symbol: String, enabled: Bool, help: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(enabled ? Theme.text : Theme.textTertiary.opacity(0.45))
        .frame(width: 34, height: 30)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!enabled)
    .help(help)
    .accessibilityLabel(help)
  }
}

/// Per-repo tag state in the native palette.
func stateTone(_ state: RepoTagState) -> Color {
  switch state {
  case .error: return Theme.destructive
  case .skippedBudget: return Theme.warn
  default: return Theme.ok
  }
}
