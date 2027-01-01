# Windows bootstrap

The Windows bootstrap is the primary tested installation path for this
repository.

## Permission model

Use the same Windows account for both steps.

1. Install Scoop, Git and PowerShell 7 in a non-admin session.
2. Run the bootstrap as Administrator in PowerShell 7 (`pwsh`). The entry
   script checks the shell version before loading helpers or reading manifests.
   Windows PowerShell 5.1 lacks `ConvertFrom-Json -Depth 30`.

The `make bootstrap-windows` target is a convenience wrapper around PowerShell.
It is appropriate only when the current environment provides compatible `make`,
`pwsh`, and superuser semantics.

## Prerequisites

Install Scoop first:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
irm get.scoop.sh | iex
```

Install any missing prerequisites in the same non-admin session.

```powershell
scoop install git pwsh
```

Then clone the repository:

```powershell
git clone https://github.com/prettycation/dotfiles.git
cd dotfiles
```

For a ZIP checkout, extract the archive and open the directory containing
`manifests/` and `scripts/`. You still need Git on `PATH`. Step 10 adds Scoop
buckets before step 15 processes the required group containing Git and
PowerShell 7. Reopen the elevated `pwsh` session after installing either tool.
Verify `git --version`, `scoop --version` and `scoop bucket list` there.

Preflight checks the [approved sources](manifests.md#windows-package-manifest)
and package declarations before step 05 writes XDG variables. An existing
alias must point to the declared repository, including `main` at
`https://github.com/ScoopInstaller/Main`. If Scoop lists a local directory
for an unpacked default bucket, review it and run `scoop update` from the
non-admin session to convert it to a Git checkout. For other mismatches,
inspect the remote and resolve the conflict manually. Bootstrap never
replaces an existing bucket.

## Run the bootstrap

Open PowerShell 7 as Administrator in the repository root and run the bootstrap.

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
./scripts/bootstrap/windows/bootstrap.ps1 -ChezmoiRepo "https://github.com/prettycation/dotfiles"
```

Optional flags:

```powershell
# Skip mise runtime setup
./scripts/bootstrap/windows/bootstrap.ps1 -SkipMise

# Skip Cargo package setup
./scripts/bootstrap/windows/bootstrap.ps1 -SkipCargo

# Skip PowerShell completions setup
./scripts/bootstrap/windows/bootstrap.ps1 -SkipPSCompletions

# Skip VS Code extension synchronization
./scripts/bootstrap/windows/bootstrap.ps1 -SkipVSCode

# Show a custom chezmoi repository hint in the final manual steps
./scripts/bootstrap/windows/bootstrap.ps1 -ChezmoiRepo "https://github.com/prettycation/dotfiles"
```

At the group prompts, keep `shell-workflow-cli` (Shell 工作流 CLI) for chezmoi.
Select `security-cli` (安全 CLI) if you need `bw` for Bitwarden-backed templates.
The optional `input-method` group installs `abyss/Rime.Weasel.nightly` to match
the Windows configuration mapping. The `editor-gui-zed` group is optional.
Leave it unselected to keep Zed uninstalled.

The `build-runtime-cli` group supplies Python 3.12 and Node.js LTS. You can
skip it and still [deploy Flow Launcher settings](chezmoi.md#flow-launcher-and-windhawk).
Missing runtimes leave their paths unset on a new installation.

## What the bootstrap runs

The Windows bootstrap is an orchestrator. It loads shared helpers, prepares a
context object, reads manifests, and runs step scripts in order. It requires
`windows.packages.json`, `windows.runtimes.json` and `cargo.packages.json`
under `manifests/` before starting any step, even when a skip flag is set.
The VS Code task reads its own extensions manifest when it runs.

```text
scripts/bootstrap/windows/
├── bootstrap.ps1
├── bootstrap.common.psm1
├── scoop-sources.ps1
├── steps/
│   ├── 00-preflight.ps1
│   ├── 05-xdg-env.ps1
│   ├── 10-scoop-core.ps1
│   ├── 15-bootstrap-required.ps1
│   ├── 20-scoop-groups.ps1
│   ├── 25-glazelia.ps1
│   ├── 40-mise.ps1
│   ├── 50-cargo-packages.ps1
│   ├── 60-pscompletions.ps1
│   └── 70-vscode.ps1
└── tasks/
    ├── add-pscompletions.ps1
    ├── install-cargo-packages.ps1
    └── install-vscode-extensions.ps1
```

| Step | Purpose |
| --- | --- |
| `00-preflight.ps1` | Checks paths, manifests, Git and Scoop commands, package ownership and existing bucket URLs. Reports execution policy and tool status. |
| `05-xdg-env.ps1` | Creates the mapped directories and file, and sets the variables in the User and Process scopes. |
| `10-scoop-core.ps1` | Rechecks sources, applies Scoop settings, adds missing buckets and verifies their URLs. |
| `15-bootstrap-required.ps1` | Processes required Scoop groups before the interactive group selection. |
| `20-scoop-groups.ps1` | Prompts for default and optional Scoop package groups. |
| `25-glazelia.ps1` | Uses `yasbc addons install` to set up Glazelia when YASB Dev is installed and its configuration directory is absent or empty. |
| `40-mise.ps1` | Runs `mise install` with an existing config or creates one from [runtime declarations](manifests.md#runtime-cargo-and-vs-code-manifests) when available. |
| `50-cargo-packages.ps1` | Optionally installs declared Cargo packages using the Cargo package manifest. |
| `60-pscompletions.ps1` | Optionally installs declared PowerShell completions from the Windows package manifest. |
| `70-vscode.ps1` | Optionally installs VS Code extensions when `code` is available. |

The Scoop settings take effect before the bootstrap adds buckets or downloads
packages. The bootstrap sets `update_nightly` to `true`. `aria2-enabled` is `false`, so the aria2 tuning applies only when aria2
is enabled. With `show_manifest` enabled, Scoop asks for confirmation before
installing each app. Install commands use the declared `bucket/package`,
including `main`. Adding a bucket does not select its optional packages.

## XDG environment on Windows

The bootstrap initializes a Unix-style layout on Windows so cross-platform tools
can share configuration paths.

| Variable | Target |
| --- | --- |
| `XDG_CONFIG_HOME` | `%USERPROFILE%/.config` |
| `XDG_DATA_HOME` | `%USERPROFILE%/.local/share` |
| `XDG_STATE_HOME` | `%USERPROFILE%/.local/state` |
| `XDG_CACHE_HOME` | `%USERPROFILE%/.cache` |
| `YAZI_CONFIG_HOME` | `%USERPROFILE%/.config/yazi` |
| `INTELLI_CONFIG` | `%USERPROFILE%/.config/intelli-shell/config.toml` |

The bootstrap writes these values to the user environment and the current
session. A process started earlier may still have old values. Check the
environment of the shell running chezmoi, especially `XDG_STATE_HOME` for
the Scoop deployment cache.

## Continue with chezmoi

Open a new non-admin PowerShell 7 session and follow [Applying with chezmoi](chezmoi.md).
The bootstrap prints the next steps and leaves `chezmoi init` and `chezmoi apply`
to you. Unlock Bitwarden before initialization if you use personal template data.
Review `chezmoi diff` before applying. The Windows apply also deploys the
[PowerShell profile](../home/Documents/PowerShell/) and its startup scripts.
