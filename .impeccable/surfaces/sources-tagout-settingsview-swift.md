---
version: 1
slug: "sources-tagout-settingsview-swift"
primary_target: "Sources/TagOut/SettingsView.swift"
related_targets: []
---

# Surface brief: Settings window (TagOut)

Scope: Settings window — five panes (General, Repositories, Sync, Notifications, Diagnostics), 680x480 sidebar + detail, plus menu-bar extra first-run path. Visitor mode: Operate.
Audience: a developer who found TagOut cold, MacBook + home server on a tailnet. Job: set runner host, allowlist folders, test the link, understand the lid loop. Action: complete setup and hand off for the first time. Proof: Test connection reachable, per-repo last-handoff rows, sleep/wake log tail. Constraints: SwiftUI native controls only; autosave-everywhere; destructive acts confirm; dark graphite world applied to a light-idiom platform with care; no blocking wizards, no gamified tags, no web chrome.

## Direction contract

THESIS: The settings window is a graphite console for a physical ritual — the lid closing — and it reads state the way an operator reads a panel: seams, lamps, small caps, mono figures. It refuses the gray-screen-with-one-accent default by committing the ground itself to graphite and spending its one saturated accent only where action lives.
OWN-WORLD: Graphite ground (#23262b) with hairline seams instead of shadows; panels one step up (#2a2e34); compact sans with tabular mono figures; panel headers in small caps; syntax-derived accents for state only (green reachable, amber staged, blue link, red destructive); destructive acts isolated in deliberate empty space. No shadows, no cards floating on gray.
STORY: The stranger understands within a minute that the lid is the mechanism: runner lamp green, folders listed, budget stated, log proving the last loop. They believe the Mac will sleep safely because the budget and the battery guard say so in plain words. They set the host, add a folder, test, and close the lid.
FIRST VIEWPORT: Sidebar rail with five units and a status lamp header; detail opens on the loop — runner strip with Test as the single accent, watched folders as seamed rows with state, lid budget as a duration bar, last handoff rows, log tail in mono. Primary action: Test connection, the one saturated control in view.
FORM: Chosen form 2 of 5 in the dealt set (sidebar rail + persistent seamed panels; navigation swaps panel contents, never the layout). SEED REFERENCE seed:53eba7cadc2976a7.
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance.
