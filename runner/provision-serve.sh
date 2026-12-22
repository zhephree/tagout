#!/usr/bin/env bash
# TagOut runner phone access — opencode serve, tailnet-only.
# Run on the runner host as the SSH user. Idempotent: safe to re-run.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

HOST_HOME="$(sed -n 's/^TAGOUT_HOST_HOME=//p' .env 2>/dev/null | head -n1)"
HOST_HOME="${HOST_HOME:-$HOME}"

echo "==> 1/4 server password (standalone serve has no 'pair'; phone uses manual URL+password)"
PASS_FILE="$HOST_HOME/.tagout-serve-env"
if [ ! -f "$PASS_FILE" ]; then
  PASS=$(openssl rand -base64 24 | tr -d '\n')
  # opencode docs name it both ways across versions; set both, same value.
  printf 'OPENCODE_SERVER_PASSWORD=%s\nOPENCODE_PASSWORD=%s\n' "$PASS" "$PASS" > "$PASS_FILE"
  chmod 600 "$PASS_FILE"
  echo "generated a fresh password in $PASS_FILE (600)"
else
  echo "keeping existing $PASS_FILE — delete it to rotate, then re-run"
fi

echo ""
echo "==> 2/4 firewall: 4096 on tailscale0 only (SSH stays open everywhere)"
UFW=""
command -v ufw >/dev/null && UFW="sudo ufw"
[ -z "$UFW" ] && [ -x /usr/sbin/ufw ] && UFW="sudo /usr/sbin/ufw"
if [ -n "$UFW" ]; then
  $UFW allow 22/tcp >/dev/null
  $UFW allow in on tailscale0 to any port 4096 >/dev/null
  $UFW --force enable >/dev/null
  $UFW status | grep -E '^(22|4096|Status)' || true
else
  echo "no ufw — install it or restrict 4096 to tailscale0 some other way"
fi

echo ""
echo "==> 3/4 (re)start the serve sidecar"
docker compose --profile phone up -d --remove-orphans tagout-serve
sleep 3
docker ps --filter name=tagout-serve --format '{{.Names}} {{.Status}}'

echo ""
echo "==> 4/4 verify from your Mac (over the tailnet)"
TAILIP=$(tailscale ip -4 2>/dev/null | head -1 || true)
echo "health: curl -u opencode:PASSWORD http://<your-runner>:4096/api/info"
echo "  (expect healthy:true; password: cat $PASS_FILE on the runner)"
echo "phone:  OpenCode Mobile -> Manual -> http://<your-runner>:4096, user opencode"
echo "  MagicDNS works if the phone's Tailscale is on; else use $TAILIP:4096"
echo ""
echo "rules: phone sessions live in the same repos dirs tag-in pulls."
echo "tell the agent not to commit — tag-in diffs the working tree vs HEAD."
