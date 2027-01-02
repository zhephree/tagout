import Foundation

// MARK: - Runner setup: probe, upload, and install over Tailscale SSH.

enum RunnerSetupService {
  private static let sshBase = [
    "-o", "BatchMode=yes",
    "-o", "ConnectTimeout=10",
    "-o", "ServerAliveInterval=15",
    "-o", "ServerAliveCountMax=3",
  ]

  private static let probeScript = """
  set -u
  os_name=unknown
  os_id=unknown
  os_version=""
  if [ -r /etc/os-release ]; then
    . /etc/os-release
    os_name="${PRETTY_NAME:-${NAME:-unknown}}"
    os_id="${ID:-unknown}"
    os_version="${VERSION_ID:-${VERSION_CODENAME:-}}"
  fi
  arch="$(uname -m 2>/dev/null || printf unknown)"
  systemd=no
  [ -d /run/systemd/system ] && systemd=yes
  user="$(id -un 2>/dev/null || printf unknown)"
  is_root=no
  [ "$(id -u 2>/dev/null || printf 1)" = "0" ] && is_root=yes
  docker_installed=no
  command -v docker >/dev/null 2>&1 && docker_installed=yes
  docker_version=""
  if [ "$docker_installed" = yes ]; then
    docker_version="$(docker --version 2>/dev/null | head -n1 || true)"
  fi
  compose_installed=no
  if [ "$docker_installed" = yes ] && docker compose version >/dev/null 2>&1; then
    compose_installed=yes
  fi
  docker_group=no
  id -nG 2>/dev/null | tr ' ' '\\n' | grep -qx docker && docker_group=yes
  docker_usable=no
  if [ "$docker_installed" = yes ] && docker info >/dev/null 2>&1; then
    docker_usable=yes
  fi
  sudo_nopass=no
  if [ "$is_root" = yes ]; then
    sudo_nopass=yes
  elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    sudo_nopass=yes
  fi
  tailscale_installed=no
  command -v tailscale >/dev/null 2>&1 && tailscale_installed=yes
  tailscale_ip=""
  if [ "$tailscale_installed" = yes ]; then
    tailscale_ip="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
  fi
  runner_installed=no
  [ -f /opt/tagout/runner/docker-compose.yml ] && runner_installed=yes
  service_active=no
  if [ "$systemd" = yes ]; then
    systemctl is-active --quiet tagout-runner 2>/dev/null && service_active=yes
  fi
  container_running=no
  opencode_version=""
  auth_configured=no
  gh_installed=no
  gh_authenticated=no
  gh_git_configured=no
  glab_installed=no
  glab_authenticated=no
  tea_installed=no
  tea_authenticated=no
  mise_installed=no
  git_identity_configured=no
  git_user_name=""
  git_user_email=""
  jq_installed=no
  yq_installed=no
  fd_installed=no
  rg_installed=no
  if [ "$docker_usable" = yes ] && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx tagout-runner; then
    container_running=yes
    opencode_version="$(docker exec -u tagout tagout-runner opencode --version 2>/dev/null | head -n1 || true)"
    auth="$(docker exec -u tagout tagout-runner opencode auth list 2>/dev/null || true)"
    if printf '%s\\n' "$auth" | grep -Eqi 'stored|environment'; then
      auth_configured=yes
    fi
    if docker exec -u tagout tagout-runner gh --version >/dev/null 2>&1; then
      gh_installed=yes
      if docker exec -u tagout tagout-runner gh auth status >/dev/null 2>&1; then
        gh_authenticated=yes
      fi
    fi
    gh_cred="$(docker exec -u tagout tagout-runner git config --global --get-regexp '^credential\\..*\\.helper$' 2>/dev/null || true)"
    if printf '%s\\n' "$gh_cred" | grep -q 'gh auth git-credential'; then
      gh_git_configured=yes
    fi
    git_user_name="$(docker exec -u tagout tagout-runner git config --global user.name 2>/dev/null || true)"
    git_user_email="$(docker exec -u tagout tagout-runner git config --global user.email 2>/dev/null || true)"
    if [ -n "$git_user_name" ] && [ -n "$git_user_email" ]; then
      git_identity_configured=yes
    fi
    if docker exec -u tagout tagout-runner glab --version >/dev/null 2>&1; then
      glab_installed=yes
      if docker exec -u tagout tagout-runner glab auth status >/dev/null 2>&1; then
        glab_authenticated=yes
      fi
    fi
    if docker exec -u tagout tagout-runner tea --version >/dev/null 2>&1; then
      tea_installed=yes
      if docker exec -u tagout tagout-runner sh -c 'grep -qE "^[[:space:]]*- name:" "$HOME/.config/tea/config.yml"' >/dev/null 2>&1; then
        tea_authenticated=yes
      fi
    fi
    if docker exec -u tagout tagout-runner mise --version >/dev/null 2>&1; then
      mise_installed=yes
    fi
    if docker exec -u tagout tagout-runner sh -c 'command -v jq >/dev/null 2>&1'; then jq_installed=yes; fi
    if docker exec -u tagout tagout-runner sh -c 'command -v yq >/dev/null 2>&1'; then yq_installed=yes; fi
    if docker exec -u tagout tagout-runner sh -c 'command -v fd >/dev/null 2>&1'; then fd_installed=yes; fi
    if docker exec -u tagout tagout-runner sh -c 'command -v rg >/dev/null 2>&1'; then rg_installed=yes; fi
  fi
  printf 'os_name=%s\\n' "$os_name"
  printf 'os_id=%s\\n' "$os_id"
  printf 'os_version=%s\\n' "$os_version"
  printf 'arch=%s\\n' "$arch"
  printf 'systemd=%s\\n' "$systemd"
  printf 'user=%s\\n' "$user"
  printf 'is_root=%s\\n' "$is_root"
  printf 'docker_installed=%s\\n' "$docker_installed"
  printf 'docker_version=%s\\n' "$docker_version"
  printf 'compose_installed=%s\\n' "$compose_installed"
  printf 'docker_group=%s\\n' "$docker_group"
  printf 'docker_usable=%s\\n' "$docker_usable"
  printf 'sudo_nopass=%s\\n' "$sudo_nopass"
  printf 'tailscale_installed=%s\\n' "$tailscale_installed"
  printf 'tailscale_ip=%s\\n' "$tailscale_ip"
  printf 'runner_installed=%s\\n' "$runner_installed"
  printf 'service_active=%s\\n' "$service_active"
  printf 'container_running=%s\\n' "$container_running"
  printf 'opencode_version=%s\\n' "$opencode_version"
  printf 'auth_configured=%s\\n' "$auth_configured"
  printf 'gh_installed=%s\\n' "$gh_installed"
  printf 'gh_authenticated=%s\\n' "$gh_authenticated"
  printf 'gh_git_configured=%s\\n' "$gh_git_configured"
  printf 'glab_installed=%s\\n' "$glab_installed"
  printf 'glab_authenticated=%s\\n' "$glab_authenticated"
  printf 'tea_installed=%s\\n' "$tea_installed"
  printf 'tea_authenticated=%s\\n' "$tea_authenticated"
  printf 'mise_installed=%s\\n' "$mise_installed"
  printf 'git_identity_configured=%s\\n' "$git_identity_configured"
  printf 'git_user_name=%s\\n' "$git_user_name"
  printf 'git_user_email=%s\\n' "$git_user_email"
  printf 'jq_installed=%s\\n' "$jq_installed"
  printf 'yq_installed=%s\\n' "$yq_installed"
  printf 'fd_installed=%s\\n' "$fd_installed"
  printf 'rg_installed=%s\\n' "$rg_installed"
  """

