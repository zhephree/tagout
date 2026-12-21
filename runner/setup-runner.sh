#!/usr/bin/env bash
# TagOut runner host setup — Debian box on your tailnet.
# Run on the runner host over SSH. Idempotent: safe to re-run.
set -euo pipefail

echo "==> 1/3 Tailscale"
if ! command -v tailscale >/dev/null; then
  curl -fsSL https://tailscale.com/install.sh | sh
else
  echo "tailscale already installed: $(tailscale version | head -1)"
fi

echo ""
echo "Next: join the tailnet (pick ONE):"
echo "  sudo tailscale up                                  # interactive, approve URL in browser"
echo "  sudo tailscale up --authkey=tskey-auth-XXX         # headless, key from admin console -> Settings -> Keys"
echo "Then verify from your Mac:  tailscale status   # look for your runner's name"

echo ""
echo "==> 2/3 Docker (official repo)"
if ! command -v docker >/dev/null; then
  sudo apt-get update
  sudo apt-get install -y ca-certificates curl gnupg
  sudo install -m 0755 -d /etc/apt/keyrings
  . /etc/os-release
  curl -fsSL "https://download.docker.com/linux/${ID}/gpg" | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  sudo chmod a+r /etc/apt/keyrings/docker.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${ID} ${VERSION_CODENAME} stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
else
  echo "docker already installed: $(docker --version)"
fi

echo ""
echo "==> 3/3 docker group for $USER (re-login after, or use sg)"
if ! groups "$USER" | grep -q docker; then
  sudo usermod -aG docker "$USER"
  echo "added $USER to docker group — log out/in once before building"
else
  echo "$USER already in docker group"
fi

echo ""
echo "done. continue in runner/README.md step 2."
