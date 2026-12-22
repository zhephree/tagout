import SwiftUI

// MARK: - Sync: what moves, and your knobs on it.

struct SyncPane: View {
  @State private var customs: [String] = []
  @State private var newPattern = ""
  @State private var budget: Double = 20
  @State private var pendingUnExclude: String? = nil

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("What moves to the runner, and your knobs on it.")
          .font(.system(size: 13))
          .foregroundStyle(Theme.textSecondary)
        budgetSection
        exclusionsSection
        policySection
      }
      .padding(.horizontal, 26)
      .padding(.top, 2)
      .padding(.bottom, 20)
    }
    .onAppear {
      customs = SyncProfile.customPatterns()
      budget = SyncProfile.lidBudget
    }
    .alert("Remove this exclusion?", isPresented: Binding(
      get: { pendingUnExclude != nil },
      set: { if !$0 { pendingUnExclude = nil } }
    )) {
      Button("Remove", role: .destructive) { if let q = pendingUnExclude { remove(q) }; pendingUnExclude = nil }
      Button("Keep", role: .cancel) { pendingUnExclude = nil }
    } message: {
      Text("That pattern will sync again on the next tag-out. Built-ins still apply.")
    }
  }

  // MARK: Lid budget

  private var budgetSection: some View {
    SectionBlock(title: "Lid budget") {
      SettingsCard {
        CardRow {
          HStack(alignment: .center, spacing: 12) {
            MutedIconTile(symbol: "timer", tint: Theme.warn)
            Text("Longest a tag-out may delay sleep. When it trips, the Mac sleeps and the repo reports an error instead.")
              .font(.system(size: 13))
              .foregroundStyle(Theme.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            HStack(spacing: 8) {
              Text("\(Int(budget)) seconds")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
              Stepper("Lid budget", value: $budget, in: 5...30, step: 5)
                .labelsHidden()
                .accessibilityLabel("Lid budget in seconds")
                .onChange(of: budget) { _, v in SyncProfile.setLidBudget(v) }
            }
          }
        }
      }
    }
  }

  // MARK: Extra exclusions

  private var exclusionsSection: some View {
    SectionBlock(title: "Extra exclusions") {
      SettingsCard {
        if customs.isEmpty {
          CardRow {
            Text("None — only the built-ins below apply.")
              .font(.system(size: 13))
              .foregroundStyle(Theme.textSecondary)
          }
          RowDivider()
        }
        ForEach(customs, id: \.self) { p in
          CardRow(vertical: 8) {
            HStack(spacing: 8) {
              Text(p)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Theme.text)
              Spacer(minLength: 8)
              IconActionButton(systemName: "minus.circle", label: "Remove exclusion \(p)") {
                pendingUnExclude = p
              }
            }
          }
          RowDivider()
        }
        CardRow {
          VStack(alignment: .leading, spacing: 6) {
            Text("Pattern, e.g. *.log or coverage/")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
              ChromeField(placeholder: "*.log", text: $newPattern, mono: true, axLabel: "Exclusion pattern") { add() }
              Button("Add") { add() }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .disabled(newPattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("Same syntax as .gitignore.")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          DisclosureGroup("Built-ins always applied") {
            Text(SyncProfile.builtins.joined(separator: "\n"))
              .font(.system(size: 12, design: .monospaced))
              .foregroundStyle(Theme.textSecondary)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.top, 6)
              .textSelection(.enabled)
          }
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Theme.text)
          .tint(Theme.textSecondary)
        }
      }
    }
  }

  // MARK: Fixed policy

  private var policySection: some View {
    SectionBlock(title: "Fixed policy") {
      SettingsCard {
        CardRow(vertical: 11) {
          policyRow("Direction", "delta out on sleep, patch back on wake")
        }
        RowDivider()
        CardRow(vertical: 11) {
          policyRow("Secrets", ".env and keys never leave the Mac")
        }
        RowDivider()
        CardRow(vertical: 11) {
          policyRow("Conflicts", "local edits win; remote side is backed up")
        }
      }
    }
  }

  private func policyRow(_ k: String, _ v: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text(k)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Theme.text)
      Spacer(minLength: 8)
      Text(v)
        .font(.system(size: 12))
        .foregroundStyle(Theme.textSecondary)
        .multilineTextAlignment(.trailing)
    }
  }

  private func add() {
    let p = newPattern.trimmingCharacters(in: .whitespaces)
    guard !p.isEmpty, !customs.contains(p) else { return }
    customs.append(p)
    SyncProfile.setCustoms(customs)
    newPattern = ""
  }

  private func remove(_ p: String) {
    customs.removeAll(where: { $0 == p })
    SyncProfile.setCustoms(customs)
  }
}
