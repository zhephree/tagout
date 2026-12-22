import SwiftUI

// MARK: - Runner setup: prerequisites and tailnet steps.

extension RunnerSetupPane {
  func prerequisitesSection(_ probe: RunnerHostProbe) -> some View {
    SectionBlock(title: "Prerequisites") {
      SettingsCard {
        CardRow(vertical: 10) {
          HStack(spacing: 12) {
            MutedIconTile(symbol: "checklist", tint: Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
              Text("Server check")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("\(probe.osName)\(probe.osVersion.isEmpty ? "" : " \(probe.osVersion)") · \(probe.arch)")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            if !probe.supportedOS {
              StatusBadge(text: "unsupported", color: Theme.destructive)
            } else if !probe.systemd {
              StatusBadge(text: "no systemd", color: Theme.destructive)
            } else if probe.needsPrereqs {
              StatusBadge(text: "needs setup", color: Theme.warn)
            } else if !probe.dockerUsable {
              StatusBadge(text: "reconnect", color: Theme.warn)
            } else {
              StatusBadge(text: "ready", color: Theme.ok)
            }
          }
        }
        RowDivider()
        CardRow(vertical: 8) {
          requirementRow(
            "Tailscale",
            ok: probe.tailscaleInstalled,
            text: probe.tailscaleInstalled ? "Installed" : "Not installed"
          )
        }
        RowDivider()
        CardRow(vertical: 8) {
          requirementRow(
            "Docker",
            ok: probe.dockerInstalled && probe.composeInstalled && probe.dockerUsable,
            text: dockerSummary(probe)
          )
        }
        RowDivider()
        CardRow(vertical: 8) {
          requirementRow(
            "SSH privileges",
            ok: probe.hasPrivilege,
            text: privilegeSummary(probe)
          )
        }
        if let reason = prepareReason(probe) {
          RowDivider()
          CardRow(vertical: 10) {
            Text(reason)
              .font(.system(size: 12))
              .foregroundStyle(Theme.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        if probe.canPrepare {
          RowDivider()
          CardRow(vertical: 10) {
            HStack(spacing: 8) {
              Button("Install prerequisites") { confirmPrepare = true }
                .buttonStyle(PillButtonStyle(kind: .primary))
                .disabled(model.isBusy)
              if model.busy == .preparing {
                busyRow(RunnerSetupActivity.preparing.label)
              }
            }
          }
        }
      }
    }
  }

  func requirementRow(_ title: String, ok: Bool, text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: ok ? "checkmark.circle.fill" : "circle")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(ok ? Theme.ok : Theme.warn)
      Text(title)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Theme.text)
      Spacer(minLength: 8)
      Text(text)
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(ok ? Theme.textSecondary : Theme.warn)
        .multilineTextAlignment(.trailing)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  func dockerSummary(_ probe: RunnerHostProbe) -> String {
    if !probe.dockerInstalled { return "Not installed" }
    if !probe.composeInstalled { return "Compose plugin missing" }
    if !probe.dockerUsable {
      return probe.dockerGroup ? "Daemon unavailable" : "Reconnect SSH to use docker"
    }
    return "Ready"
  }

  func privilegeSummary(_ probe: RunnerHostProbe) -> String {
    if probe.isRoot { return "root SSH not supported" }
    return probe.sudoNopass ? "sudo ready" : "passwordless sudo required"
  }

  func prepareReason(_ probe: RunnerHostProbe) -> String? {
    if !probe.supportedOS {
      return "Automatic setup supports Debian, Ubuntu, Fedora, RHEL, Rocky, AlmaLinux, and CentOS with systemd. Use runner/README.md for a manual install."
    }
    if !probe.systemd { return "systemd is required." }
    if probe.isRoot { return "Use a normal SSH user with passwordless sudo; root SSH is not supported." }
    if !probe.sudoNopass {
      return "Passwordless sudo is required for the wizard to install packages. Set up sudo for \(probe.user), or install Tailscale and Docker manually, then check again."
    }
    if probe.canPrepare { return nil }
    if !probe.needsPrereqs {
      if !probe.dockerUsable {
        if !probe.dockerGroup {
          return "Reconnect SSH as \(probe.user) so the docker group takes effect, then check again."
        }
        return "Docker is installed but the daemon is not reachable as \(probe.user). Start Docker on the server, then check again."
      }
      return nil
    }
    return "Finish the prerequisites above, then check the server again."
  }

  // MARK: Tailnet

  func tailnetSection(_ probe: RunnerHostProbe) -> some View {
    SectionBlock(title: "Tailnet") {
      SettingsCard {
        if probe.tailnetJoined {
          CardRow(vertical: 10) {
            HStack(spacing: 12) {
              MutedIconTile(symbol: "network", tint: Theme.ok)
              VStack(alignment: .leading, spacing: 2) {
                Text("Server is on the tailnet")
                  .font(.system(size: 14, weight: .medium))
                  .foregroundStyle(Theme.text)
                Text(model.magicDNS ?? probe.tailscaleIP)
                  .font(.system(size: 12, design: .monospaced))
                  .foregroundStyle(Theme.textSecondary)
                  .lineLimit(1)
                  .truncationMode(.middle)
              }
              Spacer(minLength: 8)
              StatusBadge(text: "connected", color: Theme.ok)
            }
          }
          if model.shouldOfferMagicDNS, let dns = model.magicDNS {
            RowDivider()
            CardRow(vertical: 10) {
              HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                  Text("Use its MagicDNS name?")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.text)
                  Text(dns)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Button("Use MagicDNS") { useMagicDNS() }
                  .buttonStyle(PillButtonStyle(kind: .secondary))
                  .disabled(model.isBusy)
                  .help("Use \(dns) as the runner host")
                  .accessibilityLabel("Use \(dns) as the runner host")
              }
            }
          }
        } else {
          CardRow(vertical: 10) {
            HStack(spacing: 12) {
              MutedIconTile(symbol: "network", tint: probe.tailscaleInstalled ? Theme.warn : Theme.textSecondary)
              VStack(alignment: .leading, spacing: 2) {
                Text(probe.tailscaleInstalled ? "Join the tailnet" : "Install Tailscale first")
                  .font(.system(size: 14, weight: .medium))
                  .foregroundStyle(Theme.text)
                Text(probe.tailscaleInstalled
                  ? "Approve the login URL in a browser, then check the server again."
                  : "Run the prerequisites step first.")
                  .font(.system(size: 12))
                  .foregroundStyle(Theme.textSecondary)
                  .fixedSize(horizontal: false, vertical: true)
              }
              Spacer(minLength: 8)
              StatusBadge(
                text: probe.tailscaleInstalled ? "not joined" : "missing",
                color: probe.tailscaleInstalled ? Theme.warn : Theme.textTertiary
              )
            }
          }
          if probe.tailscaleInstalled {
            RowDivider()
            CardRow(vertical: 10) {
              VStack(alignment: .leading, spacing: 8) {
                CommandBox(text: model.tailscaleCommand)
                Text("Run this from your Mac, or `sudo tailscale up` on the server. Both devices must be on the same tailnet.")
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
    }
  }
}
