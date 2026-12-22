---
name: TagOut
description: Native macOS settings for the lid-close handoff — system light and dark, grouped panels, a five-stop icon-tile rail, one blue action per view.
colors:
  ground: "light-dark(#F2F2F5, #1C1C1E)"
  sidebar: "light-dark(#E8E8EC, #2B2B2E)"
  card: "light-dark(#FFFFFF, #28282B)"
  card-border: "light-dark(rgba(0, 0, 0, 0.06), rgba(255, 255, 255, 0.07))"
  separator: "light-dark(rgba(0, 0, 0, 0.08), rgba(255, 255, 255, 0.09))"
  text: "light-dark(#1D1D1F, #F5F5F7)"
  text-secondary: "light-dark(#515154, #A1A1A6)"
  text-tertiary: "light-dark(#636366, #97979C)"
  field-fill: "light-dark(#EFEFF2, #303034)"
  field-border: "light-dark(rgba(0, 0, 0, 0.10), rgba(255, 255, 255, 0.09))"
  control-fill: "light-dark(rgba(0, 0, 0, 0.07), rgba(255, 255, 255, 0.11))"
  control-fill-hover: "light-dark(rgba(0, 0, 0, 0.11), rgba(255, 255, 255, 0.17))"
  nav-selection: "light-dark(rgba(0, 0, 0, 0.07), rgba(255, 255, 255, 0.11))"
  accent: "light-dark(#0B63D6, #4DA3FF)"
  accent-fill: "light-dark(#0B63D6, #166BE4)"
  accent-fill-hover: "light-dark(#0957BE, #1561D6)"
  ok: "light-dark(#1B7F39, #30D158)"
  warn: "light-dark(#9B5A00, #FFB340)"
  destructive: "light-dark(#C4271A, #FF6961)"
  destructive-fill: "light-dark(rgba(255, 59, 48, 0.10), rgba(255, 69, 58, 0.16))"
  brand-red: "#B5341F"
  tile-tagout-from: "#E0523B"
  tile-tagout-to: "#A32A18"
  tile-general-from: "#9AA0A8"
  tile-general-to: "#6B717B"
  tile-repositories-from: "#4FA3FF"
  tile-repositories-to: "#2E6FE6"
  tile-sync-from: "#4ED27A"
  tile-sync-to: "#1DA555"
  tile-notifications-from: "#FF8A65"
  tile-notifications-to: "#EE463C"
  tile-diagnostics-from: "#B084FF"
  tile-diagnostics-to: "#7847DB"
typography:
  page-title:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Helvetica Neue', sans-serif"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: "28px"
    letterSpacing: "-0.01em"
  section-header:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "15px"
    fontWeight: 600
    lineHeight: "20px"
  app-title:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "15px"
    fontWeight: 600
    lineHeight: "20px"
  sidebar-row:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "14px"
    fontWeight: 600
    lineHeight: "18px"
  row-title:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: "18px"
  body:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: "18px"
  button:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: "16px"
  caption:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: "16px"
  micro:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
    fontSize: "11px"
    fontWeight: 400
    lineHeight: "14px"
  badge:
    fontFamily: "ui-monospace, 'SF Mono', SFMono-Regular, Menlo, monospace"
    fontSize: "11px"
    fontWeight: 600
    lineHeight: "14px"
  mono-data:
    fontFamily: "ui-monospace, 'SF Mono', SFMono-Regular, Menlo, monospace"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: "16px"
  mono-log:
    fontFamily: "ui-monospace, 'SF Mono', SFMono-Regular, Menlo, monospace"
    fontSize: "11px"
    fontWeight: 400
    lineHeight: "16px"
rounded:
  sm: "8px"
  field: "9px"
  well: "10px"
  card: "16px"
  tile-sm: "8px"
  tile-md: "9px"
  pill: "999px"
spacing:
  2xs: "2px"
  xs: "4px"
  sm: "6px"
  md: "8px"
  row: "10px"
  lg: "12px"
  xl: "16px"
  gutter: "26px"
