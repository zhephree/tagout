import SwiftUI
import AppKit

// MARK: - Settings window: native macOS idiom at Rex + System Settings craft.
// System light/dark; sidebar with search + icon tiles, grouped rounded panels.

enum SettingsPage: String, CaseIterable, Identifiable {
  case general, runner, repositories, sync, notifications, diagnostics
  var id: String { rawValue }
  var title: String {
    switch self {
    case .general: return "General"
    case .runner: return "Runner"
    case .repositories: return "Repositories"
    case .sync: return "Sync"
    case .notifications: return "Notifications"
    case .diagnostics: return "Diagnostics"
    }
  }
  var icon: String {
    switch self {
    case .general: return "gearshape.fill"
    case .runner: return "server.rack"
    case .repositories: return "folder.fill"
    case .sync: return "arrow.left.arrow.right"
    case .notifications: return "bell.fill"
    case .diagnostics: return "stethoscope"
    }
  }
  var tile: [Color] {
    switch self {
    case .general: return TilePalette.general
    case .runner: return TilePalette.runner
    case .repositories: return TilePalette.repositories
    case .sync: return TilePalette.sync
    case .notifications: return TilePalette.notifications
    case .diagnostics: return TilePalette.diagnostics
    }
  }
  var keywords: [String] {
    switch self {
    case .general:
      return ["runner", "host", "ssh", "connection", "test", "trigger", "sleep", "lid", "login", "launch", "battery", "guard", "defaults"]
    case .runner:
      return ["runner", "setup", "install", "wizard", "server", "tailscale", "docker", "ssh", "linux", "debian", "ubuntu", "fedora", "rhel", "systemd", "credentials", "auth"]
    case .repositories:
      return ["repo", "repos", "folder", "folders", "watched", "add", "drop", "drag", "scan", "suggestions", "handoff", "warm", "flame"]
    case .sync:
      return ["sync", "budget", "seconds", "lid", "exclusions", "excludes", "gitignore", "pattern", "policy", "conflicts", "secrets", "direction"]
    case .notifications:
      return ["notifications", "permission", "pings", "finished", "conflicts", "errors", "test", "bell"]
    case .diagnostics:
      return ["diagnostics", "log", "logs", "sleep", "wake", "reset", "about", "version", "bundle", "readme", "help", "staged", "clear", "reveal"]
    }
  }
  func matches(_ query: String) -> Bool {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    guard !q.isEmpty else { return true }
    if title.lowercased().contains(q) { return true }
    return keywords.contains { $0.contains(q) }
  }
}

struct SettingsView: View {
  @ObservedObject var store: RepoStore
  @State private var page: SettingsPage = .general
  @State private var history: [SettingsPage] = [.general]
  @State private var historyIndex = 0
  @State private var query = ""

  var body: some View {
    HStack(spacing: 0) {
      SettingsSidebar(store: store, page: page, query: $query, onSelect: navigate)
        .frame(width: 220)
      detail
    }
    .frame(minWidth: 760, idealWidth: 760, maxWidth: 760, minHeight: 520, idealHeight: 520, maxHeight: .infinity)
    .background(Theme.ground)
    .tint(Theme.accentFill)
    .background(WindowConfigurator())
    .ignoresSafeArea()
  }

  private var detail: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 14) {
        ChevronPill(
          canBack: historyIndex > 0,
          canForward: historyIndex < history.count - 1,
          back: goBack,
          forward: goForward
        )
        Text(page.title)
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(Theme.text)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 26)
      .padding(.top, 12)
      .padding(.bottom, 6)

      Group {
        switch page {
        case .general: GeneralPane(store: store)
        case .runner: RunnerSetupPane(store: store, openRepositories: { navigate(.repositories) })
        case .repositories: ReposPane(store: store)
        case .sync: SyncPane()
        case .notifications: NotificationsPane()
        case .diagnostics: DiagnosticsPane(store: store, openRunnerSetup: { navigate(.runner) })
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Theme.ground)
  }

  private func navigate(_ p: SettingsPage) {
    guard p != page else { return }
    if historyIndex < history.count - 1 {
      history.removeSubrange((historyIndex + 1)...)
    }
    history.append(p)
    historyIndex = history.count - 1
    page = p
  }

  private func goBack() {
    guard historyIndex > 0 else { return }
    historyIndex -= 1
    page = history[historyIndex]
  }

  private func goForward() {
    guard historyIndex < history.count - 1 else { return }
    historyIndex += 1
    page = history[historyIndex]
  }
}

// MARK: - Sidebar

private struct SettingsSidebar: View {
  @ObservedObject var store: RepoStore
  var page: SettingsPage
  @Binding var query: String
  var onSelect: (SettingsPage) -> Void

  private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

