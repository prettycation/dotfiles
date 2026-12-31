# Linux and POSIX status

The Debian 13 VPS profile includes Zsh with Zimfw, Starship, Atuin, Yazi and
Neovim. Other Linux and POSIX deployment paths are experimental.

## Debian 13 VPS

To bootstrap a fresh VPS from a Bash login shell, run the following as the
account that will use the configuration. This downloads the entry script,
installs Git and Python 3 if needed, and clones or fast-forwards the checkout
under chezmoi's default source directory before starting the interactive
installer. The default branch is `main`.

```bash
bootstrap=$(curl -fsSL https://raw.githubusercontent.com/prettycation/dotfiles/main/install-vps.sh) &&
  bash -c "$bootstrap"
```

If curl is missing, install it first with `apt-get install -y ca-certificates curl`
as root after `apt-get update`.

If the source directory already exists, `install-vps.sh` checks that it is the
root of a clean Git checkout with `origin` pointing to `prettycation/dotfiles`
on GitHub. The requested branch must already be checked out. Updates use
`git pull --ff-only`.

### Existing checkout or manual setup

On a minimal Debian system, install Git and the CA certificates as root:

```bash
apt-get update
apt-get install -y ca-certificates git
```

Clone into chezmoi's default source directory and run the installer as the
account that will use the configuration. The installer uses apt directly for
root and uses sudo for other accounts. If you already initialized chezmoi,
use your existing checkout.

```bash
source_dir="${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi"
git clone https://github.com/prettycation/dotfiles.git "$source_dir"
cd "$source_dir"

sh install.sh --vps
```

The installer prepares the dependencies, initializes chezmoi in headless mode,
and shows the diff. Review changes to `~/.config/zsh` because chezmoi manages
the directory as an exact set. Enter `y` to apply the headless profile, including
Zsh, Starship, Atuin, Yazi and Neovim. The installer then offers to set Zsh as
the default for future SSH logins and starts a Zsh login session. The first
interactive Zsh startup installs the Zim plugins. In a non-interactive session,
the installer stops after the diff.

The Debian manifest uses `releaseArchives` for Tree-sitter CLI, Atuin,
Starship, Neovim and Yazi (`yazi` and `ya`). For each tool, `version` pins the
download and
`minimumVersion` sets the oldest installed version the
bootstrap will reuse.
When omitted, the minimum defaults to `version`. The installer verifies the
architecture-specific SHA-256 before extracting an archive and adds the
commands to `~/.local/bin`. Each tool has archives for amd64 and arm64.
Neovim uses the Linux tarball, which works without FUSE.

The VPS profile applies the repository's Yazi settings, keybindings and theme,
then installs the declared Yazi plugins with `ya pkg install`. Zsh exposes the
`yy` directory-switching helper and defaults `EDITOR` to `nvim` when unset.
Chezmoi applies the repository's Neovim and LazyVim configuration as well.
APT supplies the C toolchain, Node.js and npm for plugin builds. The bootstrap
installs Tree-sitter CLI from its release archive for parser installation. LazyVim downloads missing plugins on
the first Neovim launch. The Kitty-only mdmath plugin is omitted on the VPS.

The bootstrap installs zoxide from Debian APT. In Zsh, `cd` can jump to
previously visited directories, and `zy` opens a directory selected with fzf
in Yazi.

Chezmoi applies the Atuin configuration and Catppuccin Mocha Mauve theme.
In Zsh, Ctrl-R opens Atuin and the up arrow retains its normal history
behavior. Atuin works with local history immediately. Sync requires signing
in to your Atuin account.

### Optional Docker Engine

The Debian package manifest lists required system tools and an optional Docker
package group. When the installer asks about Docker, enter `y` to add Docker's
signing key and the Debian APT source, then install Docker Engine, the CLI,
containerd, Compose and Buildx. Enter `n` or press Enter to skip Docker.

The installer preserves existing Docker data and lets APT start the service
using the system's normal policy. If conflicting distribution packages or a
different Docker APT source are present, it reports them for manual resolution.
On a minimal VPS, check that the daemon and plugins are available after install:

```bash
systemctl is-active docker
docker compose version
docker buildx version
```

From a non-interactive session, Docker installation is opt-in via the Linux
bootstrap:

```bash
bash scripts/bootstrap/linux/bootstrap.sh --with-docker
```

See the [Docker Engine installation guide for Debian](https://docs.docker.com/engine/install/debian/).

## Linux files

```text
scripts/bootstrap/linux/bootstrap.sh
manifests/linux.arch.packages.json
manifests/linux.debian.packages.json
manifests/linux.ubuntu.packages.json
```

The Linux bootstrap uses Python 3 to read the selected manifest, including
during a dry run. The Debian VPS installer installs Python 3 if needed.
On Arch, bootstrap installs the required CLI packages from the `core` and `extra`
buckets in the `paruGroups` manifest using pacman.

For inspection only:

```bash
bash scripts/bootstrap/linux/bootstrap.sh --dry-run
```

## Other POSIX helper

If the helper installs chezmoi, it puts the binary in `~/.local/bin`. Include
that directory on `PATH` before running chezmoi directly.

Run `sh install.sh` from the checkout to install chezmoi if needed and initialize
with the checkout as the source. Outside VPS mode the helper passes extra
arguments to `chezmoi init`. To review the diff before applying from a checkout
outside the default source directory, run the following from the repository root.

```sh
sh install.sh
chezmoi --source "$PWD" diff
chezmoi --source "$PWD" apply
```
