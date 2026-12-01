# Linux and POSIX status

The Debian 13 VPS path prepares Zsh, Zimfw and Starship. Other Linux and
POSIX deployment paths are experimental.

## Debian 13 VPS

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
the directory as an exact set. Enter `y` to apply Zsh and Starship. In a
non-interactive session, the installer stops after the diff.

Run `zsh -l` to try the configuration. The first interactive Zsh startup
installs the Zim plugins.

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
