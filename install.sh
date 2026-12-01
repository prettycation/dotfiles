#!/bin/sh

set -e

# POSIX way to get script's dir: https://stackoverflow.com/a/29834779/12156188
script_dir="$(cd -P -- "$(dirname -- "$(command -v -- "$0")")" && pwd -P)"
vps=false
if [ "${1:-}" = "--vps" ]; then
  vps=true
  shift
  if [ "$#" -ne 0 ]; then
    printf '%s\n' 'Usage: sh install.sh --vps' >&2
    exit 2
  fi
  if [ "$(uname -s)" != "Linux" ] || ! grep -qx 'ID=debian' /etc/os-release; then
    printf '%s\n' 'The VPS installer requires Debian.' >&2
    exit 1
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    if [ "$(id -u)" -eq 0 ]; then
      apt-get update
      apt-get install -y python3
    else
      sudo apt-get update
      sudo apt-get install -y python3
    fi
  fi
  bash "$script_dir/scripts/bootstrap/linux/bootstrap.sh"
  export PATH="$HOME/.local/bin:$PATH"
fi

if ! command -v chezmoi >/dev/null 2>&1; then
  bin_dir="$HOME/.local/bin"
  chezmoi="$bin_dir/chezmoi"
  if [ ! -x "$chezmoi" ]; then
    installer=$(mktemp)
    trap 'rm -f "$installer"' 0
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL https://get.chezmoi.io -o "$installer"
    elif command -v wget >/dev/null 2>&1; then
      wget -qO "$installer" https://get.chezmoi.io
    else
      echo "To install chezmoi, you must have curl or wget installed." >&2
      exit 1
    fi
    sh "$installer" -b "$bin_dir"
    rm -f "$installer"
    trap - 0
  fi
else
  chezmoi=chezmoi
fi

if "$vps"; then
  DOTFILES_HEADLESS=1 "$chezmoi" init "--source=$script_dir"
  "$chezmoi" diff "--source=$script_dir"
  if [ -t 0 ]; then
    printf '\nApply the VPS configuration? [y/N] '
    if IFS= read -r reply; then
      case "$reply" in
        y|Y|yes|YES|Yes) exec "$chezmoi" apply "--source=$script_dir" ;;
      esac
    fi
  fi
  exit 0
fi

exec "$chezmoi" init "--source=$script_dir" "$@"
