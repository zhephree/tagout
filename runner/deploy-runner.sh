#!/usr/bin/env bash
# Deploy the TagOut runner from an uploaded runner directory.
# Run as root on the runner host (sudo bash deploy-runner.sh). Idempotent.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "run as root (sudo bash deploy-runner.sh)" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR=/opt/tagout/runner
NEXT_DIR=/opt/tagout/runner-next

command -v docker >/dev/null 2>&1 || { echo "docker is not installed — run setup-runner.sh first" >&2; exit 1; }
command -v systemctl >/dev/null 2>&1 || { echo "systemd is required" >&2; exit 1; }
[ -d /run/systemd/system ] || { echo "systemd is required" >&2; exit 1; }

HOST_USER="${SUDO_USER:-$(id -un)}"
HOST_UID="$(id -u "$HOST_USER")"
HOST_GROUP="$(id -gn "$HOST_USER")"
HOST_HOME="$(getent passwd "$HOST_USER" | cut -d: -f6 || true)"
[ -n "$HOST_HOME" ] || HOST_HOME="/home/$HOST_USER"
if [ "$HOST_UID" -eq 0 ]; then
  echo "refusing to run the runner container as root; connect as a normal user with sudo" >&2
  exit 1
fi

echo "==> 1/5 directories for $HOST_USER ($HOST_HOME)"
install -d -m 755 -o "$HOST_USER" -g "$HOST_GROUP" \
  "$HOST_HOME/tagout/repos" "$HOST_HOME/tagout/staging"
chown "$HOST_USER:$HOST_GROUP" "$HOST_HOME/tagout/repos" "$HOST_HOME/tagout/staging"

ENV_FILE="$HOST_HOME/.tagout-runner-env"
if [ ! -f "$ENV_FILE" ]; then
  install -m 600 -o "$HOST_USER" -g "$HOST_GROUP" /dev/null "$ENV_FILE"
  echo "created $ENV_FILE (empty; provider credentials are stored inside the container by auth login)"
fi
chown "$HOST_USER:$HOST_GROUP" "$ENV_FILE"
chmod 600 "$ENV_FILE"

echo "==> 2/5 stage runner files"
install -d -m 755 -o root -g root /opt/tagout
chown root:root /opt/tagout
rm -rf "$NEXT_DIR"
mkdir -p "$NEXT_DIR"
cp -a "$SCRIPT_DIR/." "$NEXT_DIR/"

# Compose reads this .env from the project directory. Keep host paths and the
# container UID aligned with the SSH user so rsync and the container both write.
cat > "$NEXT_DIR/.env" <<EOF
TAGOUT_UID=$HOST_UID
TAGOUT_HOST_HOME=$HOST_HOME
EOF
chmod 644 "$NEXT_DIR/.env"

echo "==> 3/5 build image"
cd "$NEXT_DIR"
TAGOUT_UID="$HOST_UID" TAGOUT_HOST_HOME="$HOST_HOME" docker compose build tagout-runner

echo "==> 4/5 swap runner files"
rm -rf "$APP_DIR"
mv "$NEXT_DIR" "$APP_DIR"

echo "==> 5/5 systemd service"
install -m 644 "$APP_DIR/tagout-runner.service" /etc/systemd/system/tagout-runner.service
systemctl daemon-reload
systemctl enable tagout-runner.service >/dev/null
systemctl restart tagout-runner.service
sleep 2
if ! systemctl is-active --quiet tagout-runner.service; then
  echo "service failed to start; recent logs:" >&2
  journalctl -u tagout-runner.service -n 30 --no-pager >&2 || true
  exit 1
fi
docker ps --filter name=^/tagout-runner$ --format '{{.Names}} {{.Status}}'
echo "runner deployed at $APP_DIR"