components:
  button-primary:
    backgroundColor: "{colors.accent-fill}"
    textColor: "#FFFFFF"
    typography: "{typography.button}"
    rounded: "{rounded.pill}"
    padding: "0 14px"
    height: "30px"
  button-primary-hover:
    backgroundColor: "{colors.accent-fill-hover}"
  button-secondary:
    backgroundColor: "{colors.control-fill}"
    textColor: "{colors.text}"
    typography: "{typography.button}"
    rounded: "{rounded.pill}"
    padding: "0 14px"
    height: "30px"
  button-secondary-hover:
    backgroundColor: "{colors.control-fill-hover}"
  button-destructive:
    backgroundColor: "{colors.destructive-fill}"
    textColor: "{colors.destructive}"
    typography: "{typography.button}"
    rounded: "{rounded.pill}"
    padding: "0 14px"
    height: "30px"
  button-quiet:
    backgroundColor: "transparent"
    textColor: "{colors.text}"
    typography: "{typography.button}"
    rounded: "{rounded.pill}"
    padding: "0 9px"
    height: "30px"
  button-quiet-hover:
    backgroundColor: "{colors.control-fill}"
  icon-action-button:
    backgroundColor: "transparent"
    textColor: "{colors.text-secondary}"
    rounded: "{rounded.sm}"
    size: "28px"
  search-field:
    backgroundColor: "{colors.field-fill}"
    textColor: "{colors.text}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    padding: "0 9px"
    height: "30px"
  chrome-field:
    backgroundColor: "{colors.field-fill}"
    textColor: "{colors.text}"
    typography: "{typography.body}"
    rounded: "{rounded.field}"
    padding: "0 10px"
    height: "32px"
  card:
    backgroundColor: "{colors.card}"
    rounded: "{rounded.card}"
  sidebar-row:
    backgroundColor: "transparent"
    textColor: "{colors.text}"
    typography: "{typography.sidebar-row}"
    rounded: "{rounded.well}"
    padding: "0 8px"
    height: "40px"
  sidebar-row-selected:
    backgroundColor: "{colors.nav-selection}"
    textColor: "{colors.text}"
    typography: "{typography.sidebar-row}"
    rounded: "{rounded.well}"
    padding: "0 8px"
    height: "40px"
  section-header:
    textColor: "{colors.text}"
    typography: "{typography.section-header}"
    padding: "0 0 0 12px"
  status-badge:
    backgroundColor: "color-mix(in srgb, {colors.ok} 14%, transparent)"
    textColor: "{colors.ok}"
    typography: "{typography.badge}"
    rounded: "{rounded.pill}"
    padding: "0 8px"
    height: "20px"
  chevron-pill:
    backgroundColor: "{colors.control-fill}"
    textColor: "{colors.text}"
    rounded: "{rounded.pill}"
    height: "30px"
    width: "69px"
  icon-tile:
    backgroundColor: "linear-gradient(135deg, {colors.tile-repositories-from}, {colors.tile-repositories-to})"
    textColor: "#FFFFFF"
    rounded: "{rounded.tile-md}"
    size: "32px"
---

# Design System: TagOut

## Overview

**Creative North Star: "The Calm Switchboard"**

TagOut's settings window is a native macOS settings app sitting next to Rex and System Settings. It follows the system's own grammar — a rounded rail with gradient icon tiles, a search field above the app's identity, grouped rounded panels on a quiet ground, one capsule action control per view — and adds only what TagOut needs to be legible: a red tag mark, an eight-point lamp for truth, and tabular monospaced figures for paths, versions, counts and logs. The five-stop sidebar is the lid-close ritual in order: General (the runner), Repositories (the folders), Sync (the budget and exclusions), Notifications (the pings), Diagnostics (the log). The rail says where you are; the figures say whether the handoff is real.

Light and dark are both first-class. Every token in the frontmatter is a `light-dark(light, dark)` pair because every surface resolves from one dynamic color definition in `SettingsTheme.swift`; nothing forces a scheme, and there is no preferred appearance. Blue is the only action color: one filled blue pill per view marks the thing to press (Test connection, Send test, Open System Settings, Request permission). LOTO red survives only as the tag mark and as destructive or failed state text; it never becomes an action fill.

**Scope note.** The menu-bar extra in `MenuBarStyle.swift` and `MenuView` is unchanged and still uses the retired dark Graphite Console palette (ground, panel, seam, ink, action, lamps). It is out of scope for this document: do not copy its tokens, small-caps headers, or forced-dark surfaces into settings windows.

