# TagOut runner: server setup runbook

Warm container, tailnet-only, no published ports. TagOut drives everything
over Tailscale SSH (`opencode` CLI on the runner). The phone sidecar
(`opencode serve`) is opt-in and binds to the tailnet only.

## 0. What you need

- A Linux server with systemd and SSH access. The setup scripts support
  Debian, Ubuntu, Fedora, RHEL, CentOS, Rocky, and AlmaLinux.
- SSH key login from your Mac (`ssh <user>@<host>` should work without a
  password).
- A normal SSH user. Do not use root; the wizard needs passwordless sudo
  for that user to install packages.

The easiest path is in the app: **Settings → Runner → Check server**, then
follow the guided steps. The manual path below does the same work from a
terminal.

## 1. Install prerequisites

Copy the runner folder and run the setup script on the server:

```sh
scp -r runner <user>@<host>:/tmp/tagout-runner
ssh -t <user>@<host>
sudo bash /tmp/tagout-runner/setup-runner.sh
```

The script installs Tailscale, Docker (official packages), and the Docker
Compose plugin. It adds your SSH user to the docker group and starts Docker.
It is safe to re-run.

## 2. Join the tailnet

On the server:

```sh
sudo tailscale up
tailscale status
```

Approve the login URL in a browser if `tailscale up` asks. Note the
MagicDNS name; from here on prefer it over a LAN IP:

```sh
tailscale status
```

Reconnect SSH once after step 1 so the docker group is active for your user.

## 3. Deploy the runner

On the server:

```sh
sudo bash /tmp/tagout-runner/deploy-runner.sh
```

The deploy script creates the runner directories under your SSH user's home
(`~/tagout/repos` and `~/tagout/staging`), writes the compose `.env`, builds
the image, installs `tagout-runner.service`, and starts it.

Why the SSH user's home: TagOut rsyncs repos to `~/tagout/repos` on the host,
and the container sees that same directory at `/home/tagout/tagout/repos`.
The deploy script sets `TAGOUT_HOST_HOME` and `TAGOUT_UID` in
`/opt/tagout/runner/.env` so the container UID matches the SSH user and both
sides can write. You do not need a separate `tagout` host user.

## 4. Smoke test

From your Mac, over the tailnet:

```sh
ssh <magicdns> "docker exec -u tagout tagout-runner opencode --version"
# expect: 2.4.3 — must match your Mac (opencode --version)
```

## 4b. Model auth

The Mac keeps its live credential in the macOS keychain ("OpenCode Safe
Storage"). Copying `auth.json` ships a stale pointer, and the runner fails
with "API key has expired". Provision the credential inside the container
instead:

```sh
# from your Mac, over SSH as your normal user
ssh -t <magicdns> "docker exec -it -u tagout tagout-runner opencode auth login opencode-go"
# paste a fresh key from https://opencode.ai/console/account#api-keys
```

Verify:

```sh
ssh <magicdns> "docker exec -u tagout tagout-runner opencode auth list"
```

Optional provider env vars live in `~/.tagout-runner-env` on the runner host
(600, wired into compose), never committed.

## 4c. GitHub CLI

The runner image includes GitHub CLI (`gh`). To authenticate it for project
sessions, run the command shown in **Settings → Runner → Developer tools**.
It starts GitHub's device login flow inside the runner. The CLI config is kept
in a Docker volume, so it survives runner image updates and container rebuilds.

## 5. First handoff rehearsal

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
automates this once the runner is configured in Settings → General.

## Notes

- `docker-compose.yml` publishes nothing; SSH is the only shell in.
- The container's `tagout` user uses the SSH user's UID. Repos live under
  that user's home and are bind-mounted at `/home/tagout/tagout/repos`.
- `~/tagout/staging` is bind-mounted at the same path in `tagout-runner`.
  Session-tree exports land in `staging/sessions/<root>/` and the
  container imports them from there directly.
- Provider keys live on the runner (env or the container's auth store),
  never rsynced from the Mac. `.env` files are denied by the sync profile.
- The phone sidecar is behind a compose profile. The systemd unit starts
  only `tagout-runner`; run the script below to enable `tagout-serve`.

## 6. Phase 2: phone access (warm repos + OpenCode Mobile)

Warm repos exist so a repo is ready before you need it: every tag-out
prepares the runner dir even with no session running, and wake pulls it
like any other tag-out. Mark repos warm in Settings (flame icon) for daily
drivers only.

Setup once, as your normal SSH user:

```sh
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
exists, and tell the agent not to commit; tag-in diffs the working tree
against HEAD, so committed work is invisible to the pull.
