#!/usr/bin/env bash
set -euo pipefail

base=${1:-}
head=${2:-HEAD}
windows=false
arch=false
debian=false

if [[ -z "$base" || "$base" =~ ^0+$ ]] || ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  # Manual dispatches and pushes without a usable base check all platforms.
  windows=true arch=true debian=true
else
  changes=$(mktemp)
  trap 'rm -f "$changes"' EXIT
  # Treat renames as a deletion and addition so both platform paths are considered.
  git diff --name-only --no-renames -z "$base" "$head" -- > "$changes"
  while IFS= read -r -d '' path; do
    case "$path" in
      .github/workflows/bootstrap.yml|.github/tests/bootstrap-platforms.sh|Makefile|makefiles/bootstrap.mk|\
      .chezmoiroot|.chezmoiversion|home/.chezmoi.toml.tmpl|home/.chezmoiignore.tmpl|home/.chezmoiexternal.toml.tmpl)
        windows=true arch=true debian=true ;;
      # These application files have dedicated deployment suites.
      home/.chezmoitemplates/windows/windows-apps/flow-launcher/*|\
      home/.chezmoitemplates/windows/windows-apps/windhawk/*|\
      home/.chezmoitemplates/windows/windows-apps/chezmoi-save.lua.tmpl|\
      home/dot_config/yasb/matugen/*)
        continue ;;
      .github/tests/windows-bootstrap.ps1|scripts/bootstrap/windows/*|manifests/windows.*.json|\
      manifests/cargo.packages.json|home/.chezmoidata/cargo.packages.yaml|home/.chezmoidata/windows/*|\
      home/.chezmoiscripts/windows/*|home/.chezmoitemplates/windows/*|home/AppData/*|home/Documents/*|\
      home/dot_glzr/*|home/dot_config/wezterm/*|\
      home/dot_config/nushell/*|home/dot_config/intelli-shell/*|home/dot_config/yasb/*)
        windows=true ;;
      manifests/linux.arch.packages.json|home/.chezmoidata/linux/paru.packages.yaml|\
      home/.chezmoiscripts/linux/*convert-paru-export.sh.tmpl)
        arch=true ;;
      install-vps.sh|manifests/linux.debian.packages.json|manifests/linux.ubuntu.packages.json)
        debian=true ;;
      .github/tests/linux-bootstrap.sh|scripts/bootstrap/linux/*|install.sh|home/.chezmoidata/linux/*|\
      home/.chezmoiscripts/linux/*|home/dot_config/niri/*|home/dot_config/waybar/*|\
      home/dot_config/xremap/*|home/dot_config/*gtk-[34].0/*|home/dot_config/*fcitx5/*|\
      home/dot_config/matugen/*|home/dot_config/swayosd/*|home/dot_config/Thunar/*|\
      home/dot_config/waypaper/*|home/dot_config/fuzzel/*|home/dot_config/mako/*|home/dot_config/exact_zsh/*)
        arch=true debian=true ;;
    esac
  done < "$changes"
fi

linux=()
if "$arch"; then
  linux+=('{"distro":"Arch Linux","image":"archlinux:base","os":"arch"}')
fi
if "$debian"; then
  linux+=('{"distro":"Debian 13","image":"debian:13-slim","os":"debian"}')
fi
printf 'windows=%s\n' "$windows"
(IFS=,; printf 'linux=[%s]\n' "${linux[*]}")
