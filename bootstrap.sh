#!/bin/bash
# bootstrap.sh — zero-dependency entry point.
# Installs Ansible for the current OS, then runs the full provisioning playbook.

set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: ./bootstrap.sh [--host NAME] [--private-repo URL]

  --host NAME          name of this machine in your private inventory;
                       remembered in ~/.config/workstation/host
  --private-repo URL   clone your private repo first (needs the SSH keys:
                       run kp-unlock before)

Without a private inventory the machine is set up as localhost.
WORKSTATION_PRIVATE_DIR: folder of the private repo, with inventory/hosts.yml
                         (default ~/workspace/nas/homelab)
USAGE
}

HOST_NAME=""
PRIVATE_REPO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --host)         HOST_NAME="${2:?--host needs a name}"; shift 2 ;;
    --private-repo) PRIVATE_REPO="${2:?--private-repo needs a URL}"; shift 2 ;;
    -h|--help)      usage; exit 0 ;;
    *)              echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
# Ansible reads ansible.cfg (inventory, roles_path) from the current directory.
cd "$ROOT_DIR"

detect_os() {
  if [ "$(uname)" = "Darwin" ]; then
    echo "macos"
  elif [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    echo "$ID"
  else
    echo "unknown"
  fi
}

run_as_root() {
  if [ "$EUID" -ne 0 ]; then sudo "$@"; else "$@"; fi
}

OS_ID="$(detect_os)"
echo "=== Workstation Bootstrap (OS: $OS_ID) ==="

case "$OS_ID" in
  macos)
    if ! command -v brew >/dev/null 2>&1; then
      echo "Error: Homebrew is required for macOS provisioning." >&2
      echo "Please install Homebrew first: https://brew.sh/" >&2
      exit 1
    fi
    # Ansible lives in its own uv venv: Apple's Python 3.9 is too old for
    # ansible-core >= 2.17. uv goes where the dev-tools role expects it, so the
    # role finds it and skips its own install.
    export PATH="$HOME/.local/bin:$PATH"
    UV_BIN="$HOME/.local/bin/uv"
    if [ ! -x "$UV_BIN" ]; then
      echo "Installing uv..."
      # The dotfiles put ~/.local/bin on PATH; keep the installer out of shell profiles.
      curl -LsSf https://astral.sh/uv/install.sh |
        env UV_INSTALL_DIR="$HOME/.local/bin" UV_NO_MODIFY_PATH=1 sh
    fi
    "$UV_BIN" tool install --python 3.13 "ansible-core>=2.17"
    ;;
  debian|ubuntu)
    run_as_root apt-get update -y
    # python3-pip is needed; ansible-core via pip ensures a current version
    # (the distro apt package is typically 2-3 years behind).
    run_as_root apt-get install -y python3-pip
    pip3 install --user --quiet "ansible-core>=2.17" || pip3 install --user --quiet --break-system-packages "ansible-core>=2.17"
    # Permanently add ~/.local/bin to PATH in ~/.bashrc so new terminals
    # also find the pip-installed ansible (not the outdated system package).
    if ! grep -q 'local/bin' "$HOME/.bashrc" 2>/dev/null; then
      echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
    fi
    export PATH="$HOME/.local/bin:$PATH"
    ;;
  *)
    echo "Unsupported OS: $OS_ID" >&2
    exit 1
    ;;
esac

# Repo git hooks (.githooks): reject emojis in commit messages and added lines.
if [ -d "$ROOT_DIR/.git" ] && command -v git >/dev/null 2>&1; then
  git -C "$ROOT_DIR" config core.hooksPath .githooks
fi

echo "Installing Ansible collections..."
ansible-galaxy collection install -r "$ROOT_DIR/requirements.yml"

# ── Private inventory (optional) ─────────────────────────────────────────────
HOST_FILE="$HOME/.config/workstation/host"
PRIVATE_DIR="${WORKSTATION_PRIVATE_DIR:-$HOME/workspace/nas/homelab}"
PRIVATE_INVENTORY="$PRIVATE_DIR/inventory/hosts.yml"
AGENT_SOCK="$HOME/.ssh/agent.sock"
if [ -S "$AGENT_SOCK" ]; then export SSH_AUTH_SOCK="$AGENT_SOCK"; fi

if [ -n "$HOST_NAME" ]; then
  mkdir -p "$(dirname "$HOST_FILE")"
  printf '%s\n' "$HOST_NAME" > "$HOST_FILE"
elif [ -f "$HOST_FILE" ]; then
  HOST_NAME="$(cat "$HOST_FILE")"
fi

if [ -n "$PRIVATE_REPO" ] && [ ! -e "$PRIVATE_DIR" ]; then
  echo "Cloning your private repo to $PRIVATE_DIR..."
  git clone "$PRIVATE_REPO" "$PRIVATE_DIR"
fi

PLAY_ARGS=(--limit localhost)
if [ -n "$HOST_NAME" ] && [ -f "$PRIVATE_INVENTORY" ]; then
  # connection=local: the entry may be meant for provisioning over SSH.
  PLAY_ARGS=(-i "$ROOT_DIR/ansible/inventory/hosts.yml" -i "$PRIVATE_INVENTORY" --limit "$HOST_NAME" -e ansible_connection=local)
  echo "Using the private inventory as $HOST_NAME."
elif [ -n "$HOST_NAME" ]; then
  echo "No private inventory at $PRIVATE_INVENTORY yet: setting up as localhost."
  echo "Next: put the KeePass database in place, run kp-unlock, then"
  echo "  ./bootstrap.sh --private-repo <URL of your private repo>"
fi

echo "Running provisioning playbook..."
if [ "$OS_ID" != "macos" ]; then
  # --ask-become-pass causes "Duplicate become password prompt" errors under WSL
  # when Ansible pipes the password to sudo. Pass it via env var instead.
  read -rsp "Enter your sudo password (for Ansible become): " ANSIBLE_BECOME_PASS
  echo
  # Workaround for Ubuntu 26.04+ where sudo modifies the prompt, breaking Ansible's become plugin.
  # We temporarily grant passwordless sudo and ensure it's removed when the script exits.
  echo "$ANSIBLE_BECOME_PASS" | sudo -S bash -c "echo \"$(whoami) ALL=(ALL) NOPASSWD:ALL\" > /etc/sudoers.d/99-ansible-nopasswd && chmod 0440 /etc/sudoers.d/99-ansible-nopasswd"
  trap 'sudo rm -f /etc/sudoers.d/99-ansible-nopasswd' EXIT
fi

# Always limited to one host: bootstrap provisions only the machine it runs on.
ansible-playbook "$ROOT_DIR/ansible/site.yml" "${PLAY_ARGS[@]}"