**Key Characteristics:**
- System light and dark from one dynamic palette; no forced scheme.
- Grouped white/charcoal cards on a ground surface, one step by tone, never shadow.
- 220pt sidebar with a rounded search field, six gradient icon tiles, and a capsule selection.
- One blue pill action per view; neutral pill for everything else; tinted red for destructive.
- Plain semibold section headers over 16pt cards — no small caps, no kickers, no numbered sections.
- Monospaced, tabular figures for paths, versions, counts, status strings, and log tails.
- Flat at rest: 1pt borders, hairline separators, and translucent control fills handle all state.

## Colors

The palette is neutral system grays in two synchronized schemes, one blue action family, three state tones, and six tile gradients inherited from the icon-tile idiom. Every surface, text, and control token is defined as a light/dark pair; the tile gradients and the brand red are the only static colors.

### Primary
- **Action Blue** (`{colors.accent}` for tint, focus ring, and link-like emphasis; `{colors.accent-fill}` and `{colors.accent-fill-hover}` for the solid pill): the only color that means "press this." Used on the primary pill, the focus stroke of fields, the drop-target stroke on Watched folders, and the `server.rack` / `folder.fill` / `sparkles` / `moon.stars.fill` muted-tile glyph tints.

### Secondary
- **Reachable Green** (`{colors.ok}`): lamp and status text for reachable, tagged, and healthy repos; authorized notification glyph and status badge.
- **Staged Amber** (`{colors.warn}`): lamp during a connection test or unauthorized permission, skipped-budget lamp and badge, flame-warm glyph, and the lid-budget timer tile tint.
- **Failed Red** (`{colors.destructive}` for text and glyphs, `{colors.destructive-fill}` for the destructive pill background): failed tests, denied notifications, missing folders, scan errors, and destructive actions.

### Neutral
- **Ground** (`{colors.ground}`): the detail pane background and window base.
- **Rail** (`{colors.sidebar}`): the left sidebar only.
- **Card** (`{colors.card}`): grouped panels, inset one tonal step from ground.
- **Hairline** (`{colors.card-border}`, `{colors.separator}`): 1pt borders on cards, pills, fields, and the chevron pill; 1pt row dividers, inset 16pt from the card's left edge.
- **Ink** (`{colors.text}`): titles, row labels, button labels, and body copy.
- **Secondary Ink** (`{colors.text-secondary}`): subtitles, explanations, policy values, and icon-action glyphs.
- **Tertiary Ink** (`{colors.text-tertiary}`): placeholders, helper captions, version footer, and the idle lamp.
- **Field Surface** (`{colors.field-fill}` with `{colors.field-border}`): text fields, search field, and the log well.
- **Control Fill** (`{colors.control-fill}`, `{colors.control-fill-hover}`, `{colors.nav-selection}`): translucent overlays for secondary pills, the chevron pill, muted icon tiles, sidebar hover/selection, icon-action hover, and row controls.
- **Brand Red** (`{colors.brand-red}`): static LOTO red for the tag mark only.

### Named Rules
**The One Blue Rule.** Blue is action, never decoration. At most one filled primary pill appears in a view; the second action steps down to secondary, and destructive actions always use the tinted red pill. Sidebar selection is never blue.

**The Paired Token Rule.** Every color that can appear in both appearances is defined once as a light/dark pair. Adding a static hex to a settings surface is a bug unless it is the brand red or a tile gradient.

**The Red Tag Rule.** LOTO red marks the product (the tag tile) and warns (destructive, failed). It is never a background for a neutral state and never the selection color.

### Tile gradients
Six rounded-square tiles carry white SF Symbols over diagonal top-leading-to-bottom-trailing gradients: tag (TagOut brand mark, 32pt), general (gray gears), repositories (blue folder), sync (green arrows), notifications (orange-red bell), diagnostics (purple stethoscope). Each is a pair of tokens (`tile-*-from`, `tile-*-to`).

## Typography

**Display Font:** none — native macOS settings surfaces never use a display face.
**Body Font:** SF Pro (system sans, `-apple-system`) at Text/Display optical sizes.
**Label/Mono Font:** SF Mono (`ui-monospace`) for machine facts only.

