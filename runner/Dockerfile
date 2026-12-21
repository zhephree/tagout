# TagOut warm runner — Debian-based to match the runner host.
# One long-lived container, N per-repo workspaces. Phase 1: manual resume.
FROM node:22-bookworm-slim

ARG OPENCODE_VERSION=2.4.3

RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    ripgrep \
    procps \
    rsync \
    openssh-client \
    curl \
    ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# opencode v2 lives on the install-script/Homebrew channel, not npm
# (npm `opencode-ai` only has 1.x). Pin to the Mac-validated version.
# Installer drops to $HOME/.opencode/bin (root at build time) — copy to
# /usr/local/bin so the `tagout` user gets it on PATH.
RUN curl -fsSL https://opencode.ai/v2/install | bash -s -- --version ${OPENCODE_VERSION} --no-modify-path \
  && cp /root/.opencode/bin/opencode /usr/local/bin/opencode \
  && chmod 755 /usr/local/bin/opencode \
  && opencode --version

# Bind-mounted repos need the container user's uid to match the host's
# tagout uid (must match the runner host's tagout user) so rsync-over-ssh (host) and opencode/git
# (container) can both write the same files. `id -u tagout` on the host.
RUN useradd -u 1002 -m -s /bin/bash tagout
USER tagout
WORKDIR /home/tagout
RUN mkdir -p /home/tagout/tagout/repos /home/tagout/.local/share/opencode \
  && opencode --version

# Phase 1: keep the warm container up; TagOut triggers resume per repo.
# (Control endpoint + opencode serve wiring lands in Phase 2.)
CMD ["sleep", "infinity"]