  /// What the rail says under the app name: the live work state, otherwise
  /// where the handoff goes (the saved runner host, or local staging).
  private var statusSubtitle: String {
    if store.isWorking { return store.aggregate }
    if store.aggregate.hasPrefix("Attention") { return store.aggregate }
    let host = store.runnerHost.trimmingCharacters(in: .whitespacesAndNewlines)
    return host.isEmpty ? "Local staging" : "Runner: \(host)"
  }
  private var results: [SettingsPage] { SettingsPage.allCases.filter { $0.matches(trimmedQuery) } }

  private static var appVersion: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SearchField(text: $query)
        .padding(.horizontal, 12)
        .padding(.top, 48)

      HStack(spacing: 10) {
        IconTile(symbol: "tag.fill", colors: TilePalette.tagout, size: 32)
        VStack(alignment: .leading, spacing: 0) {
          Text("TagOut")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.text)
          Text(statusSubtitle)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14)
      .padding(.top, 14)
      .padding(.bottom, 10)

      if !trimmedQuery.isEmpty {
        if results.isEmpty {
          Text("No Results")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        } else {
          VStack(spacing: 3) {
            ForEach(results) { p in
              SidebarRow(page: p, selected: page == p) {
                onSelect(p)
                query = ""
              }
            }
          }
          .padding(.horizontal, 8)
          .padding(.top, 4)
        }
        Spacer(minLength: 0)
      } else {
        VStack(spacing: 3) {
          ForEach(SettingsPage.allCases.filter { $0 != .diagnostics }) { p in
            SidebarRow(page: p, selected: page == p) { onSelect(p) }
          }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        Spacer(minLength: 0)
        VStack(spacing: 3) {
          SidebarRow(page: .diagnostics, selected: page == .diagnostics) { onSelect(.diagnostics) }
        }
        .padding(.horizontal, 8)
        Text("Version \(Self.appVersion)")
          .font(.system(size: 11, design: .monospaced))
          .monospacedDigit()
          .foregroundStyle(Theme.textTertiary)
          .frame(maxWidth: .infinity)
          .padding(.top, 12)
          .padding(.bottom, 12)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Theme.sidebar)
  }
}

private struct SidebarRow: View {
  var page: SettingsPage
  var selected: Bool
  var action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        IconTile(symbol: page.icon, colors: page.tile, size: 28)
        Text(page.title)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Theme.text)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 8)
      .frame(height: 40)
      .background(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(selected ? Theme.navSelection : (hovering ? Theme.navSelection.opacity(0.6) : Color.clear))
      )
      .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

// MARK: - Window chrome

/// Lets the content run under a transparent title bar so the traffic lights
/// sit in the sidebar, like System Settings and Rex. SwiftUI's Settings scene
/// re-asserts the standard title bar on window updates, so re-apply there.
final class WindowChromeView: NSView {
  private var clearedInitialFocus = false
  private var raisedForCurrentShowing = false

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard let w = window else { return }
    apply()
    DispatchQueue.main.async { [weak self, weak w] in
      self?.apply()
      self?.bringToFrontIfNeeded()
      guard let w, let self, !self.clearedInitialFocus else { return }
      self.clearedInitialFocus = true
      w.makeFirstResponder(nil)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(windowChanged),
      name: NSWindow.didUpdateNotification, object: w
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(windowChanged),
      name: NSWindow.didBecomeKeyNotification, object: w
    )
  }

  @objc private func windowChanged() {
    apply()
    bringToFrontIfNeeded()
  }

  /// The app is an LSUIElement menu-bar agent, so a window opened from the
  /// menu bar otherwise lands behind the frontmost app. Activate and raise
  /// the window whenever it becomes visible.
  private func bringToFrontIfNeeded() {
    guard let w = window else { return }
    guard w.isVisible else {
      raisedForCurrentShowing = false
      return
    }
    guard !raisedForCurrentShowing else { return }
    raisedForCurrentShowing = true
    NSApp.activate(ignoringOtherApps: true)
    w.makeKeyAndOrderFront(nil)
  }

  private func apply() {
    guard let w = window else { return }
    if !w.styleMask.contains(.fullSizeContentView) { w.styleMask.insert(.fullSizeContentView) }
    if !w.titlebarAppearsTransparent { w.titlebarAppearsTransparent = true }
    if w.titleVisibility != .hidden { w.titleVisibility = .hidden }
    if w.titlebarSeparatorStyle != .none { w.titlebarSeparatorStyle = .none }
    w.isMovableByWindowBackground = true
  }
}

struct WindowConfigurator: NSViewRepresentable {
  func makeNSView(context: Context) -> WindowChromeView { WindowChromeView() }
  func updateNSView(_ nsView: WindowChromeView, context: Context) {}
}