**Character:** Plain, tight, and system-native. Hierarchy comes from weight and a small size ramp (22 / 15 / 14 / 13 / 12 / 11), not from case tricks or decorative faces. Words for humans are sentence case in SF Pro; words for machines — paths, bundle ids, log tails, status strings, versions, counts — are SF Mono with tabular digits. The old Graphite Console's uppercase tracked panel labels are retired with that world.

### Hierarchy
- **Page title** (bold 700, 22/28, −0.01em): the single detail-pane title beside the chevron pill; the largest thing in the window.
- **Section header** (semibold 600, 15/20): plain sentence-case header sitting 12pt in from the card edge, 6pt above its card.
- **App title** (semibold 600, 15/20): "TagOut" in the sidebar identity row, with an 11pt mono status line beneath it (live work state, attention, or where the handoff goes: "Runner: host" / "Local staging").
- **Sidebar row** (semibold 600, 14/18): page names beside their 28pt tiles.
- **Row title** (medium 500, 14/18): the label at the start of every card row (Runner host, Tag out when, Battery guard, Bundle, Version) and key in policy rows.
- **Body** (regular 400, 13/18): pane intro lines, log-pane explanations, disclosure labels, and placeholder text.
- **Button** (semibold 600, 13/16): every pill label, including secondary and destructive.
- **Caption** (regular 400, 12/16, medium for mono status lines): row subtitles, helper text, "Previously tested", "skips tag-out below 20% unplugged", and secondary values.
- **Micro** (regular 400, 11/14): "Flame = keep warm" footnote and log-path footnote in SF Pro; the sidebar version footer sits at this size in SF Mono tabular (see Mono data).
- **Badge** (monospaced semibold 600, 11/14): status capsules ("not found", tag state raw values).
- **Mono data** (regular/medium 400–500, 12/16, tabular digits): file paths, bundle id, version, status strings, timestamps, and the lid-budget readout.

### Named Rules
**The Figure Rule.** Anything a machine produced — paths, versions, counts, bundle ids, status strings, timestamps, log lines — is set in SF Mono, tabular digits for anything that changes in place. Anything a person reads as a label or sentence stays in SF Pro.

**The Sentence-Case Rule.** Headers are plain sentence-case words (Runner, Trigger, System, Watched folders, Last handoff). No uppercase, no letter-spacing, no numbering, no kicker line above a section.

## Layout

A fixed-width macOS settings window, 760pt wide and 520pt minimum/ideal content height (760×548 including the title bar). The content runs under a transparent title bar (`fullSizeContentView`), so the traffic lights sit inside the sidebar; the sidebar's search field leaves 48pt of top padding for them.

- **Sidebar, 220pt fixed:** 12pt side padding for search, then the identity row (32pt TagOut tile, app name, 11pt mono status line) with 14pt top and 10pt bottom padding. Navigation rows sit in an 8pt horizontal inset, 40pt tall, 3pt apart, with 4pt top padding. General, Repositories, Sync, Notifications stack at the top; Diagnostics and the 11pt "Version x.y.z" footer are anchored at the bottom. When a search query is active the footer and split disappear and matches replace the rail.
- **Detail pane:** a header row (chevron pill, 14pt gap, 22pt page title) inset 26pt horizontally with 12pt top and 6pt bottom padding. Below it a single vertical `ScrollView` of section blocks stacked 16pt apart, inset 26pt left and right, 2pt top, 20pt bottom. Every pane except General opens with a 13pt secondary subtitle; General starts directly at the Runner section so runner, trigger, and the System toggles show at the fold.
- **Card rows:** 16pt horizontal padding, 10pt vertical by default, 8pt for tight pattern lists, 11pt for fixed-policy rows. Row internal gap is 12pt between tile, text, and control; title-to-caption stack is 2–4pt.
- **Section blocks:** 6pt between header and card; header text carries 12pt leading inset.
- **No responsive breakpoints.** Desktop-only fixed window; content scrolls vertically rather than reflowing.

### Named Rules
**The 26pt Gutter Rule.** Every detail pane aligns its header and content to the same 26pt left gutter; only section headers indent 12pt deeper to sit optically on the card's label column.

**The Fold Rule.** General's first screen shows the runner link, the trigger choice, and the System toggles without scrolling. Anything that pushes those below the fold belongs lower in the pane.

## Elevation & Depth

