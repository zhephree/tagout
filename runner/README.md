# TagOut runner — runner host setup runbook

Warm container, tailnet-only, no published ports. v1 drives everything
over Tailscale SSH (`opencode` CLI on the runner). Phase 2 adds one
more surface: `opencode serve` for the phone app, bound to the tailnet
only (UFW keeps 4096 off the LAN and the internet).

## 0. What you need

- Runner host reachable over your LAN/exit node, Debian, SSH access.
- A Tailscale auth key (admin console -> Settings -> Keys -> Generate,
  reusable, no expiry or 90-day) OR willingness to approve `tailscale up`
  interactively in a browser.

## 1. Base install (on the runner host, over SSH)

```sh
# from your Mac: copy + run
scp -r runner <user>@<runner-lan-ip>:/tmp/tagout-runner
ssh <user>@<runner-lan-ip>
sudo /tmp/tagout-runner/setup-runner.sh
```

## 2. Join the tailnet (on the runner host)

```sh
sudo tailscale up --authkey=tskey-auth-XXX   # headless, preferred
# or: sudo tailscale up                      # prints a URL, approve it
tailscale status                             # note its MagicDNS name
```

From your Mac: `tailscale status` — find your runner's name; both nodes must
see each other. From here on use the MagicDNS name, never the LAN IP.

## 3. Deploy the runner (on the runner host)

```sh
sudo mkdir -p /opt/tagout && sudo chown $USER /opt/tagout
cp -r /tmp/tagout-runner /opt/tagout/runner
cd /opt/tagout/runner
# repos bind mount: host ~/tagout/repos must exist, owned by tagout;
# container tagout uid (Dockerfile, 1002) must match `id -u tagout` on the host
sudo install -d -o tagout -g tagout /home/tagout/tagout/repos
docker build -t tagout-runner:phase1 .
sudo cp tagout-runner.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now tagout-runner
docker ps --filter name=tagout-runner
```

## 4. Smoke test (from your Mac, over the tailnet)

```sh
ssh <magicdns> "docker exec tagout-runner opencode --version"
# expect: 2.4.3 — must match your Mac (opencode --version)
```

## 4b. Model auth (once per credential rotation)

The Mac keeps its live credential in the macOS keychain ("OpenCode Safe
Storage") — copying `auth.json` alone ships a stale pointer, and the
runner fails with "API key has expired". Provision credentials IN the
container, never by copying the file:

```sh
# on your runner, as yourself:
sudo -u tagout -i
sg docker -c "docker exec -it -u tagout tagout-runner opencode auth login opencode-go"
# paste a fresh key from https://opencode.ai/console/account#api-keys
```

Verify: `docker exec -u tagout tagout-runner opencode auth list`
should show the integration as stored. Optional env override lives in
`/home/tagout/.tagout-runner-env` (600, wired via compose `env_file`,
never committed).

## 5. First handoff rehearsal (manual, proves the whole path)

On your Mac, in a test repo with an active session:

```sh
SESH=<session-id>   # from: opencode session list --format json
opencode session export $SESH > /tmp/handoff.json
scp /tmp/handoff.json <magicdns>:/tmp/
ssh <magicdns> "mkdir -p ~/tagout/repos/<repo> && <copy workdir over> && \
  docker exec -w /home/tagout/tagout/repos/<repo> tagout-runner \
  opencode session import /tmp/handoff.json"
```

Then resume on the runner and confirm it continues the turn. TagOut
automates exactly this in Phase 2/3 once the smoke test passes.

## Notes

- `docker-compose.yml` publishes nothing; SSH is the only shell in.
  `tagout-serve` uses host networking but binds 0.0.0.0 behind UFW,
  which only opens 4096 on `tailscale0`.
- Repos live in a host bind mount: `~/tagout/repos` is mounted at
  `/home/tagout/tagout/repos` in both containers. The Mac's rsync writes
  straight into it (delta + `--delete`), so there is no `docker cp` step
  for workdirs. The container's `tagout` uid must match the host's
  (`id -u tagout`, must match the runner host's tagout uid) so both sides can write; the image
  sets it explicitly.
- `~/tagout/staging` is bind-mounted at the same path in `tagout-runner`.
  Session-tree exports land in `staging/sessions/<root>/` and the
  container imports them from there directly. Tag-out fires a detached
  script (`docker exec -d ... tagout-apply-<root>`) that deletes the old
  root, imports root + children, then resumes — big trees import slower
  than the lid budget allows.
- Provider keys live on the runner (env or `~/.config/opencode`), never
  rsynced from the Mac. `.env` files are denied by the sync profile.
- The serve password lives only in `/home/tagout/.tagout-serve-env`
  (600) and your phone. Standalone `serve` can't `pair`, so the app
  connects manually: URL + user `opencode` + that password.

## 6. Phase 2: phone access (warm repos + OpenCode Mobile)

Warm repos exist so a repo is ready before you need it: every tag-out
prepares the runner dir even with no session running, and wake pulls it
like any other tag-out. Mark repos warm in Settings (flame icon) —
daily drivers only; a repo you rarely touch doesn't need to be warm.

Setup (once):

```sh
# on your runner, as the tagout user:
cd /opt/tagout/runner && ./provision-serve.sh
# prints the checks; password lives in ~/.tagout-serve-env
```

Phone (OpenCode Mobile, App Store / Play Store):

1. Tailscale on, signed into your tailnet.
2. Manual connection: `http://<your-runner>:4096`, user `opencode`,
   password from `~/.tagout-serve-env`.
3. Pick the repo project, start a session, work.

Wake the Mac and tag-in pulls the phone's changes with the usual
local-wins merge. Two rules: keep at least one repo warm so the dir
exists, and tell the agent not to commit — tag-in diffs the working
tree against HEAD, so committed work is invisible to the pull.
