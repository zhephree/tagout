import SwiftUI
import AppKit

// MARK: - Runner: guided server setup over Tailscale SSH.

struct RunnerSetupPane: View {
  @ObservedObject var store: RepoStore
  var openRepositories: () -> Void
  @StateObject var model = RunnerSetupModel()
  @State var confirmPrepare = false
  @State var confirmInstall = false

  private var hostBinding: Binding<String> {
    Binding(get: { model.host }, set: { model.updateHost($0) })
  }

  private var lamp: Color {
    if model.checking || model.busy != nil { return Theme.warn }
    if model.error != nil { return Theme.destructive }
    if model.probe != nil { return Theme.ok }
    return Theme.textTertiary
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Set up a Linux server as your runner over Tailscale SSH.")
          .font(.system(size: 13))
          .foregroundStyle(Theme.textSecondary)
        hostSection
        if let error = model.error { errorSection(error) }
        if let probe = model.probe {
          prerequisitesSection(probe)
          tailnetSection(probe)
          installSection(probe)
          if probe.containerRunning {
            authSection(probe)
            developerToolsSection(probe)
          }
          if probe.ready { readySection }
        }
      }
      .padding(.horizontal, 26)
      .padding(.top, 2)
      .padding(.bottom, 20)
    }
    .onAppear { model.load(host: store.runnerHost) }
    .alert("Install Tailscale and Docker on \(model.target)?", isPresented: $confirmPrepare) {
      Button("Install") { runPrepare() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("TagOut connects over SSH and runs setup-runner.sh with sudo. It installs Tailscale and Docker (including the Compose plugin), starts Docker, and adds your user to the docker group.")
    }
    .alert("\(model.probe?.runnerInstalled == true ? "Update" : "Install") the runner on \(model.target)?", isPresented: $confirmInstall) {
      Button(model.probe?.runnerInstalled == true ? "Update" : "Install") { runInstall() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("TagOut uploads the runner files, builds the container image, installs the systemd service, and starts it. Existing runner files are replaced; repos and model credentials are kept.")
    }
  }

  // MARK: Server

  private var hostSection: some View {
    SectionBlock(title: "Server") {
      SettingsCard {
        CardRow(vertical: 12) {
          HStack(alignment: .top, spacing: 12) {
            MutedIconTile(symbol: "server.rack", tint: Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
              Text("SSH target")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("User and host, like geoff@homeserver, or a Tailscale MagicDNS name. SSH key login must work without a password.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Lamp(color: lamp)
              .padding(.top, 5)
          }
        }
        RowDivider()
        CardRow(vertical: 12) {
          VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
              ChromeField(
                placeholder: "geoff@homeserver",
                text: hostBinding,
                mono: true,
                axLabel: "SSH target",
                onSubmit: runCheck
              )
              Button(model.checking ? "Checking…" : "Check server") { runCheck() }
                .buttonStyle(PillButtonStyle(kind: .primary))
                .disabled(!model.canCheck)
                .keyboardShortcut("t", modifiers: .command)
            }
            if let probe = model.probe {
              Text(probe.summary)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            }
            if let notice = model.notice {
              HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(Theme.ok)
                Text(notice)
                  .font(.system(size: 12, weight: .medium))
                  .foregroundStyle(Theme.ok)
              }
            }
            Text("Checks the server over SSH, then walks through Tailscale, Docker, and the runner service. You approve each install before it runs.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }
  }

  // MARK: Problem

  private func errorSection(_ message: String) -> some View {
    SectionBlock(title: "Problem") {
      SettingsCard {
        CardRow(vertical: 10) {
          VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
              Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.destructive)
              Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.destructive)
                .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = model.errorDetail, !detail.isEmpty {
              ScrollView {
                Text(detail)
                  .font(.system(size: 11, design: .monospaced))
                  .foregroundStyle(Theme.textSecondary)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .textSelection(.enabled)
              }
              .frame(maxHeight: 110)
              .padding(9)
              .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.fieldFill))
              .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.fieldBorder, lineWidth: 1))
            }
          }
        }
      }
    }
  }

  func busyRow(_ label: String) -> some View {
    HStack(spacing: 8) {
      ProgressView()
        .controlSize(.small)
      Text(label)
        .font(.system(size: 12))
        .foregroundStyle(Theme.textSecondary)
    }
  }

  // MARK: Actions

  func runCheck() {
    Task {
      await model.check()
      if model.probe != nil { store.runnerHost = model.host }
    }
  }

  func useMagicDNS() {
    model.applyMagicDNS()
    runCheck()
  }

  func runPrepare() {
    Task {
      await model.prepare()
      if model.probe != nil { store.runnerHost = model.host }
    }
  }

  func runInstall() {
    Task {
      await model.install()
      if model.probe != nil { store.runnerHost = model.host }
    }
  }

  func runInstallTool(_ tool: RunnerOptionalTool) {
    Task {
      await model.installTool(tool)
      if model.probe != nil { store.runnerHost = model.host }
    }
  }
}

struct CommandBox: View {
  var text: String
  @State private var copied = false

  var body: some View {
    HStack(spacing: 8) {
      Text(text)
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(Theme.text)
        .textSelection(.enabled)
        .lineLimit(2)
        .truncationMode(.middle)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(copied ? "Copied" : "Copy") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
          copied = false
        }
      }
      .buttonStyle(PillButtonStyle(kind: .secondary))
      .accessibilityLabel("Copy command")
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.fieldFill))
    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.fieldBorder, lineWidth: 1))
  }
}
