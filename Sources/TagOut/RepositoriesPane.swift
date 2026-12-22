import SwiftUI
import AppKit

// MARK: - Repositories: what to watch, and what happened last.

struct SuggestedRepo: Identifiable {
  var id: String { path }
  var path: String
  var detail: String
}

struct ReposPane: View {
  @ObservedObject var store: RepoStore
  @State private var suggestions: [SuggestedRepo] = []
  @State private var scanning = false
  @State private var scanError: String? = nil
  @State private var dropHighlight = false
  @State private var pendingUnwatch: String? = nil

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Folders TagOut may hand off when the lid closes.")
          .font(.system(size: 13))
          .foregroundStyle(Theme.textSecondary)
        watchedSection
        suggestionsSection
        lastHandoffSection
      }
      .padding(.horizontal, 26)
      .padding(.top, 2)
      .padding(.bottom, 20)
    }
    .alert("Stop watching this folder?", isPresented: Binding(
      get: { pendingUnwatch != nil },
      set: { if !$0 { pendingUnwatch = nil } }
    )) {
      Button("Stop watching", role: .destructive) { if let p = pendingUnwatch { remove(p) }; pendingUnwatch = nil }
      Button("Keep watching", role: .cancel) { pendingUnwatch = nil }
    } message: {
      Text("TagOut will no longer hand off sessions here. Files are untouched — you can re-add the folder anytime.")
    }
  }

  // MARK: Watched folders

  private var watchedSection: some View {
    SectionBlock(title: "Watched folders") {
      SettingsCard {
        if store.watched.isEmpty {
          CardRow {
            VStack(alignment: .leading, spacing: 4) {
              Text("Nothing watched yet — add a folder below.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("When you close the lid, TagOut hands off active coding sessions in these folders to your runner, and brings the work back on wake. Only listed folders ever move.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          RowDivider()
        }
        ForEach(store.watched, id: \.self) { path in
          watchedRow(path)
          if path != store.watched.last { RowDivider() }
        }
        if !store.watched.isEmpty { RowDivider() }
        CardRow(vertical: 10) {
          HStack(spacing: 10) {
            Button("Add folder…") { pickFolders() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
              .keyboardShortcut("o", modifiers: .command)
            Spacer(minLength: 8)
            Text("or drag folders here")
              .font(.system(size: 12))
              .foregroundStyle(Theme.textTertiary)
          }
        }
        RowDivider()
        CardRow(vertical: 10) {
          Text("Flame = keep warm: the runner dir stays ready for the phone app on every tag-out, even with no session running.")
            .font(.system(size: 12))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(dropHighlight ? Theme.accent : Color.clear, lineWidth: 2)
      )
      .onDrop(of: [.fileURL], isTargeted: $dropHighlight) { providers in
        _ = addDropped(providers)
        return true
      }
    }
  }

  private func watchedRow(_ path: String) -> some View {
    let missing = !FileManager.default.fileExists(atPath: path)
    let name = (path as NSString).lastPathComponent
    return CardRow(vertical: 10) {
      HStack(spacing: 12) {
        MutedIconTile(symbol: "folder.fill", tint: missing ? Theme.destructive : Theme.accent)
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 8) {
            Text(name)
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Theme.text)
              .lineLimit(1)
            if missing {
              StatusBadge(text: "not found", color: Theme.destructive)
            }
          }
          Text(path)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(missing ? Theme.destructive : Theme.textSecondary)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        Spacer(minLength: 8)
        IconActionButton(
          systemName: store.isWarm(path) ? "flame.fill" : "flame",
          tint: store.isWarm(path) ? Theme.warn : Theme.textSecondary,
          label: store.isWarm(path) ? "Stop keeping \(path) warm on the runner" : "Keep \(path) warm on the runner for the phone app"
        ) {
          store.setWarm(path, on: !store.isWarm(path))
        }
        IconActionButton(systemName: "minus.circle", label: "Stop watching \(path)") {
          pendingUnwatch = path
        }
      }
    }
  }

  // MARK: Suggestions

  private var suggestionsSection: some View {
    SectionBlock(title: "Suggestions") {
      SettingsCard {
        if scanning {
          CardRow {
            HStack(spacing: 10) {
              ProgressView().controlSize(.small)
              Text("Scanning for opencode sessions…")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
            }
          }
        } else if suggestions.isEmpty {
          CardRow {
            VStack(alignment: .leading, spacing: 10) {
              Button("Scan for active repos") { scan() }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .keyboardShortcut("r", modifiers: .command)
              Text("A session is a running coding-agent conversation. Scan finds folders with recent sessions so you do not have to type paths.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        } else {
          ForEach(suggestions) { s in
            CardRow(vertical: 10) {
              HStack(spacing: 12) {
                MutedIconTile(symbol: "sparkles", tint: Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                  Text((s.path as NSString).lastPathComponent)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.text)
                  Text(s.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button("Add") { add(path: s.path) }
                  .buttonStyle(PillButtonStyle(kind: .secondary))
              }
            }
            RowDivider()
          }
          CardRow(vertical: 10) {
            Button("Rescan") { scan() }
              .buttonStyle(PillButtonStyle(kind: .secondary))
          }
        }
        if let e = scanError {
          RowDivider()
          CardRow(vertical: 10) {
            HStack(alignment: .top, spacing: 6) {
              Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.destructive)
              Text(e)
                .font(.system(size: 12))
                .foregroundStyle(Theme.destructive)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        }
      }
    }
  }

  // MARK: Last handoff

  private var lastHandoffSection: some View {
    SectionBlock(title: "Last handoff") {
      SettingsCard {
        if store.rows.isEmpty {
          CardRow {
            VStack(alignment: .leading, spacing: 4) {
              Text("Nothing handed off yet.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.text)
              Text("Close the lid mid-turn or hit Tag out now — the result lands here with per-repo status.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        } else {
          ForEach(store.rows) { row in
            CardRow(vertical: 10) {
              HStack(alignment: .top, spacing: 10) {
                Lamp(color: stateTone(row.state))
                  .padding(.top, 5)
                VStack(alignment: .leading, spacing: 2) {
                  HStack(spacing: 8) {
                    Text((row.repoPath as NSString).lastPathComponent)
                      .font(.system(size: 14, weight: .medium))
                      .foregroundStyle(Theme.text)
                      .lineLimit(1)
                    Spacer(minLength: 6)
                    StatusBadge(text: row.state.rawValue, color: stateTone(row.state))
                  }
                  Text(row.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
              }
            }
            if row.id != store.rows.last?.id { RowDivider() }
          }
        }
      }
    }
  }

  // MARK: Actions

  private func add(path: String) { store.addWatched(path) }

  private func remove(_ path: String) { store.removeWatched(path) }

  private func pickFolders() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = true
    panel.prompt = "Watch"
    panel.message = "TagOut will hand off active sessions in these folders when the lid closes."
    if panel.runModal() == .OK {
      for url in panel.urls { add(path: url.path) }
    }
  }

  private func addDropped(_ providers: [NSItemProvider]) -> Bool {
    for p in providers {
      _ = p.loadObject(ofClass: URL.self) { url, _ in
        guard let url, url.hasDirectoryPath || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return }
        DispatchQueue.main.async { add(path: url.path) }
      }
    }
    return true
  }

  private func scan() {
    scanning = true
    suggestions = []
    scanError = nil
    Task.detached {
      var found: [SuggestedRepo] = []
      defer { Task { @MainActor in scanning = false } }
      do {
        let adapter = try OpenCodeAdapter()
        let sessions = try await adapter.allSessions()
        var latest: [String: (title: String, when: Date?)] = [:]
        for s in sessions {
          if let cur = latest[s.directory] {
            if let w = s.updated, (cur.when ?? .distantPast) < w { latest[s.directory] = (s.title, w) }
          } else {
            latest[s.directory] = (s.title, s.updated)
          }
        }
        let watched = await MainActor.run { Set(store.watched) }
        found = latest
          .filter { !watched.contains($0.key) }
          .sorted { ($0.value.when ?? .distantPast) > ($1.value.when ?? .distantPast) }
          .prefix(5)
          .map { SuggestedRepo(path: $0.key, detail: $0.value.title) }
      } catch {
        await MainActor.run { scanError = error.localizedDescription }
        found = []
      }
      let out = found
      let note: String
      if let e = await MainActor.run(body: { @MainActor in scanError }) {
        note = "Scan failed: \(e)"
      } else {
        note = out.isEmpty ? "Scan done, no new sessions" : "Scan done, \(out.count) folder\(out.count == 1 ? "" : "s") suggested"
      }
      await MainActor.run { suggestions = out; scanning = false }
      announce(note)
    }
  }
}