Flat, with no shadows anywhere. Depth is tonal and linear: ground → card is one step of lightness, separated by a 1pt card border; rows divide with 1pt hairlines inset 16pt from the left; controls and hover/selection states are translucent overlays of black-in-light or white-in-dark. The log well recesses by using the field fill with a 1pt border and a 22pt bottom gradient fade from transparent to the field fill. There is no blur, no glow, and no drop shadow on any primitive.

### Named Rules
**The No-Shadow Rule.** Nothing in Settings casts a shadow. If two surfaces need separating, step the tone, add a 1pt border, or add a hairline divider — never a shadow.

**The Overlay Rule.** Hover, selection, and secondary controls use translucent control fills that flip with appearance, not hard-coded gray values. Selection is a 10pt rounded fill behind the row, never a left bar or accent tint.

## Shapes

Rounded, native, and consistent by role. Cards take 16pt continuous corners. Sidebar rows and the log well take 10pt. Text fields take 9pt, the search field and icon-action buttons take 8pt. Pill buttons, status badges, and the chevron pill are full capsules. Icon tiles are rounded squares at 29% of their side (28pt tile → 8pt radius, 32pt tile → 9pt radius) with a 0.5pt white-18% inner border and a white semibold SF Symbol at 48% of tile size. Dividers are 1pt lines. The primary filled control is always a capsule; the only rectangular filled control is the sidebar selection capsule and cards.

### Named Rules
**The Capsule-Action Rule.** Every standalone button is a capsule, full stop. Rectangular actions, square icon buttons with visible resting fills, and bordered macOS push buttons do not appear in settings; quiet icon-only actions are flat until hover, then take an 8pt fill.

## Components

### Buttons
- **Shape:** capsule (999px), 30pt minimum height, 14pt horizontal padding (9pt for quiet), 13pt semibold labels, one line.
- **Primary:** solid action blue (`accent-fill`) with white text; hovers to `accent-fill-hover`. Reserved for the one action that moves the task forward in a view.
- **Secondary:** translucent control fill with a 1pt card-border stroke and primary ink; hovers to the stronger control fill. Used for every supporting action: Add, Add folder…, Scan for active repos, Rescan, Refresh, Reveal staged snapshots, Open README…, Reveal log folder, and the "Previously tested" host shortcuts.
- **Destructive:** destructive ink on the 10–16% destructive fill, deepening to full fill opacity on hover; used for Clear staged and Reset all TagOut settings…, pushed to the trailing edge with a spacer and always confirmed by a native alert.
- **Quiet:** transparent at rest, control fill on hover; the fallback for low-weight actions.
- **States:** pressed drops the whole pill to 0.75 opacity; disabled drops to 0.45 opacity; hover is background-only, with no scale or lift.
- **Icon-only:** 28×28pt plain button, 13pt semibold SF Symbol in secondary ink (warm amber for an active flame, red for a missing folder), 8pt rounded control fill on hover only, with tooltip and accessibility label.

### Cards / Containers
- **Corner Style:** 16pt continuous.
- **Background:** card token over ground; cards never float with shadows.
- **Border:** 1pt card-border; 2pt accent stroke only while a folder is dragged over the Watched folders card.
- **Internal Padding:** 16pt horizontal; 10pt vertical per row (8pt tight, 11pt policy); 1pt separators inset 16pt from the left.
- **Section header:** 15pt semibold sentence-case title, 12pt leading inset, 6pt above the card.

### Inputs / Fields
- **Chrome field:** 32pt tall, 9pt continuous corners, field fill, 1pt field border, 10pt horizontal padding, 13pt medium text; monospaced when the value is a machine string (runner host, exclusion pattern). Placeholder is tertiary ink.
- **Search field:** 30pt tall, 8pt corners, 9pt horizontal padding, 12pt semibold magnifying glass and optional clear button, 13pt text; lives at the top of the sidebar.
- **Focus:** border becomes the 1.5pt accent stroke. No glow or outer ring token.
- **Segmented picker and native switch:** stock macOS controls, tinted with the accent fill; the trigger picker is fixed at 220pt wide.
- **Error:** inline red caption with a 12pt `exclamationmark.triangle.fill` glyph; failed tests render a monospaced status line with check or x icon beside the field. Errors name the recovery in plain words.

