#!/usr/bin/env bash
# ============================================================================
# Linux Developer Environment Bootstrap Script
# ============================================================================
# Installs and configures a Linux dev environment from manifest JSON files.
#
# Supported targets:
#   - Ubuntu / Debian-family (apt)
#   - Arch / Arch-family (pacman)
#
# Usage:
#   bash scripts/bootstrap/linux/bootstrap.sh

set -euo pipefail

# --- CLI flags ---------------------------------------------------------------

DRY_RUN=0
SKIP_PACKAGES=0
SKIP_RUNTIMES=0
WITH_DOCKER=0
MANIFEST_OVERRIDE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --skip-packages)
      SKIP_PACKAGES=1
      shift
      ;;
    --skip-runtimes)
      SKIP_RUNTIMES=1
      shift
      ;;
    --with-docker)
      WITH_DOCKER=1
      shift
      ;;
    --manifest)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --manifest requires a path argument."
        exit 1
      fi
      MANIFEST_OVERRIDE="$2"
      shift 2
      ;;
    -h|--help)
      cat <<'EOF'
Usage: bash scripts/bootstrap/linux/bootstrap.sh [options]

Options:
  --manifest <path>   Use a specific manifest file.
  --skip-packages     Skip package manager installs.
  --skip-runtimes     Skip mise runtime installs.
  --with-docker       Install Docker Engine and plugins on Debian without prompting.
  --dry-run           Print planned actions without executing them.
  -h, --help          Show this help text.
EOF
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument '$1'. Use --help."
      exit 1
      ;;
  esac
done

# --- Paths ------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

# --- Logging helpers ---------------------------------------------------------

step() { printf "\n=== %s ===\n" "$1"; }
ok()   { printf "  [ok] %s\n" "$1"; }
warn() { printf "  [warn] %s\n" "$1"; }
err()  { printf "  [error] %s\n" "$1" >&2; }

run_cmd() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "  [dry-run] %s\n" "$*"
  else
    "$@"
  fi
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    err "Required command not found: $1"
    exit 1
  fi
}

run_privileged() {
  if (( EUID == 0 )); then
    run_cmd "$@"
  else
    if (( ! DRY_RUN )); then
      require_cmd sudo
    fi
    run_cmd sudo "$@"
  fi
}

# --- Manifest helpers --------------------------------------------------------

manifest_get_scalar() {
  local manifest_path="$1"
  local key="$2"
  python3 - "$manifest_path" "$key" <<'PY'
import json
import sys

path = sys.argv[1]
key = sys.argv[2]

with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)

value = data.get(key, "")
if value is None:
    value = ""
print(str(value))
PY
}

manifest_get_list() {
  local manifest_path="$1"
  local key="$2"
  python3 - "$manifest_path" "$key" <<'PY'
import json
import sys

path = sys.argv[1]
key = sys.argv[2]

with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)

value = data.get(key, [])
if value is None:
    value = []

if not isinstance(value, list):
    raise SystemExit(f"Manifest key '{key}' must be a JSON array.")

for item in value:
    if not isinstance(item, str):
        raise SystemExit(f"Manifest key '{key}' must contain only strings.")
    print(item)
PY
}

manifest_arch_bootstrap_packages() {
  python3 - "$1" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as manifest:
    groups = json.load(manifest).get("paruGroups")

if not isinstance(groups, dict):
    raise SystemExit("An Arch paru manifest must contain a paruGroups object.")

packages = {}
for group in groups.values():
    if group.get("selection") != "required":
        continue
    for repository in ("core", "extra"):
        bucket = group.get("buckets", {}).get(repository, [])
        options = group.get("packageOptions", {}).get(repository, {})
        for package in bucket:
            settings = options.get(package, {})
            if settings.get("selection") != "optional" and settings.get("installMode") not in ("manual", "skip"):
                packages[package] = None

for package in packages:
    print(package)
PY
}

