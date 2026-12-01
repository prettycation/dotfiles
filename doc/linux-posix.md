# Linux and POSIX status

The Debian 13 VPS path prepares Zsh, Zimfw and Starship. Other Linux and
POSIX deployment paths are experimental.

## Debian 13 VPS

On a minimal Debian system, install the bootstrap prerequisites as root:

```bash
apt-get update
apt-get install -y ca-certificates git python3
```

Clone into chezmoi's default source directory and run the following as the
account that will use the configuration. If that account is root, the bootstrap
uses apt directly. For other accounts, the bootstrap uses sudo for apt.
If you already initialized chezmoi, use your existing checkout.

```bash
source_dir="${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi"
git clone https://github.com/prettycation/dotfiles.git "$source_dir"
cd "$source_dir"

bash scripts/bootstrap/linux/bootstrap.sh --dry-run
bash scripts/bootstrap/linux/bootstrap.sh

export PATH="$HOME/.local/bin:$PATH"
DOTFILES_HEADLESS=1 sh install.sh
chezmoi diff
chezmoi apply
zsh -l
```

`DOTFILES_HEADLESS=1` selects the VPS configuration during initialization.
It applies Zsh and Starship and keeps the desktop files and Linux hooks out of
the apply. Review changes to `~/.config/zsh` in the diff because chezmoi
manages the directory as an exact set. Applying downloads Zimfw, and the first
interactive Zsh startup installs its plugins.

Once Zsh starts successfully, set it as the default login shell if desired:

```bash
chsh -s "$(command -v zsh)"
```

## Linux files

```text
scripts/bootstrap/linux/bootstrap.sh
manifests/linux.arch.packages.json
manifests/linux.debian.packages.json
manifests/linux.ubuntu.packages.json
```

The Linux manifests are intentionally minimal compared with the Windows package
manifest. Review the script and manifests before running them on a real machine.

For inspection only:

```bash
bash scripts/bootstrap/linux/bootstrap.sh --dry-run
```

## Other POSIX helper

Run `sh install.sh` from the checkout to install chezmoi if needed and initialize
the configuration. Use `sh install.sh --apply` to initialize and apply in one
command. If your checkout is outside chezmoi's default source directory, pass
`--source /path/to/checkout` to subsequent chezmoi commands.
