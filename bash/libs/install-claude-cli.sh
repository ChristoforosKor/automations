#!/usr/bin/env bash
# Installs the Claude Code CLI on a Linux VM.
# Usage: bash install-claude-cli.sh
set -euo pipefail

echo "==> Checking prerequisites..."
need_pkgs=()
command -v curl >/dev/null 2>&1 || need_pkgs+=(curl)
command -v git  >/dev/null 2>&1 || need_pkgs+=(git)

if [ "${#need_pkgs[@]}" -gt 0 ]; then
  SUDO=""
  [ "$(id -u)" -ne 0 ] && SUDO="sudo"
  echo "==> Installing: ${need_pkgs[*]}"
  if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update -y && $SUDO apt-get install -y "${need_pkgs[@]}" ca-certificates
  elif command -v dnf >/dev/null 2>&1; then
    $SUDO dnf install -y "${need_pkgs[@]}"
  elif command -v yum >/dev/null 2>&1; then
    $SUDO yum install -y "${need_pkgs[@]}"
  else
    echo "Unsupported package manager. Install manually: ${need_pkgs[*]}" >&2
    exit 1
  fi
fi

echo "==> Installing Claude Code (native installer)..."
curl -fsSL https://claude.ai/install.sh | bash

# Make sure ~/.local/bin is on PATH for future shells
if ! echo "$PATH" | tr ':' '\n' | grep -qx "$HOME/.local/bin"; then
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    [ -f "$rc" ] && ! grep -q '.local/bin' "$rc" && \
      echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$rc"
  done
  export PATH="$HOME/.local/bin:$PATH"
fi

echo "==> Verifying..."
claude --version

echo
echo "==> Starting login..."
echo "On a headless VM, copy the URL it prints and open it in a browser on another machine,"
echo "then paste the returned code back here."
if [ -t 0 ]; then
  claude auth login || {
    echo "'claude auth login' unavailable or failed; launching 'claude' instead (use /login inside)."
    claude
  }
else
  echo "No interactive terminal; run 'claude auth login' manually."
fi

echo
echo "Done."
