#!/usr/bin/env bash
# TagOut runner host prerequisites — Linux on your tailnet.
# Supports Debian/Ubuntu (apt) and Fedora/RHEL/Rocky/Alma/CentOS (dnf).
# Run on the runner host as root (sudo bash setup-runner.sh). Idempotent.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "run as root (sudo bash setup-runner.sh)" >&2
  exit 1
fi

TARGET_USER="${SUDO_USER:-${USER:-}}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
  echo "run as a normal user with sudo (sudo bash setup-runner.sh), not as root" >&2
  exit 1
fi
if ! id "$TARGET_USER" >/dev/null 2>&1; then
  echo "target user not found: $TARGET_USER" >&2
  exit 1
fi

if [ ! -r /etc/os-release ]; then
  echo "cannot read /etc/os-release; unsupported Linux distribution" >&2
  exit 1
fi
# shellcheck disable=SC1091
. /etc/os-release
OS_ID="${ID:-unknown}"
PKG=""
case "$OS_ID" in
  debian|ubuntu) PKG=apt ;;
  fedora|rhel|centos|rocky|almalinux) PKG=dnf ;;
  *)
    echo "unsupported Linux distribution: $OS_ID (supported: Debian, Ubuntu, Fedora, RHEL, CentOS, Rocky, AlmaLinux)" >&2
    exit 1
    ;;
esac
if [ ! -d /run/systemd/system ]; then
  echo "systemd is required" >&2
  exit 1
fi

echo "==> 1/4 Tailscale"
if ! command -v curl >/dev/null 2>&1; then
  case "$PKG" in
    apt) apt-get update && apt-get install -y ca-certificates curl gnupg ;;
    dnf) dnf -y install ca-certificates curl ;;
  esac
fi
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
else
  echo "tailscale already installed: $(tailscale version | head -1)"
fi

echo ""
echo "==> 2/4 Docker (official packages where needed)"
if ! command -v docker >/dev/null 2>&1; then
  case "$PKG" in
    apt)
      apt-get update
      apt-get install -y ca-certificates curl gnupg
      install -m 0755 -d /etc/apt/keyrings
      # shellcheck disable=SC1091
      . /etc/os-release
      CODENAME="${VERSION_CODENAME:-}"
      if [ -z "$CODENAME" ] && command -v lsb_release >/dev/null 2>&1; then
        CODENAME="$(lsb_release -sc)"
      fi
      if [ -z "$CODENAME" ]; then
        echo "could not determine Debian/Ubuntu codename for Docker repo" >&2
        exit 1
      fi
      rm -f /etc/apt/keyrings/docker.gpg
      curl -fsSL "https://download.docker.com/linux/${ID}/gpg" | gpg --batch --yes --dearmor -o /etc/apt/keyrings/docker.gpg
      chmod a+r /etc/apt/keyrings/docker.gpg
      echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${ID} ${CODENAME} stable" > /etc/apt/sources.list.d/docker.list
      apt-get update
      apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
      ;;
    dnf)
      dnf -y install ca-certificates curl
      DOCKER_OS="$OS_ID"
      case "$OS_ID" in
        rocky|almalinux|centos) DOCKER_OS=centos ;;
      esac
      curl -fsSL "https://download.docker.com/linux/${DOCKER_OS}/docker-ce.repo" -o /etc/yum.repos.d/docker-ce.repo
      dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
      ;;
  esac
else
  echo "docker already installed: $(docker --version)"
fi
if ! docker compose version >/dev/null 2>&1; then
  echo "installing Docker Compose plugin"
  case "$PKG" in
    apt)
      apt-get update
      if apt-cache show docker-compose-plugin >/dev/null 2>&1; then
        apt-get install -y docker-compose-plugin
      elif apt-cache show docker-compose-v2 >/dev/null 2>&1; then
        apt-get install -y docker-compose-v2
      else
        echo "Docker Compose plugin is not in apt; install Docker's official compose plugin and re-run" >&2
        exit 1
      fi
      ;;
    dnf) dnf -y install docker-compose-plugin ;;
  esac
fi
systemctl enable --now docker >/dev/null 2>&1 || systemctl enable --now docker
echo "docker service: $(systemctl is-active docker)"

echo ""
echo "==> 3/4 docker group for $TARGET_USER"
if [ "$TARGET_USER" != "root" ]; then
  if ! id -nG "$TARGET_USER" | tr ' ' '\n' | grep -qx docker; then
    usermod -aG docker "$TARGET_USER"
    echo "added $TARGET_USER to docker group — reconnect SSH once before installing the runner"
  else
    echo "$TARGET_USER already in docker group"
  fi
fi

echo ""
echo "==> 4/4 done"
echo "Next: join the tailnet with: sudo tailscale up"
echo "Then return to TagOut Settings -> Runner and check the server again."
