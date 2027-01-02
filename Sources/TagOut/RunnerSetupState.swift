import Foundation

// MARK: - Runner setup state and model.

enum RunnerOptionalTool: String, Identifiable {
  case glab
  case tea
  case mise

  var id: String { rawValue }

  var title: String {
    switch self {
    case .glab: return "GitLab CLI"
    case .tea: return "Forgejo CLI"
    case .mise: return "mise"
    }
  }

  var symbol: String {
    switch self {
    case .glab, .tea: return "chevron.left.forwardslash.chevron.right"
    case .mise: return "wrench.and.screwdriver"
    }
  }
}

struct RunnerHostProbe: Equatable, Sendable {
  var osName: String
  var osID: String
  var osVersion: String
  var arch: String
  var systemd: Bool
  var user: String
  var isRoot: Bool
  var dockerInstalled: Bool
  var dockerVersion: String
  var composeInstalled: Bool
  var dockerGroup: Bool
  var dockerUsable: Bool
  var sudoNopass: Bool
  var tailscaleInstalled: Bool
  var tailscaleIP: String
  var runnerInstalled: Bool
  var serviceActive: Bool
  var containerRunning: Bool
  var opencodeVersion: String
  var authConfigured: Bool
  var ghInstalled: Bool
  var ghAuthenticated: Bool
  var ghGitConfigured: Bool
  var glabInstalled: Bool
  var glabAuthenticated: Bool
  var teaInstalled: Bool
  var teaAuthenticated: Bool
  var miseInstalled: Bool
  var gitIdentityConfigured: Bool
  var gitUserName: String
  var gitUserEmail: String
  var jqInstalled: Bool
  var yqInstalled: Bool
  var fdInstalled: Bool
  var rgInstalled: Bool

  var missingUtilities: [String] {
    var missing: [String] = []
    if !jqInstalled { missing.append("jq") }
    if !yqInstalled { missing.append("yq") }
    if !fdInstalled { missing.append("fd") }
    if !rgInstalled { missing.append("rg") }
    return missing
  }

  var utilitiesReady: Bool { missingUtilities.isEmpty }

  static let supportedIDs: Set<String> = [
    "debian", "ubuntu", "fedora", "rhel", "centos", "rocky", "almalinux",
  ]

  var supportedOS: Bool { Self.supportedIDs.contains(osID.lowercased()) }
  var tailnetJoined: Bool { !tailscaleIP.isEmpty }
  var hasPrivilege: Bool { !isRoot && sudoNopass }
  var needsPrereqs: Bool { !tailscaleInstalled || !dockerInstalled || !composeInstalled }
  var canPrepare: Bool { supportedOS && systemd && hasPrivilege && needsPrereqs }
  var canInstall: Bool {
    supportedOS && systemd && hasPrivilege && tailscaleInstalled && tailnetJoined
      && dockerUsable && composeInstalled
  }
  var ready: Bool { runnerInstalled && containerRunning && authConfigured }

  var summary: String {
    var bits: [String] = []
    if !osName.isEmpty { bits.append(osName) }
    if !arch.isEmpty { bits.append(arch) }
    bits.append(systemd ? "systemd" : "no systemd")
    bits.append("SSH user \(user)")
    return bits.joined(separator: " · ")
  }

  init?(output: String) {
    var values: [String: String] = [:]
    for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
      guard let eq = line.firstIndex(of: "=") else { continue }
      values[String(line[..<eq])] = String(line[line.index(after: eq)...])
    }
    guard values["os_id"] != nil else { return nil }
    func text(_ key: String) -> String { values[key] ?? "" }
    func flag(_ key: String) -> Bool { values[key] == "yes" }

    osName = text("os_name")
    osID = text("os_id")
    osVersion = text("os_version")
    arch = text("arch")
    systemd = flag("systemd")
    user = text("user")
    isRoot = flag("is_root")
    dockerInstalled = flag("docker_installed")
    dockerVersion = text("docker_version")
    composeInstalled = flag("compose_installed")
    dockerGroup = flag("docker_group")
    dockerUsable = flag("docker_usable")
    sudoNopass = flag("sudo_nopass")
    tailscaleInstalled = flag("tailscale_installed")
    tailscaleIP = text("tailscale_ip")
    runnerInstalled = flag("runner_installed")
    serviceActive = flag("service_active")
    containerRunning = flag("container_running")
    opencodeVersion = text("opencode_version")
    authConfigured = flag("auth_configured")
    ghInstalled = flag("gh_installed")
    ghAuthenticated = flag("gh_authenticated")
    ghGitConfigured = flag("gh_git_configured")
    glabInstalled = flag("glab_installed")
    glabAuthenticated = flag("glab_authenticated")
    teaInstalled = flag("tea_installed")
    teaAuthenticated = flag("tea_authenticated")
    miseInstalled = flag("mise_installed")
    gitIdentityConfigured = flag("git_identity_configured")
    gitUserName = text("git_user_name")
    gitUserEmail = text("git_user_email")
    jqInstalled = flag("jq_installed")
    yqInstalled = flag("yq_installed")
    fdInstalled = flag("fd_installed")
    rgInstalled = flag("rg_installed")
  }
}

enum RunnerSetupActivity: Equatable {
  case preparing
  case installing
  case installingTool(RunnerOptionalTool)

  var label: String {
    switch self {
    case .preparing: return "Installing Tailscale and Docker…"
    case .installing: return "Uploading and building the runner…"
    case .installingTool(let tool): return "Installing \(tool.title)…"
    }
  }
}

enum RunnerSetupError: LocalizedError {
  case invalidHost(String)
  case missingTool(String)
  case missingRunnerFiles
  case commandFailed(String, String?)