  static func validateHost(_ raw: String) throws -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      throw RunnerSetupError.invalidHost("Enter the server's SSH target, such as geoff@homeserver or a MagicDNS name.")
    }
    guard trimmed.count <= 255, !trimmed.hasPrefix("-") else {
      throw RunnerSetupError.invalidHost("That SSH target is not valid.")
    }
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-@:[]")
    guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
      throw RunnerSetupError.invalidHost("Use a hostname or user@hostname without spaces or punctuation.")
    }
    let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
    guard parts.count <= 2, parts.allSatisfy({ !$0.isEmpty }) else {
      throw RunnerSetupError.invalidHost("Use one @ at most: user@hostname or hostname.")
    }
    return trimmed
  }

  static func localRunnerDirectory() throws -> URL {
    let fm = FileManager.default
    var candidates: [URL] = []
    if let resources = Bundle.main.resourceURL {
      candidates.append(resources.appendingPathComponent("runner"))
    }
    candidates.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("runner"))
    let executable = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
    var dir = executable.deletingLastPathComponent()
    for _ in 0..<5 {
      candidates.append(dir.appendingPathComponent("runner"))
      dir = dir.deletingLastPathComponent()
    }
    for candidate in candidates {
      if fm.fileExists(atPath: candidate.appendingPathComponent("deploy-runner.sh").path) {
        return candidate
      }
    }
    throw RunnerSetupError.missingRunnerFiles
  }

  static func probe(host: String) throws -> RunnerHostProbe {
    let encoded = Data(probeScript.utf8).base64EncodedString()
    let command = "printf '%s' '\(encoded)' | base64 -d | sh"
    let output = try runRemote(
      host: host, command: command, timeout: 30,
      failure: "Could not check the server."
    )
    guard let probe = RunnerHostProbe(output: output) else {
      throw RunnerSetupError.commandFailed("The server returned an unexpected check result.", clip(output))
    }
    return probe
  }

  static func magicDNS(host: String) throws -> String? {
    let output = try runRemote(
      host: host, command: "tailscale status --json", timeout: 15,
      failure: "Could not read the Tailscale name."
    )
    guard let data = output.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data),
          let root = object as? [String: Any],
          let selfInfo = root["Self"] as? [String: Any],
          let raw = selfInfo["DNSName"] as? String
    else { return nil }
    let name = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    return name.isEmpty ? nil : name
  }

  static func prepare(host: String) throws -> String {
    let remote = try uploadRunner(host: host)
    defer { _ = try? runRemote(host: host, command: "rm -rf \(remote)", timeout: 15, failure: "") }
    return try runRemote(
      host: host, command: "sudo -n bash \(remote)/setup-runner.sh", timeout: 300,
      failure: "Could not install Tailscale and Docker."
    )
  }

  static func install(host: String) throws -> String {
    let remote = try uploadRunner(host: host)
    defer { _ = try? runRemote(host: host, command: "rm -rf \(remote)", timeout: 15, failure: "") }
    return try runRemote(
      host: host, command: "sudo -n bash \(remote)/deploy-runner.sh", timeout: 600,
      failure: "Could not install the runner."
    )
  }

  static func installTool(host: String, tool: RunnerOptionalTool) throws -> String {
    let remote = try uploadRunner(host: host)
    defer { _ = try? runRemote(host: host, command: "rm -rf \(remote)", timeout: 15, failure: "") }
    return try runRemote(
      host: host, command: "bash \(remote)/install-tool.sh \(tool.rawValue)", timeout: 300,
      failure: "Could not install \(tool.title)."
    )
  }

  private static func uploadRunner(host: String) throws -> String {
    guard let scp = which("scp") else { throw RunnerSetupError.missingTool("scp") }
    let local = try localRunnerDirectory()
    let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased()
    let remote = "/tmp/tagout-runner-\(suffix)"
    let (data, err, status) = try runShellStatus(
      scp, args: sshBase + ["-r", local.path, "\(host):\(remote)"], timeout: 60
    )
    if status != 0 {
      let detail = clip([err, String(data: data, encoding: .utf8) ?? ""]
        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .joined(separator: "\n"))
      throw RunnerSetupError.commandFailed("Could not upload the runner files.", detail)
    }
    return remote
  }

  @discardableResult
  private static func runRemote(
    host: String, command: String, timeout: TimeInterval, failure: String
  ) throws -> String {
    guard let ssh = which("ssh") else { throw RunnerSetupError.missingTool("ssh") }
    let (data, err, status) = try runShellStatus(ssh, args: sshBase + [host, command], timeout: timeout)
    let output = String(data: data, encoding: .utf8) ?? ""
    if status != 0 {
      let detail = clip([err, output]
        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .joined(separator: "\n"))
      throw RunnerSetupError.commandFailed(failure, detail)
    }
    return output
  }

  private static func clip(_ text: String) -> String? {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    guard !lines.isEmpty else { return nil }
    let tail = lines.suffix(25).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    guard !tail.isEmpty else { return nil }
    return tail.count > 2400 ? String(tail.suffix(2400)) : tail
  }
}
