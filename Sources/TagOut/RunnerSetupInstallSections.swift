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
        CardRow(vertical: 10) {
          HStack(spacing: 12) {
            MutedIconTile(
              symbol: "chevron.left.forwardslash.chevron.right",
              tint: probe.ghAuthenticated ? Theme.ok : Theme.warn
            )
            VStack(alignment: .leading, spacing: 2) {
              Text("GitHub CLI")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text(ghSummary(probe))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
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
              Text("Run from your Mac to start GitHub's device login flow inside the runner. Auth config is kept across runner updates.")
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
        } else if !probe.ghInstalled {
          RowDivider()
          CardRow(vertical: 10) {
            Text("Update the runner to add GitHub CLI, then check the server again.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }
  }

  func ghSummary(_ probe: RunnerHostProbe) -> String {
    if !probe.ghInstalled { return "Not installed in the runner" }
    if !probe.ghAuthenticated { return "Installed, but no GitHub account is connected" }
    return "Installed and authenticated for runner projects"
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
