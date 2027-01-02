#!/usr/bin/env bash
# Install an optional developer tool into the runner's persistent ~/.local/bin volume.
set -euo pipefail

TOOL="${1:-}"
case "$TOOL" in
  glab|tea|mise) ;;
  *) echo "usage: install-tool.sh <glab|tea|mise>" >&2; exit 2 ;;
esac

if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx tagout-runner; then
  echo "tagout-runner is not running" >&2
  exit 1
fi

docker exec -u tagout tagout-runner sh -lc '
  set -eu
  tool="$1"
  bin="$HOME/.local/bin"
  mkdir -p "$bin"

  case "$(uname -m)" in
    x86_64|amd64)
      glab_arch=amd64; tea_arch=amd64 ;;
    aarch64|arm64)
      glab_arch=arm64; tea_arch=arm64 ;;
    *)
      echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
  esac

  tmp="$(mktemp -d)"
  trap "rm -rf \"$tmp\"" EXIT

  case "$tool" in
    glab)
      version=1.141.0
      curl -fsSL "https://gitlab.com/gitlab-org/cli/-/releases/v${version}/downloads/glab_${version}_linux_${glab_arch}.tar.gz" -o "$tmp/glab.tar.gz"
      tar -xzf "$tmp/glab.tar.gz" -C "$tmp"
      install -m 0755 "$tmp/bin/glab" "$bin/glab"
      ;;
    tea)
      version=0.16.0
      curl -fsSL "https://gitea.com/gitea/tea/releases/download/v${version}/tea-${version}-linux-${tea_arch}" -o "$bin/tea"
      chmod 0755 "$bin/tea"
      ;;
    mise)
      version=v2027.1.1
      curl -fsSL https://mise.run | MISE_VERSION="$version" MISE_INSTALL_PATH="$bin/mise" sh
      ;;
  esac

  "$bin/$tool" --version >/dev/null 2>&1 || { echo "installed $tool but --version failed" >&2; exit 1; }
  echo "installed $tool"
' sh "$TOOL"