### Chips
- **Status badge:** 20pt tall capsule, 8pt horizontal padding, 11pt semibold monospaced text, tone color at full strength over a 14% tint of the same tone. Tones map through `stateTone`: failed/error → destructive, skipped budget → warning amber, everything else → reachable green. Used for "not found" and per-repo tag state in Last handoff.
- **History pills:** "Previously tested" hosts are secondary pills, not chips, because they are buttons.

### Navigation
- **Sidebar row:** 40pt tall, 10pt rounded selection capsule in the translucent nav-selection fill (hover 60% of it), 28pt gradient icon tile, 10pt gap, 14pt semibold page title. Never tinted blue; selected rows carry the `.isSelected` accessibility trait.
- **Chevron pill:** a 69×30pt capsule split by a 1pt, 16pt-tall vertical hairline, holding back and forward chevrons at 12pt semibold in 34pt-wide hit areas; enabled ink vs. 45%-opacity tertiary ink when disabled. Real back/forward history across visited panes; page title sits 14pt to its right.
- **Sidebar identity and search:** search filters by page title and keyword list, collapsing the rail to matching rows ("No Results" when empty).

### Signature Components
- **IconTile:** the five-stop rail's gradient rounded squares plus the TagOut brand tile. Palette tokens are `tile-tagout-*`, `tile-general-*`, `tile-repositories-*`, `tile-sync-*`, `tile-notifications-*`, `tile-diagnostics-*`; glyphs are white SF Symbols at semibold (gearshape.fill, folder.fill, arrow.left.arrow.right, bell.fill, stethoscope, tag.fill), 48% of tile size, inside a rounded square at 29% radius with a 0.5pt white-18% inner stroke. Decorative, hidden from accessibility.
- **MutedIconTile:** 30pt rounded square (27% radius) filled with control fill, holding a 13.5pt semibold SF Symbol tinted by role (accent for server/folder/sparkles/moon, ok/warn for bell, destructive for a missing folder). The leading icon inside a card row.
- **Lamp:** 8pt filled circle, no ring, no glow, hidden from accessibility; the state is always repeated in adjacent text. Tones: idle tertiary ink, testing/permission-needed/dry-warm amber, reachable/tagged green, failed/error red. A lamp is the only status dot in the system.
- **Shared row anatomy:** leading 30pt muted tile or 8pt lamp, 12pt gap, 14pt medium title with optional 12pt secondary subtitle (2–4pt stack), spacer, trailing control (native switch, segmented picker, capsule pill, icon actions, or status badge).

## Do's and Don'ts

### Do:
- **Do** define every appearance-dependent color as a `light-dark()` pair in the frontmatter and resolve both from one source; test both appearances before calling a surface done.
- **Do** follow the One Blue Rule: one filled primary pill per view, every other action secondary or quiet, destructives tinted red.
- **Do** set every machine fact — paths, versions, bundle id, counts, status strings, timestamps, log lines — in SF Mono with tabular digits.
- **Do** keep section headers as plain 15pt semibold sentence-case words over 16pt cards, with no kicker above them.
- **Do** use 26pt detail gutters, 16pt between section blocks, 16pt card side padding, and 10pt card row padding.
- **Do** confirm every destructive action with a native alert and name the recovery in every error line.
- **Do** use SF Symbols only, one semibold weight, and give every icon-only button a tooltip and accessibility label.
- **Do** keep a plain-language subtitle on panes that need one, and explain any domain term (session, tag-out, warm) where it appears.

### Don't:
- **Don't** reuse the legacy dark Graphite Console palette, uppercase tracked panel labels, or forced-dark scheme from the menu-bar extra in settings surfaces.
- **Don't** put shadows, floating cards, glows, or blur behind any settings surface.
- **Don't** tint the sidebar selection blue, use a left selection bar, or turn brand red into a button fill.
- **Don't** use glyph icons, icon fonts, or mixed icon weights in place of SF Symbols.
- **Don't** use static hex colors for surfaces, text, controls, or state tones outside the brand red and tile gradients.
- **Don't** invent display faces or decorative type; the native system stack is the whole type system.
- **Don't** add a second accent color for a pane, or use amber/green/red decoratively outside state meaning.
- **Don't** dump raw `defaults` commands into the primary flow; they stay as 12pt tertiary footnotes with monospaced text.