  var errorDescription: String? {
    switch self {
    case .invalidHost(let message): return message
    case .missingTool(let tool): return "\(tool) is not available on this Mac."
    case .missingRunnerFiles: return "Runner files are missing from this build."
    case .commandFailed(let message, _): return message
    }
  }

  var detail: String? {
    if case .commandFailed(_, let detail) = self { return detail }
    return nil
  }
}

@MainActor
final class RunnerSetupModel: ObservableObject {
  @Published private(set) var host = ""
  @Published private(set) var probe: RunnerHostProbe?
  @Published private(set) var magicDNS: String?
  @Published private(set) var checking = false
  @Published private(set) var busy: RunnerSetupActivity?
  @Published private(set) var error: String?
  @Published private(set) var errorDetail: String?
  @Published private(set) var notice: String?

  private var loaded = false

  var target: String { host.trimmingCharacters(in: .whitespacesAndNewlines) }
  var isBusy: Bool { checking || busy != nil }
  var canCheck: Bool { !isBusy && !target.isEmpty }

  var authCommand: String {
    "ssh -t \(target) 'docker exec -it -u tagout tagout-runner opencode auth login opencode-go'"
  }
  var ghAuthCommand: String {
    "ssh -t \(target) 'docker exec -it -u tagout tagout-runner gh auth login --hostname github.com --git-protocol https --web'"
  }
  var ghSetupGitCommand: String {
    "ssh \(target) 'docker exec -u tagout tagout-runner gh auth setup-git'"
  }
  var glabAuthCommand: String {
    "ssh -t \(target) 'docker exec -it -u tagout tagout-runner glab auth login --hostname gitlab.com --web'"
  }
  var teaLoginCommand: String {
    "ssh -t \(target) 'docker exec -it -u tagout tagout-runner tea login add'"
  }
  var gitNameCommand: String {
    "ssh \(target) \"docker exec -u tagout tagout-runner git config --global user.name 'Your Name'\""
  }
  var gitEmailCommand: String {
    "ssh \(target) \"docker exec -u tagout tagout-runner git config --global user.email 'you@example.com'\""
  }
  var tailscaleCommand: String {
    "ssh -t \(target) 'sudo tailscale up'"
  }

  private var hostOnly: String {
    if let at = host.firstIndex(of: "@") {
      return String(host[host.index(after: at)...])
    }
    return host
  }

  var shouldOfferMagicDNS: Bool {
    guard let dns = magicDNS else { return false }
    return hostOnly.lowercased() != dns.lowercased()
  }

  func load(host: String) {
    guard !isBusy else { return }
    let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
    if !loaded || self.host != trimmed {
      self.host = trimmed
      probe = nil
      magicDNS = nil
      notice = nil
      error = nil
      errorDetail = nil
    }
    loaded = true
  }

  func updateHost(_ value: String) {
    guard value != host else { return }
    host = value
    probe = nil
    magicDNS = nil
    notice = nil
    error = nil
    errorDetail = nil
  }

  func applyMagicDNS() {
    guard let dns = magicDNS else { return }
    if let at = host.firstIndex(of: "@") {
      host = String(host[..<at]) + "@" + dns
    } else {
      host = dns
    }
    probe = nil
    magicDNS = nil
    notice = nil
    error = nil
    errorDetail = nil
  }

  func check() async {
    guard !isBusy else { return }
    do {
      let target = try RunnerSetupService.validateHost(host)
      checking = true
      error = nil
      errorDetail = nil
      notice = nil
      let newProbe = try await Task.detached { try RunnerSetupService.probe(host: target) }.value
      host = target
      probe = newProbe
      if newProbe.tailscaleInstalled && newProbe.tailnetJoined {
        magicDNS = try? await Task.detached { try RunnerSetupService.magicDNS(host: target) }.value
      } else {
        magicDNS = nil
      }
      notice = "Server reachable."
      checking = false
    } catch {
      checking = false
      setError(error)
    }
  }

  func prepare() async {
    guard busy == nil, !checking, let current = probe, current.canPrepare else { return }
    do {
      let target = try RunnerSetupService.validateHost(host)
      busy = .preparing
      error = nil
      errorDetail = nil
      notice = nil
      _ = try await Task.detached { try RunnerSetupService.prepare(host: target) }.value
      busy = nil
      await check()
      if error == nil {
        notice = "Tailscale and Docker installed. Join the tailnet next."
      }
    } catch {
      busy = nil
      setError(error)
    }
  }

  func install() async {
    guard busy == nil, !checking, let current = probe, current.canInstall else { return }
    do {
      let target = try RunnerSetupService.validateHost(host)
      busy = .installing
      error = nil
      errorDetail = nil
      notice = nil
      _ = try await Task.detached { try RunnerSetupService.install(host: target) }.value
      busy = nil
      await check()
      if error == nil {
        notice = "Runner deployed. Check the service below."
      }
    } catch {
      busy = nil
      setError(error)
    }
  }

  func installTool(_ tool: RunnerOptionalTool) async {
    guard busy == nil, !checking, let current = probe, current.containerRunning else { return }
    do {
      let target = try RunnerSetupService.validateHost(host)
      busy = .installingTool(tool)
      error = nil
      errorDetail = nil
      notice = nil
      _ = try await Task.detached { try RunnerSetupService.installTool(host: target, tool: tool) }.value
      busy = nil
      await check()
      if error == nil {
        notice = "\(tool.title) installed."
      }
    } catch {
      busy = nil
      setError(error)
    }
  }

  private func setError(_ error: Error) {
    if let setup = error as? RunnerSetupError {
      self.error = setup.errorDescription ?? setup.localizedDescription
      self.errorDetail = setup.detail
    } else {
      self.error = error.localizedDescription
      self.errorDetail = nil
    }
    self.notice = nil
  }
}