manifest_release_archives() {
  python3 - "$1" "$2" <<'PY'
import json
import re
import sys

with open(sys.argv[1], encoding="utf-8") as manifest:
    archives = json.load(manifest).get("releaseArchives", {})

architecture = sys.argv[2]
for name, entry in archives.items():
    asset = entry["assets"].get(architecture)
    if asset is None:
        print(f"  [warn] No {name} release archive for {architecture}.", file=sys.stderr)
        continue
    repository = entry["repository"]
    version = entry["version"]
    minimum = entry.get("minimumVersion", version)
    filename = asset["file"]
    checksum = asset["sha256"]
    commands = entry["commands"]
    root = entry.get("archiveRoot", filename.removesuffix(".tar.gz").removesuffix(".zip"))
    if (
        not re.fullmatch(r"[a-zA-Z0-9_-]+", name)
        or not re.fullmatch(r"[a-zA-Z0-9_-]+/[a-zA-Z0-9_.-]+", repository)
        or not all(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", value) for value in (version, minimum))
        or not re.fullmatch(r"[a-zA-Z0-9_-][a-zA-Z0-9_.-]*\.(?:zip|tar\.gz)", filename)
        or not re.fullmatch(r"[0-9a-f]{64}", checksum)
        or not re.fullmatch(r"\.|[a-zA-Z0-9_-][a-zA-Z0-9_.-]*", root)
        or not commands
        or not all(re.fullmatch(r"(?:bin/)?[a-z0-9][a-z0-9_-]*", cmd) for cmd in commands)
    ):
        raise SystemExit(f"Invalid release archive metadata for {name}.")
    if tuple(map(int, minimum.split("."))) > tuple(map(int, version.split("."))):
        raise SystemExit(f"{name}: minimumVersion exceeds the release version.")
    url = f"https://github.com/{repository}/releases/download/v{version}/{filename}"
    print(name, minimum, url, checksum, root, *commands)
PY
}

# --- Detect distro and manifest ---------------------------------------------

detect_manifest_path() {
  if [[ -n "$MANIFEST_OVERRIDE" ]]; then
    if [[ -f "$MANIFEST_OVERRIDE" ]]; then
      printf "%s\n" "$MANIFEST_OVERRIDE"
      return
    fi
    if [[ -f "$REPO_ROOT/$MANIFEST_OVERRIDE" ]]; then
      printf "%s\n" "$REPO_ROOT/$MANIFEST_OVERRIDE"
      return
    fi
    err "Manifest not found: $MANIFEST_OVERRIDE"
    exit 1
  fi

  if [[ ! -f /etc/os-release ]]; then
    err "/etc/os-release not found; cannot detect Linux distro."
    exit 1
  fi

  # shellcheck disable=SC1091
  source /etc/os-release

  local distro_id="${ID:-}"
  local distro_like="${ID_LIKE:-}"

  case "$distro_id" in
    debian)
      printf "%s/manifests/linux.debian.packages.json\n" "$REPO_ROOT"
      return
      ;;
    ubuntu|linuxmint|pop)
      printf "%s/manifests/linux.ubuntu.packages.json\n" "$REPO_ROOT"
      return
      ;;
    arch|manjaro|endeavouros)
      printf "%s/manifests/linux.arch.packages.json\n" "$REPO_ROOT"
      return
      ;;
  esac

  # Fallback to ID_LIKE when ID is not one of our direct matches.
  if [[ "$distro_like" == *"debian"* ]]; then
    printf "%s/manifests/linux.ubuntu.packages.json\n" "$REPO_ROOT"
    return
  fi
  if [[ "$distro_like" == *"arch"* ]]; then
    printf "%s/manifests/linux.arch.packages.json\n" "$REPO_ROOT"
    return
  fi

  err "Unsupported distro (ID='$distro_id', ID_LIKE='$distro_like')."
  err "Pass --manifest <path> to force a manifest."
  exit 1
}

# --- Package manager install routines ---------------------------------------

