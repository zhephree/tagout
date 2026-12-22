# TagOut — lid-close handoff for OpenCode (and future harnesses)

Shut the MacBook lid mid-turn and the agent keeps working on your home
server over Tailscale. Open the lid and the work syncs back — local
edits always win. The Mac sleeps normally; nothing is kept awake.

Status: working end-to-end on one Mac + one Debian runner.
Menu-bar app is Swift/SwiftUI, no Electron. Self-hosted, $0/month.

## Quickstart

Mac app (needs Xcode Command Line Tools + Tailscale):

```sh
./scripts/bundle.sh        # builds TagOut.app (ad-hoc signed)
cp -r TagOut.app /Applications/
cp scripts/com.zhephree.tagout.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.zhephree.tagout.plist
```

Runner (Linux box on your tailnet, needs systemd + SSH access):

```sh
# easiest: TagOut -> Settings -> Runner, then follow the guided setup
# manual: see runner/README.md
scp -r runner <user>@<host>:/tmp/tagout-runner
ssh -t <user>@<host>
sudo bash /tmp/tagout-runner/setup-runner.sh   # Tailscale + Docker
sudo tailscale up
sudo bash /tmp/tagout-runner/deploy-runner.sh  # build + systemd service
```

Then: allowlist repos in the app, set the runner's MagicDNS host,
start a turn, shut the lid.

## How it works

- **Tag-out** (lid close): `willSleep` → delta rsync over Tailscale SSH
  → session tree export (parent + subagent children) → remote resume, all
  under a power assertion inside a ~20s budget. Local staging when no host
  is set.
- **Tag-in** (lid open): pull the runner's `git diff`, apply with
  local-wins (stash-free `--3way` merge, markers + backups on conflict),
  and reconcile the session tree back (runner's new messages and subagents
  come home; local-only children go up). `session import` refuses existing
  ids, so updating a session is delete + import of the whole tree. Once the
  workspace is clean, the local session gets the same "continue exactly
  where you left off" nudge the runner got — skipped on conflicts or while
  the runner is still working (in that case tag-in retries every 20s, up to
  15 min, and pulls + nudges when the runner's turn ends).
- **Trigger**: `willSleep` / `didWake` — any system sleep by default. General →
  Trigger → "Lid closes only" reads the clamshell state at sleep and skips
  lid-open sleeps (clamshell mode never sleeps, so it isn't detected). Each
  sleep/wake logs the clamshell state; wake logs the last sleep reason
  (`Clamshell Sleep`, …), also shown in Diagnostics.
- **Tracking**: OpenCode v2 events via CLI (`session list/export`),
  never process uptime. Multi-repo, queued one at a time.

## Docs

- `docs/ADAPTERS.md` — harness-agnostic seam (Claude/Codex later)
- `docs/NOTARIZATION.md` — signing path when this leaves your machines
- `docs/UNINSTALL.md` — full removal
- `runner/README.md` — runner runbook (setup, auth, rehearsal)

## License

MIT — see [LICENSE](LICENSE).
