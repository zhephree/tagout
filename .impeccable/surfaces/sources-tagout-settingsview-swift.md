---
version: 1
slug: "sources-tagout-settingsview-swift"
primary_target: "Sources/TagOut/SettingsView.swift"
related_targets: []
---

# Surface brief: Settings window (TagOut)

Scope: Settings window — five panes (General, Repositories, Sync, Notifications, Diagnostics), 760×548 window (220pt sidebar + detail), plus menu-bar extra first-run path. Visitor mode: Operate.
Audience: a developer who found TagOut cold, MacBook + home server on a tailnet. Job: set runner host, allowlist folders, test the link, understand the lid loop. Action: complete setup and hand off for the first time. Proof: Test connection reachable, per-repo last-handoff rows, sleep/wake log tail. Constraints: SwiftUI native controls only; autosave-everywhere; destructive acts confirm; follows the system light and dark appearance; native macOS settings idiom at Rex + System Settings craft; no blocking wizards, no gamified tags, no web chrome.

## Direction contract

THESIS: The settings window sits beside Rex and macOS System Settings — native grouped panels, a rounded icon-tile rail, system light and dark — with TagOut's lid-close ritual as a five-stop rail where lamps and mono figures carry the handoff's truth.
OWN-WORLD: System-grounded surfaces (light: ground #F2F2F5, white cards, sidebar #E8E8EC; dark: ground #1C1C1E, #28282B cards, sidebar #2B2B2E; sidebar one step off the detail in both modes); a rounded search field; a TagOut status row and five rounded gradient icon tiles with white SF Symbols; selected row as a filled rounded capsule; detail header as a back/forward chevron pill plus 22pt bold page title; plain section headers over grouped panels with 16pt corners; capsule pill buttons, blue the one action accent per view; brand LOTO red #B5341F kept only for the tag mark and destructive/failed text; mono tabular figures for paths, versions, counts, logs.
STORY: Within a minute the stranger knows the runner is the destination: the status row and Runner card carry host and Test connection as the one blue pill, the lamp turns green, Repositories lists folders and the last handoff, Sync states the 20-second lid budget, Diagnostics shows the sleep/wake log tail. They set the host, add a folder, test, and close the lid.
FIRST VIEWPORT: 760×548 window: 220pt sidebar (traffic lights, search, TagOut status row with status text, General / Repositories / Sync / Notifications, Diagnostics pinned low, version) + detail "General": chevron pill and bold title, Runner section with host field, lamp, Test connection blue pill and previously tested chips inline, Trigger segmented row, System panel with Open at login toggle and Battery guard row visible at the fold (the Power users hint scrolls below).
FORM: seed: none (pinned) — "The settings for Rex are close to what i'm thinking of" (craft bar: Rex + macOS System Settings; native idiom with TagOut accents).
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance.
