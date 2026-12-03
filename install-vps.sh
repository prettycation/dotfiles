#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

if (( $# > 1 )); then
  fail 'Usage: bash install-vps.sh [branch]'
fi
branch="${1:-main}"
repository=https://github.com/prettycation/dotfiles.git
source_dir="${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi"

if [[ "$(uname -s)" != Linux ]] || ! grep -qx 'ID=debian' /etc/os-release; then
  fail 'The VPS installer requires Debian.'
fi

if ! command -v git >/dev/null || ! command -v python3 >/dev/null ||
   [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
  apt=(apt-get)
  if (( EUID != 0 )); then
    command -v sudo >/dev/null || fail 'Install Git, Python 3 and CA certificates as root first.'
    apt=(sudo apt-get)
  fi
  "${apt[@]}" update
  "${apt[@]}" install -y ca-certificates git python3
fi

git check-ref-format "refs/heads/$branch" || fail "Invalid branch: $branch"

if [[ -e "$source_dir" || -L "$source_dir" ]]; then
  if ! prefix="$(git -C "$source_dir" rev-parse --show-prefix 2>/dev/null)" || [[ -n "$prefix" ]]; then
    fail "$source_dir already exists and is not a Git checkout."
  fi

  origin="$(git -C "$source_dir" remote get-url origin 2>/dev/null)" ||
    fail "$source_dir has no origin remote."
  case "${origin%.git}" in
    https://github.com/prettycation/dotfiles | git@github.com:prettycation/dotfiles | ssh://git@github.com/prettycation/dotfiles) ;;
    *) fail "$source_dir belongs to a different Git repository." ;;
  esac

  current_branch="$(git -C "$source_dir" branch --show-current)"
  [[ "$current_branch" == "$branch" ]] ||
    fail "$source_dir is on '${current_branch:-detached HEAD}'. Switch to '$branch' before continuing."
  changes="$(git -C "$source_dir" status --porcelain)"
  [[ -z "$changes" ]] || fail "$source_dir has local changes. Review them before continuing."
  git -C "$source_dir" pull --ff-only origin "refs/heads/$branch"
else
  mkdir -p "$(dirname "$source_dir")"
  git clone --branch "$branch" -- "$repository" "$source_dir"
fi

cd "$source_dir"
exec sh ./install.sh --vps
