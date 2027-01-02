import SwiftUI

// MARK: - Runner setup: install, credentials, and ready steps.

extension RunnerSetupPane {
  func installSection(_ probe: RunnerHostProbe) -> some View {
    SectionBlock(title: "Runner") {
      SettingsCard {
        CardRow(vertical: 10) {
          HStack(spacing: 12) {
            MutedIconTile(symbol: "shippingbox.fill", tint: installTint(probe))
            VStack(alignment: .leading, spacing: 2) {
              Text(installTitle(probe))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text(installSubtitle(probe))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            StatusBadge(text: installBadge(probe), color: installTint(probe))
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          VStack(alignment: .leading, spacing: 8) {
            if let reason = installReason(probe) {
              Text(reason)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            if probe.canInstall {
              HStack(spacing: 8) {
                Button(probe.runnerInstalled ? "Update runner" : "Install runner") { confirmInstall = true }
                  .buttonStyle(PillButtonStyle(kind: .primary))
                  .disabled(model.isBusy)
                if model.busy == .installing {
                  busyRow(RunnerSetupActivity.installing.label)
                }
              }
            }
            Text("Installs to /opt/tagout/runner as a systemd service. Repos and model credentials are kept on re-runs.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }
  }

  func installTint(_ probe: RunnerHostProbe) -> Color {
    if probe.containerRunning { return Theme.ok }
    if probe.runnerInstalled { return Theme.warn }
    return Theme.textSecondary
  }

  func installBadge(_ probe: RunnerHostProbe) -> String {
    if probe.containerRunning { return "running" }
    if probe.runnerInstalled { return "stopped" }
    return "not installed"
  }

  func installTitle(_ probe: RunnerHostProbe) -> String {
    if probe.containerRunning { return "Runner container is running" }
    if probe.runnerInstalled { return "Runner installed, container not running" }
    return "Install the runner"
  }

  func installSubtitle(_ probe: RunnerHostProbe) -> String {
    if probe.containerRunning {
      if probe.opencodeVersion.isEmpty { return "Managed by tagout-runner.service." }
      return "opencode \(probe.opencodeVersion) · tagout-runner.service"
    }
    if probe.runnerInstalled { return "Update the runner to rebuild and restart it." }
    return "Builds the container image and enables the systemd service."
  }

  func installReason(_ probe: RunnerHostProbe) -> String? {
    if probe.canInstall { return nil }
    if !probe.supportedOS || !probe.systemd { return "Automatic setup is not available on this server." }
    if probe.isRoot { return "Use a normal SSH user with passwordless sudo." }
    if !probe.sudoNopass { return "Passwordless sudo is required to install the runner." }
    if probe.needsPrereqs || !probe.tailscaleInstalled || !probe.tailnetJoined {
      return "Finish the prerequisites and tailnet steps first."
    }
    if !probe.dockerUsable {
      if !probe.dockerGroup {
        return "Reconnect SSH as \(probe.user) so the docker group takes effect, then check again."
      }
      return "Docker is not reachable as \(probe.user). Start Docker, then check again."
    }
    if !probe.composeInstalled { return "Install the Docker Compose plugin first." }
    return nil
  }

  // MARK: Model credentials

  func authSection(_ probe: RunnerHostProbe) -> some View {
    SectionBlock(title: "Model credentials") {
      SettingsCard {
        CardRow(vertical: 10) {
          HStack(spacing: 12) {
            MutedIconTile(
              symbol: probe.authConfigured ? "key.fill" : "key",
              tint: probe.authConfigured ? Theme.ok : Theme.warn
            )
            VStack(alignment: .leading, spacing: 2) {
              Text(probe.authConfigured ? "Credentials stored on the runner" : "Sign in on the runner")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text(probe.authConfigured
                ? "TagOut found stored provider credentials in the container."
                : "Add a provider key inside the container, then check again.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            StatusBadge(
              text: probe.authConfigured ? "ready" : "sign in",
              color: probe.authConfigured ? Theme.ok : Theme.warn
            )
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          VStack(alignment: .leading, spacing: 8) {
            CommandBox(text: model.authCommand)
            Text("Run this from your Mac. It opens a prompt inside the container; never copy auth.json from the Mac.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
            HStack {
              Button("Check again") { runCheck() }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .disabled(model.isBusy)
              Spacer(minLength: 0)
            }
          }
        }
      }
    }
  }

  // MARK: Developer tools

  func developerToolsSection(_ probe: RunnerHostProbe) -> some View {
    SectionBlock(title: "Developer tools") {
      SettingsCard {
        githubRow(probe)
        RowDivider()
        optionalToolRow(.glab, installed: probe.glabInstalled, authenticated: probe.glabAuthenticated, command: model.glabAuthCommand)
        RowDivider()
        optionalToolRow(.tea, installed: probe.teaInstalled, authenticated: probe.teaAuthenticated, command: model.teaLoginCommand)
        RowDivider()
        optionalToolRow(.mise, installed: probe.miseInstalled, authenticated: nil, command: nil)
        RowDivider()
        utilitiesRow(probe)
        RowDivider()
        gitRow(probe)
      }
    }
  }

  @ViewBuilder
  func githubRow(_ probe: RunnerHostProbe) -> some View {
    CardRow(vertical: 10) {
      HStack(spacing: 12) {
        MutedIconTile(
          symbol: "chevron.left.forwardslash.chevron.right",
          tint: probe.ghAuthenticated ? Theme.ok : (probe.ghInstalled ? Theme.warn : Theme.textSecondary)
        )
        VStack(alignment: .leading, spacing: 2) {
          Text("GitHub CLI")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.text)
          Text(probe.ghAuthenticated ? "Connected" : (probe.ghInstalled ? "Installed" : "Missing"))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
        }
        Spacer(minLength: 8)
        StatusBadge(
          text: probe.ghAuthenticated ? "connected" : (probe.ghInstalled ? "sign in" : "missing"),
          color: probe.ghAuthenticated ? Theme.ok : Theme.warn
        )
      }
    }
    if probe.ghInstalled && !probe.ghAuthenticated {
      RowDivider()
      CardRow(vertical: 10) {
        VStack(alignment: .leading, spacing: 8) {
          CommandBox(text: model.ghAuthCommand)
          HStack {
            Button("Check again") { runCheck() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
              .disabled(model.isBusy)
            Spacer(minLength: 0)
          }
        }
      }
    } else if probe.ghAuthenticated && !probe.ghGitConfigured {
      RowDivider()
      CardRow(vertical: 10) {
        VStack(alignment: .leading, spacing: 8) {
          CommandBox(text: model.ghSetupGitCommand)
          HStack {
            Button("Check again") { runCheck() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
              .disabled(model.isBusy)
            Spacer(minLength: 0)
          }
        }
      }
    } else if !probe.ghInstalled {
      RowDivider()
      CardRow(vertical: 10) {
        Text("Update the runner to install.")
          .font(.system(size: 12))
          .foregroundStyle(Theme.textTertiary)
      }
    }
  }

  @ViewBuilder
  func optionalToolRow(
    _ tool: RunnerOptionalTool,
    installed: Bool,
    authenticated: Bool?,
    command: String?
  ) -> some View {
    let connected = authenticated == true
    let tint: Color = installed ? (authenticated == false ? Theme.warn : Theme.ok) : Theme.textSecondary
    CardRow(vertical: 10) {
      HStack(spacing: 12) {
        MutedIconTile(symbol: tool.symbol, tint: tint)
        VStack(alignment: .leading, spacing: 2) {
          Text(tool.title)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.text)
          Text(installed ? (connected ? "Connected" : "Installed") : "Optional")
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
        }
        Spacer(minLength: 8)
        if installed {
          StatusBadge(
            text: authenticated == nil ? "installed" : (connected ? "connected" : "sign in"),
            color: tint
          )
        } else {
          Button(model.busy == .installingTool(tool) ? "Installing…" : "Install") { runInstallTool(tool) }
            .buttonStyle(PillButtonStyle(kind: .secondary))
            .disabled(model.isBusy)
        }
      }
    }
    if installed, authenticated == false, let command {
      RowDivider()
      CardRow(vertical: 10) {
        VStack(alignment: .leading, spacing: 8) {
          CommandBox(text: command)
          HStack {
            Button("Check again") { runCheck() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
              .disabled(model.isBusy)
            Spacer(minLength: 0)
          }
        }
      }
    } else if !installed && model.busy == .installingTool(tool) {
      RowDivider()
      CardRow(vertical: 10) { busyRow(RunnerSetupActivity.installingTool(tool).label) }
    }
  }

  func utilitiesRow(_ probe: RunnerHostProbe) -> some View {
    let missing = probe.missingUtilities
    return CardRow(vertical: 10) {
      HStack(spacing: 12) {
        MutedIconTile(symbol: "terminal", tint: missing.isEmpty ? Theme.ok : Theme.warn)
        VStack(alignment: .leading, spacing: 2) {
          Text("CLI utilities")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.text)
          Text(missing.isEmpty ? "jq · yq · fd · rg" : "Missing: \(missing.joined(separator: ", "))")
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
        }
        Spacer(minLength: 8)
        StatusBadge(text: missing.isEmpty ? "ready" : "update", color: missing.isEmpty ? Theme.ok : Theme.warn)
      }
    }
  }

  @ViewBuilder
  func gitRow(_ probe: RunnerHostProbe) -> some View {
    CardRow(vertical: 10) {
      HStack(spacing: 12) {
        MutedIconTile(
          symbol: "person.crop.circle",
          tint: probe.gitIdentityConfigured ? Theme.ok : Theme.warn
        )
        VStack(alignment: .leading, spacing: 2) {
          Text("Git identity")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.text)
          Text(probe.gitIdentityConfigured
            ? "\(probe.gitUserName) <\(probe.gitUserEmail)>"
            : "Not set")
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        Spacer(minLength: 8)
        StatusBadge(
          text: probe.gitIdentityConfigured ? "ready" : "not set",
          color: probe.gitIdentityConfigured ? Theme.ok : Theme.warn
        )
      }
    }
    if !probe.gitIdentityConfigured {
      RowDivider()
      CardRow(vertical: 10) {
        VStack(alignment: .leading, spacing: 8) {
          CommandBox(text: model.gitNameCommand)
          CommandBox(text: model.gitEmailCommand)
          HStack {
            Button("Check again") { runCheck() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
              .disabled(model.isBusy)
            Spacer(minLength: 0)
          }
        }
      }
    }
  }

  // MARK: Ready

  var readySection: some View {
    SectionBlock(title: "Ready") {
      SettingsCard {
        CardRow(vertical: 10) {
          HStack(spacing: 12) {
            MutedIconTile(symbol: "checkmark.seal.fill", tint: Theme.ok)
            VStack(alignment: .leading, spacing: 2) {
              Text("Runner ready")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("\(model.host) is saved as the runner host. Add watched folders next.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            StatusBadge(text: "ready", color: Theme.ok)
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          HStack(spacing: 8) {
            Button("Choose folders") { openRepositories() }
              .buttonStyle(PillButtonStyle(kind: .primary))
            Text("Close the lid mid-turn to test the handoff.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
            Spacer(minLength: 0)
          }
        }
      }
    }
  }
}
