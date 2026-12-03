# Harness adapters (TagOut is harness-agnostic by design)

`HarnessAdapter` (`Sources/TagOut/Harness.swift`) is the only seam
between TagOut and any coding-agent harness:

```swift
protocol HarnessAdapter {
  var id: String { get }
  func sessions(in directory: String) async throws -> [HarnessSession]
  func exportSession(id: String, in directory: String) async throws -> Data
}
```

Everything else — sync profile, push queue, local-wins apply,
conflict surfacing, menu bar — only speaks `HarnessSession` /
`RepoTagState` and never touches harness CLIs directly.

`OpenCodeAdapter` (v2, CLI-backed: `session list --format json`,
`session export`) is the first conformance. Adding Claude Code or
Codex later is a new file conforming to the protocol plus one line
selecting the adapter per repo — no changes to sync, UI, or runner.

Notes for future adapters:
- `liveness` is the only state that matters: active = may still be
  writing, done = safe to snapshot. Get this wrong and handoffs race.
- Export must be self-contained JSON the runner can import blind.
