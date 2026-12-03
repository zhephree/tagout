# Design

<!-- impeccable:design-schema 1 -->

World: Graphite Console (locked 2026-12-03, decision challenger `digital-design-canon-dark-first-developer-console`, seed `53eba7cadc2976a7`). A dark-first operator panel for the lid-close ritual: seams, lamps, small caps, mono figures. Dark is from the use scene — a menu-bar utility checked at night before the lid shuts — not from category.

## Tokens

Ground `#23262b`, panel `#2A2E34` (one step up, never shadow), seam `#3A3F46` hairline 1pt. Ink `#DDE1E6`, dim `#9AA3AD` (5.36:1), faint `#929AA4` (4.82:1, raised from `#6E7681` at finish review). Action blue `#7FB4FF` — the only saturated color, spent solely where something can be done. State accents only: ok `#7FD48A`, warn `#E5B567`, bad `#FF8A7A`, brand red reserved for the tag mark and destructive text.

## Type

Compact system sans throughout; panel headers 11pt semibold, uppercased, tracked. Figures, paths, versions, log: monospaced with tabular digits. No display face — Operate surfaces are served by system stacks.

## Components

`ConsolePanel`: small-caps header over a seamed panel, 10pt padding, 6pt radius, hairline stroke, flat fill. `Lamp`: 8pt status dot (green reachable/tagged, amber staged/testing, red failed/error, faint idle). Rows divide with seam hairlines. Sidebar: rail on ground, selected unit is a full seamed panel tint, never a side bar. Primary action per pane is `borderedProminent` in action blue; destructives are outline/role-red and isolated by deliberate space. Window forces dark scheme; tint is action blue.

## Rules

No shadows anywhere. No cards floating on gray. No section numbers. No kickers above headings — panel labels are the grammar. Monospace only for code, data, measurement. SF Symbols only, one weight. Every destructive act confirms; every error names recovery; every pane keeps its plain-language subtitle for the stranger.
