#!/bin/sh

set -e # -e: exit on error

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

# POSIX way to get script's dir: https://stackoverflow.com/a/29834779/12156188
script_dir="$(cd -P -- "$(dirname -- "$(command -v -- "$0")")" && pwd -P)"
# exec: replace current process with chezmoi init
exec "$chezmoi" init "--source=$script_dir" "$@"
