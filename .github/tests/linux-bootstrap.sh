#!/usr/bin/env bash
set -euo pipefail

case "$1" in
  arch) pacman -Syu --noconfirm --needed python ;;
  debian)
    apt-get update -qq
    apt-get install -y --no-install-recommends python3
    ;;
  *) echo "Unknown distro: $1" >&2; exit 1 ;;
esac

bootstrap=scripts/bootstrap/linux/bootstrap.sh
bash -n "$bootstrap"
sh -n install.sh
bash -n install-vps.sh

plan=$(bash "$bootstrap" --dry-run)
printf '%s\n' "$plan"
grep -F "manifests/linux.$1.packages.json" <<< "$plan"
grep -F 'Linux bootstrap completed.' <<< "$plan"

case "$1" in
  arch)
    grep -E 'pacman -S --noconfirm --needed .*base-devel.*git' <<< "$plan"
    ;;
  debian)
    grep -F 'apt-get install -y build-essential' <<< "$plan"
    grep -F 'Install tree-sitter' <<< "$plan"
    ubuntu_plan=$(bash "$bootstrap" --dry-run --manifest manifests/linux.ubuntu.packages.json)
    grep -F 'Package manager: apt' <<< "$ubuntu_plan"
    docker_plan=$(bash "$bootstrap" --dry-run --with-docker)
    printf '%s\n' "$docker_plan"
    grep -F 'https://download.docker.com/linux/debian (trixie,' <<< "$docker_plan"
    grep -F 'apt-get install -y --no-remove --no-upgrade docker-ce' <<< "$docker_plan"
    ;;
esac
