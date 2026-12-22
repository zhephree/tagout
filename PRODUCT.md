# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive (macOS native — Swift/SwiftUI menu-bar agent, LSUIElement bundle following the macOS design language; web tooling does not apply)

## Users

Primary: a developer who finds TagOut cold — one MacBook, one home server on a tailnet — and must get from install to first lid-close handoff using only what the app itself explains. No README-first, no owner on call.

Secondary: the owner-operator (single Mac + Debian runner) doing daily lid-close/tag-in cycles across allowlisted repos.

## Product Purpose

Shut the MacBook lid mid-turn and the coding agent keeps working on the home server; open the lid and the work syncs back. The Mac sleeps normally — nothing is kept awake, and a handoff never blocks sleep.

Success: close lid mid-turn → work continues on the runner → open lid → diffs come back, local edits win, conflicts backed up. Stranger completes this loop unassisted.

## Positioning

The handoff that never blocks sleep: a warm, reused Docker runner on the user's own tailnet takes over inside a ~20s lid budget enforced by a power assertion, and wake brings deltas home with local-wins merging. No cloud sandbox, no queue, no kept-awake Mac — a neighboring product with a cold-start cloud runner cannot truthfully copy the sleep contract.

## Operating Context

- MacBook (menu-bar app, LaunchAgent `com.zhephree.tagout`) + Debian 13 runner (Docker, systemd `tagout-runner.service`) over Tailscale SSH using MagicDNS names; no published ports, no HTTP.
- Tag-out on `willSleep`: delta rsync → session export → remote resume, queued one repo at a time. Tag-in on wake: pull runner `git diff`, apply `--3way`, markers + backups on conflict.
- Harnesses via CLI today: OpenCode v2 (`session list/export`, `api session.list`); never process uptime. Multi-repo.
- Environments: macOS 15+ with Xcode CLT + Tailscale; runner needs Docker + Tailscale. Auth lives in macOS keychain / runner-side; `.env` and keys never leave the Mac.

## Capabilities and Constraints

- Swift + SwiftUI only (no Electron/Tauri); ad-hoc signed `TagOut.app`, `LSUIElement` agent bundle.
- Harness-agnostic by design: `HarnessAdapter` seam (`Sources/TagOut/Harness.swift`); OpenCode v2 now, Claude Code / Codex later. Nothing outside the adapter touches harness CLIs.
- Secrets (`.env`, keys) never leave the Mac; sync excludes built-ins + custom `.gitignore`-style patterns.
- Lid budget ~20s, skips tag-out below 20% battery unless plugged in. Local staging when no runner host is set.
- Settings are autosave-everywhere; destructive acts confirm; scan errors surface inline.
- Redesign scope (confirmed): Settings window (five panes) + menu-bar extra + first-run flow. Runner CLI and sync engine out of scope unless the UI forces it.
- Undecided: exact runner-provisioning path for strangers (script + docs vs. in-app guided setup); whether the harness seam surfaces in settings UI now or stays code-only.

## Brand Commitments

Name TagOut (lockout/tagout metaphor), bundle `com.zhephree.tagout`, LOTO red as the tag accent. Utility-grade, plain-spoken, opinionated copy. No cloud branding, no AI-hype vocabulary.

Settings surfaces sit alongside Rex and macOS System Settings: the native macOS settings idiom (system light and dark, sidebar with icon tiles and search, grouped rounded panels, detail header with chevron pill, native controls) at Rex-level craft, with TagOut's red tag mark and monospaced figures for paths, versions, counts and logs as the only extras. The old graphite-console skin is retired; do not force dark.

## Evidence on Hand

- Working end-to-end on one Mac + one runner (opencode v2.4.3 both ends); rehearsal `runner-ok` verified.
- Settings critique snapshot `.impeccable/critique/2026-12-03T20-47-31Z__sources-tagout-settingsview-swift.md` (32/40, p1 0).
- Mobbin reference screens consulted Dec 2026: sidebar+detail developer settings ([Attio](https://mobbin.com/screens/0a791f8c-b118-47fd-86c7-b448949c8951?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp), [Squarespace](https://mobbin.com/screens/3c1a8c75-175f-49ec-96df-24d3074af92f?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp), [Deputy](https://mobbin.com/screens/1fcd6e6f-d3bd-4687-b6aa-f036bf06a2ad?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp), [Midday](https://mobbin.com/screens/29dfc50f-1510-402c-8487-1e4eeccca60c?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp)); card rows with icon+subtitle+control ([N26](https://mobbin.com/screens/f6a9d417-d042-4e88-af81-2c77880579c6?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp)); segmented option sets ([DailyArt](https://mobbin.com/screens/051dab65-ac0a-4976-b11b-168e3c2507f9?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp)); grouped section sheets ([Toggl Track](https://mobbin.com/screens/2f37930e-3d51-458a-bf98-3a3ab1fbbb82?utm_source=other&utm_medium=ai-assistant&utm_source_platform=mcp)).
- Absences future work must not fabricate: no onboarding flow exists yet; no first-run instrumentation; no stranger-setup test has been run.

## Product Principles

1. Sleep is sacred: a handoff never delays or blocks it; the budget trips and the repo reports an error instead.
2. Local wins, remote waits: on wake, local edits always win; the losing side is backed up, never silently dropped.
3. Nothing leaves the Mac that shouldn't: secrets and keys stay home; only deltas and session exports travel, over the user's own tailnet.
4. A stranger can set it up: every concept the UI names (runner host, session, tag-out) is explained where it appears.
5. One seam for harnesses: new agents arrive as adapter files, never as rewrites.

## Accessibility & Inclusion

Standard macOS controls must stay keyboard-navigable with visible focus; icon-only buttons carry accessibility labels; destructive alerts are native. Known gaps being worked: full keyboard paths (shortcuts exist for Add/Rescan/Test), no `defaults-write` discovery outside captions, VoiceOver names on all custom rows.