install_with_apt() {
  local -a packages=("$@")
  if [[ ${#packages[@]} -eq 0 ]]; then
    warn "No apt packages listed in manifest."
    return
  fi

  require_cmd apt-get
  run_privileged apt-get update
  run_privileged apt-get install -y "${packages[@]}"
}

install_with_pacman() {
  local -a packages=("$@")
  if [[ ${#packages[@]} -eq 0 ]]; then
    warn "No pacman packages listed in manifest."
    return
  fi

  require_cmd pacman
  run_privileged pacman -Sy --noconfirm
  run_privileged pacman -S --noconfirm --needed "${packages[@]}"
}

compatible_release_version() {
  local minimum="$1"
  shift
  local executable output line version
  local common_version=""
  local pattern='(^|[[:space:]])v?([0-9]+\.[0-9]+\.[0-9]+)([-~][[:alnum:].-]+)?([[:space:]]|$)'
  for executable in "$@"; do
    output="$("$executable" --version 2>/dev/null)" || return 1
    version=""
    while IFS= read -r line; do
      if [[ "$line" =~ $pattern ]]; then
        version="${BASH_REMATCH[2]}"
        if [[ -n "${BASH_REMATCH[3]}" ]]; then
          version+="~${BASH_REMATCH[3]:1}"
        fi
        break
      fi
    done <<< "$output"
    [[ -n "$version" ]] && dpkg --compare-versions "$version" ge "$minimum" || return 1
    [[ -z "$common_version" || "$version" == "$common_version" ]] || return 1
    common_version="$version"
  done
  printf '%s\n' "$common_version"
}

install_release_archive() (
  local name="$1" minimum="$2" url="$3" checksum="$4" root_dir="$5"
  shift 5
  local archive="${url##*/}"
  local archive_base="${archive%.tar.gz}"
  local release_dir="$HOME/.local/share/dotfiles/releases"
  local destination="$release_dir/${archive_base%.zip}-$checksum"
  local bin_dir="$HOME/.local/bin"
  local command_path launcher target temp_dir unpacked version
  local -a executable_names=() release_paths=()

  export PATH="$bin_dir:$PATH"
  for command_path in "$@"; do
    executable_names+=("${command_path##*/}")
    release_paths+=("$destination/$command_path")
  done
  if version="$(compatible_release_version "$minimum" "${executable_names[@]}")"; then
    ok "$name $version is already installed (minimum $minimum)."
    return
  fi

  if (( DRY_RUN )); then
    printf '  [dry-run] Install %s (minimum %s) from %s into %s\n' "$name" "$minimum" "$url" "$bin_dir"
    return
  fi

  for command_path in "${executable_names[@]}"; do
    launcher="$bin_dir/$command_path"
    if [[ -e "$launcher" || -L "$launcher" ]]; then
      target="$(readlink "$launcher" || true)"
      if [[ "$target" != "$release_dir/"* ]]; then
        warn "$launcher is locally managed. Move it aside to install $name (minimum $minimum)."
        return
      fi
    fi
  done

  mkdir -p "$release_dir" "$bin_dir"
  if [[ ! -d "$destination" ]]; then
    temp_dir="$(mktemp -d "$release_dir/.download.XXXXXXXX")"
    trap 'rm -rf -- "$temp_dir"' EXIT
    unpacked="$temp_dir/unpacked"
    mkdir "$unpacked"
    curl --proto '=https' -fsSL "$url" -o "$temp_dir/$archive"
    if ! printf '%s  %s\n' "$checksum" "$temp_dir/$archive" | sha256sum --check --status; then
      err "SHA-256 verification failed for $archive."
      exit 1
    fi
    case "$archive" in
      *.tar.gz) tar -xzf "$temp_dir/$archive" -C "$unpacked" ;;
      *.zip) unzip -q "$temp_dir/$archive" -d "$unpacked" ;;
    esac
    if [[ "$root_dir" != . ]]; then
      unpacked="$unpacked/$root_dir"
    fi
    for command_path in "$@"; do
      if [[ ! -x "$unpacked/$command_path" ]]; then
        err "Missing executable $command_path in $archive."
        exit 1
      fi
    done
    mv -T -n "$unpacked" "$destination"
  fi
  if ! version="$(compatible_release_version "$minimum" "${release_paths[@]}")"; then
    err "$archive does not provide matching executables for $name at version $minimum or newer."
    exit 1
  fi
  for command_path in "${release_paths[@]}"; do
    launcher="$bin_dir/${command_path##*/}"
    ln -sfnT "$command_path" "$launcher"
  done
  ok "Installed $name $version."
)

install_docker() (
  source /etc/os-release
  if [[ "${ID:-}" != debian || ! "${VERSION_CODENAME:-}" =~ ^(bookworm|trixie)$ ]]; then
    err "Docker repository setup supports Debian 12 (bookworm) and 13 (trixie)."
    exit 1
  fi

  local repo_url=https://download.docker.com/linux/debian
  local key_file=/etc/apt/keyrings/docker.asc
  local source_file=/etc/apt/sources.list.d/docker.sources
  local architecture
  architecture="$(dpkg --print-architecture)"

  if (( DRY_RUN )); then
    printf '  [dry-run] Configure %s (%s, %s) and add its signing key at %s\n' \
      "$repo_url" "$VERSION_CODENAME" "$architecture" "$key_file"
    run_privileged apt-get update --error-on=any
    run_privileged apt-get install -y --no-remove --no-upgrade "$@"
    return
  fi

  local package status
  local -a conflicts=()
  for package in docker.io docker-compose docker-doc docker-buildx podman-docker containerd runc; do
    status="$(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true)"
    case "$status" in
      ""|not-installed|config-files) ;;
      *) conflicts+=("$package") ;;
    esac
  done
  if (( ${#conflicts[@]} )); then
    err "Resolve existing Docker package conflicts before retrying: ${conflicts[*]}"
    exit 1
  fi

  local temp_dir existing
  temp_dir="$(mktemp -d)"
  trap 'rm -rf -- "$temp_dir"' EXIT
  cat > "$temp_dir/docker.sources" <<EOF
Types: deb
URIs: $repo_url
Suites: $VERSION_CODENAME
Components: stable
Architectures: $architecture
Signed-By: $key_file
EOF

  if [[ -e "$source_file" || -L "$source_file" ]] &&
     ! cmp -s "$source_file" "$temp_dir/docker.sources"; then
    err "Docker source $source_file already exists with different contents."
    exit 1
  fi
  for existing in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    if [[ "$existing" != "$source_file" && -f "$existing" ]] &&
       grep -Eq '^[[:space:]]*(deb[[:space:]]|URIs:[[:space:]]).*https?://download\.docker\.com/linux/debian([[:space:]/]|$)' "$existing"; then
      err "Docker's Debian repository is already declared in $existing. Resolve the duplicate source before retrying."
      exit 1
    fi
  done

  curl --proto '=https' -fsSL "$repo_url/gpg" -o "$temp_dir/docker.asc"
  if ! grep -Fxq -- '-----BEGIN PGP PUBLIC KEY BLOCK-----' "$temp_dir/docker.asc" ||
     ! grep -Fxq -- '-----END PGP PUBLIC KEY BLOCK-----' "$temp_dir/docker.asc"; then
    err "The download from Docker is not an ASCII-armored OpenPGP key."
    exit 1
  fi
  run_privileged install -d -m 0755 /etc/apt/keyrings
  if ! cmp -s "$temp_dir/docker.asc" "$key_file"; then
    run_privileged install -m 0644 "$temp_dir/docker.asc" "$key_file"
  fi
  local added_source=0
  if [[ ! -e "$source_file" ]]; then
    run_privileged install -m 0644 "$temp_dir/docker.sources" "$source_file"
    added_source=1
  fi
  if ! run_privileged apt-get update --error-on=any; then
    if (( added_source )) && cmp -s "$source_file" "$temp_dir/docker.sources"; then
      run_privileged rm -f -- "$source_file"
    fi
    err "Could not refresh Docker's APT repository."
    exit 1
  fi
  run_privileged apt-get install -y --no-remove --no-upgrade "$@"

  docker --version
  docker compose version
  docker buildx version
  if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet docker; then
    warn "Docker packages are installed, but the service is inactive. Check: systemctl status docker"
  fi
)

# --- Main -------------------------------------------------------------------

step "Pre-flight checks"
require_cmd python3

MANIFEST_PATH="$(detect_manifest_path)"
ok "Using manifest: $MANIFEST_PATH"

PACKAGE_MANAGER="$(manifest_get_scalar "$MANIFEST_PATH" "packageManager")"
if [[ -z "$PACKAGE_MANAGER" ]]; then
  err "Manifest key 'packageManager' is required."
  exit 1
fi
ok "Package manager: $PACKAGE_MANAGER"

# Prefer systemPackages, then the legacy packages list. If both are empty,
# take core and extra from required paruGroups in paru manifests, excluding
# optional packages and those with installMode set to manual or skip.
system_packages="$(manifest_get_list "$MANIFEST_PATH" "systemPackages")"
if [[ -z "$system_packages" ]]; then
  system_packages="$(manifest_get_list "$MANIFEST_PATH" "packages")"
fi
if [[ "$PACKAGE_MANAGER" == paru && -z "$system_packages" && "$SKIP_PACKAGES" -eq 0 ]]; then
  system_packages="$(manifest_arch_bootstrap_packages "$MANIFEST_PATH")"
fi

mise_runtimes="$(manifest_get_list "$MANIFEST_PATH" "miseRuntimes")"
docker_packages="$(manifest_get_list "$MANIFEST_PATH" "dockerPackages")"

if (( WITH_DOCKER )) && [[ "$PACKAGE_MANAGER" != apt || -z "$docker_packages" || "$SKIP_PACKAGES" -eq 1 ]]; then
  err "--with-docker requires an APT manifest containing dockerPackages and package installation enabled."
  exit 1
fi

if [[ "$SKIP_PACKAGES" -eq 0 ]]; then
  SYSTEM_PACKAGES=()
  if [[ -n "$system_packages" ]]; then
    mapfile -t SYSTEM_PACKAGES <<< "$system_packages"
  fi
  step "Installing system packages"
  case "$PACKAGE_MANAGER" in
    apt)
      release_archives="$(manifest_release_archives "$MANIFEST_PATH" "$(dpkg --print-architecture)")"
      install_with_apt "${SYSTEM_PACKAGES[@]}"
      if [[ -n "$release_archives" ]]; then
        step "Installing terminal tools"
        while read -r tool_name minimum_version archive_url archive_sha256 archive_root commands; do
          read -r -a archive_commands <<< "$commands"
          install_release_archive "$tool_name" "$minimum_version" "$archive_url" "$archive_sha256" "$archive_root" "${archive_commands[@]}"
        done <<< "$release_archives"
      fi
      if [[ -n "$docker_packages" ]]; then
        if (( ! DRY_RUN && ! WITH_DOCKER )) && [[ -t 0 ]]; then
          printf '\n%s [y/N] ' "Install Docker Engine, Compose and Buildx from Docker's official APT repository?"
          if IFS= read -r reply && [[ "$reply" =~ ^([yY]|[yY][eE][sS])$ ]]; then
            WITH_DOCKER=1
          fi
        fi
        if (( WITH_DOCKER )); then
          step "Installing Docker"
          mapfile -t DOCKER_PACKAGES <<< "$docker_packages"
          install_docker "${DOCKER_PACKAGES[@]}"
        fi
      fi
      ;;
    pacman|paru)
      install_with_pacman "${SYSTEM_PACKAGES[@]}"
      ;;
    *)
      err "Unsupported package manager in manifest: $PACKAGE_MANAGER"
      exit 1
      ;;
  esac
else
  warn "Skipping package installation (--skip-packages)."
fi

if [[ "$SKIP_RUNTIMES" -eq 0 ]]; then
  step "Installing runtimes via mise"
  if [[ -z "$mise_runtimes" ]]; then
    warn "No mise runtimes listed in manifest."
  elif command -v mise >/dev/null 2>&1; then
    while IFS= read -r runtime; do
      run_cmd mise use --global "$runtime"
      ok "Installed runtime: $runtime"
    done <<< "$mise_runtimes"
  else
    warn "mise is not installed or not on PATH; skipping runtimes."
    warn "Install mise first, then re-run this script or use --skip-runtimes."
  fi
else
  warn "Skipping runtime installation (--skip-runtimes)."
fi

step "Done"
ok "Linux bootstrap completed."
