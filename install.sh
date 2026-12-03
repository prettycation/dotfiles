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

confirm() {
  printf '\n%s [y/N] ' "$1"
  if ! IFS= read -r reply; then
    return 1
  fi
  case "$reply" in
    [yY]|[yY][eE][sS]) return 0 ;;
    *) return 1 ;;
  esac
}

if "$vps"; then
  DOTFILES_HEADLESS=1 "$chezmoi" init "--source=$script_dir"
  "$chezmoi" diff --no-pager "--source=$script_dir"
  if [ ! -t 0 ] || ! confirm 'Apply the VPS configuration?'; then
    exit 0
  fi

  printf '%s\n' 'Applying the VPS configuration...'
  "$chezmoi" apply "--source=$script_dir"
  printf '%s\n' 'VPS configuration applied.'

  zsh_path="$(command -v zsh)"
  login_shell="$(getent passwd "$(id -u)" | cut -d: -f7)"
  if [ ! "$login_shell" -ef "$zsh_path" ] &&
     confirm 'Set Zsh as the default shell for future SSH logins?'; then
    if ! chsh -s "$zsh_path"; then
      printf '%s\n' 'Could not change the default login shell.' >&2
    fi
  fi

  printf '%s\n' 'Starting Zsh...'
  exec "$zsh_path" -l
fi

exec "$chezmoi" init "--source=$script_dir" "$@"
