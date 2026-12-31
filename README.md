# dotfiles

Personal workstation dotfiles managed with [chezmoi](https://www.chezmoi.io/).

> [!CAUTION]
> This repository manages real workstation state. Review diffs, generated manifests,
> external resources, and platform-specific scripts before applying on an existing
> machine.

## Status

Windows is the primary workstation installation path. Debian 13 VPS setup is
documented in the [Linux guide](doc/linux-posix.md#debian-13-vps).

## What this repository does

This repository separates workstation setup into three stages:

1. Bootstrap the machine by installing package-manager prerequisites, selected
   packages, runtimes, Cargo tools, PowerShell completions, VS Code extensions,
   and user-level environment variables.
2. Apply dotfiles with chezmoi after local choices, profile data, and secrets are
   ready.
3. Use Make targets as repeatable wrappers when the host environment provides the
   required tools and privilege model.

The bootstrap phase and the chezmoi apply phase are intentionally separate. The
Windows bootstrap prepares the machine, but it does not automatically run
`chezmoi init` or `chezmoi apply`.

## Platform support

| Platform    | Status           | Entrypoint                                | Documentation                                 |
| ----------- | ---------------- | ----------------------------------------- | --------------------------------------------- |
| Windows     | Primary / tested | `scripts/bootstrap/windows/bootstrap.ps1` | [Windows bootstrap](doc/windows-bootstrap.md) |
| Linux       | Debian 13 VPS, other setups experimental | `scripts/bootstrap/linux/bootstrap.sh` | [Linux and POSIX status](doc/linux-posix.md) |
| Other POSIX | Experimental     | `install.sh`                              | [Linux and POSIX status](doc/linux-posix.md)  |

## Windows quick start

Install Scoop from a non-admin PowerShell session first:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
irm get.scoop.sh | iex
scoop install git
```

Clone the repository:

```powershell
git clone https://github.com/prettycation/dotfiles.git
cd dotfiles
```

Run the Windows bootstrap from an elevated PowerShell session:

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
./scripts/bootstrap/windows/bootstrap.ps1 -ChezmoiRepo "https://github.com/prettycation/dotfiles"
```

If the bootstrap installs PowerShell 7 (`pwsh`) and asks you to restart, close the
current window, open PowerShell 7 as Administrator, return to this repository,
and run the bootstrap command again.

After bootstrap, initialize and apply chezmoi manually:

```powershell
chezmoi init https://github.com/prettycation/dotfiles
chezmoi diff
chezmoi apply
```

If templates need Bitwarden-backed secrets, unlock Bitwarden first:

```powershell
bw login
$env:BW_SESSION = bw unlock --raw
chezmoi diff
chezmoi apply
```

### Windows shortcut guide

Press `Alt+Shift+/` to search the current window manager's shortcuts. Press
`Esc` to close the CapsLayer panel. The drop-down also lists CapsLayer's own
layers. The panel displays bindings and never runs the actions it lists.

| Manager | Source and alternate keys |
| --- | --- |
| GlazeWM | Deployed YAML, including the resize and pause modes. Open the guide from the default mode. |
| Wiri | Deployed KDL, including relative includes and recent-window bindings. `Alt+F1` opens Wiri's native overlay. |
| LeopardWM | Deployed TOML, defaults exported by `lwm.exe`, and the AutoHotkey helper's shortcuts. In floating WezTerm, `Alt+Shift+/` selects a terminal background. Use `Alt+F1` for the guide. |

A full Windows `chezmoi apply` runs the [guide generator](home/.chezmoiscripts/windows/run_after_generate-window-shortcuts.ps1.tmpl)
after Scoop deployment. It uses Nushell to build one TSV per configured manager
under `%LOCALAPPDATA%\WindowShortcuts`. Wiri needs `from kdl --spec 1`.
For LeopardWM, the generator runs `lwm.exe config init --output` with a temporary
file to read the installed version's defaults. The daemon can stay stopped.
Run a full apply again after changing bindings or included files. A file-only
apply skips the generator. Missing tools or a parse error leave the affected
table intact.

The [PowerShell 7 launcher](home/Documents/Scripts/Show-WindowShortcuts.ps1)
opens a table with [CapsLayer](https://github.com/prettycation/CapsLayer).
Use a release that includes `CapsLayer-Panel.cmd`. The launcher finds it on
PATH or in the Scoop installation. Opening the guide requires no Nushell
and leaves the tray process and shortcut registrations alone.

## Documentation

- [Windows bootstrap](doc/windows-bootstrap.md)
- [Applying with chezmoi](doc/chezmoi.md)
- [Repository layout](doc/repository-layout.md)
- [Manifests and generated data](doc/manifests.md)
- [Linux and POSIX status](doc/linux-posix.md)
- [Troubleshooting](doc/troubleshooting.md)

## Common Make targets

The root `Makefile` includes `makefiles/*.mk`. Make targets are convenience
wrappers and should be reviewed before use on a machine with existing
configuration.

| Target                   | Purpose                                                                                 |
| ------------------------ | --------------------------------------------------------------------------------------- |
| `make bootstrap-windows` | Run the Windows bootstrap through PowerShell using the configured superuser wrapper.    |
| `make bootstrap-linux`   | Run the experimental Linux bootstrap script.                                            |
| `make diff`              | Run `chezmoi diff`.                                                                     |
| `make status`            | Run `chezmoi status`.                                                                   |
| `make doctor`            | Run `chezmoi doctor`.                                                                   |
| `make apply`             | Run `chezmoi apply`.                                                                    |
| `make apply-bw`          | Unlock Bitwarden with `bw unlock --raw`, export `BW_SESSION`, then run `chezmoi apply`. |

## License

See [LICENSE](LICENSE).
