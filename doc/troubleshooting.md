# Troubleshooting

## `Scoop is not available on PATH`

Install Scoop first in a non-admin PowerShell session:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
irm get.scoop.sh | iex
```

Install any missing prerequisites with `scoop install git pwsh`, then rerun the
bootstrap as Administrator in PowerShell 7. Git must be on `PATH` when Scoop
adds buckets, before the required package group runs.

## `ConvertFrom-Json` rejects `-Depth` or bootstrap requests a restart

Windows PowerShell 5.1 fails while reading manifests before the installer can
install `pwsh`. If a non-Core session reaches the required group and `pwsh`
becomes available during that step, the script also stops for a restart.
Open PowerShell 7 (`pwsh`) as Administrator in the repository root and rerun.

```powershell
./scripts/bootstrap/windows/bootstrap.ps1
```

## Scoop deployment paths

Run `./scripts/windows/deploy-scoop.ps1 -App Wiri -Preview` from the
repository root to check the [selected paths](chezmoi.md#windows-scoop-managed-configuration).
Compare the shell's paths with the persistent settings.

```powershell
foreach ($name in 'SCOOP', 'SCOOP_GLOBAL', 'XDG_STATE_HOME') {
    foreach ($scope in 'Process', 'User', 'Machine') {
        [pscustomobject]@{
            Name  = $name
            Scope = $scope
            Value = [Environment]::GetEnvironmentVariable($name, $scope)
        }
    }
}
```

Relative values are ignored. A valid process override still takes precedence.
An old terminal or editor may pass stale paths to its children. Step 05 sets
`XDG_STATE_HOME` for the user and the bootstrap process. If an old version
created a cache inside the checkout, the new command ignores it.

If a persistent value appears empty, verify read access to `HKCU:\Environment`
or `HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment` first.
If only the process has stale values, restart the parent application or pass
the verified paths to the affected command alone.

## Bitwarden secrets are empty

The default `shell-workflow-cli` group provides chezmoi. The optional
`security-cli` group provides `bw`. After `bw login`, unlock Bitwarden in the
shell running chezmoi. If you initialized without a session, rerun `chezmoi init`
from the existing source to refresh personal template data.

```powershell
$env:BW_SESSION = bw unlock --raw
chezmoi init
chezmoi diff
```

Personal secrets are loaded only when the machine is classified as personal by
`home/.chezmoi.toml.tmpl` and `BW_SESSION` is available.

## Cargo packages were skipped

The bootstrap reads `manifests/cargo.packages.json` before running any step.
If the file is missing, restore it from the checkout even when using
`-SkipCargo`. If the bootstrap ran but installed no packages, check the
`cargoPackages` entries, their Windows filters and your optional package
selection. Ensure Cargo is available and rerun without `-SkipCargo`.

## PowerShell completions were skipped

Check `-SkipPSCompletions` and the `powershellCompletions` list in
`manifests/windows.packages.json`. With entries to install, step 60 requires
the PSCompletions module from `shell-workflow-cli` in a fresh `pwsh -NoProfile`
session. Missing modules cause an error. With PSCompletions 8 or later,
step 60 adds missing aliases to existing completions and reads the list back.
If a requested alias is still missing, check write access to the module's
`settings.json` before retrying. Older versions skip installed completions
and support one alias.

For an [export hook](manifests.md#generated-manifest-hooks) failure, run
`Import-Module PSCompletions` and `psc list --json` on the exporting machine.
Check `data.completions` and the alias array on each entry. Check the version
with `(Get-Command psc -Module PSCompletions -CommandType Function).Module.Version`.
The startup script can appear separately as version 0.0. For versions
before 8, inspect `psc list` instead. Changing that list alone does not
trigger a refresh. Check the exported entries before rerunning the bootstrap.

## VS Code extensions were skipped

The VS Code step only runs when the `code` command exists. Install VS Code
through `editor-gui-vscode` or manually, make sure `code` is available on
`PATH`, then rerun the bootstrap without `-SkipVSCode`.

## mise was skipped

Check `-SkipMise` and whether `mise` is on `PATH` (group `build-runtime-cli`).
Without an existing `$XDG_CONFIG_HOME/mise/config.toml`, step 40 skips setup
when the `runtimes` array in `manifests/windows.runtimes.json` is empty (the
default). Add [runtime declarations](manifests.md#runtime-cargo-and-vs-code-manifests)
to create a config on the next run. If the config already exists, edit it directly.

## Unknown machine profile

The Linux VPS installer sets `DOTFILES_HEADLESS=1` during initialization.
That selects the headless profile without prompting. Otherwise, unknown
interactive hosts may prompt for `headless` and `ephemeral`. Unknown
non-interactive hosts default to both. Review the generated chezmoi config
before applying.

## `chezmoi diff` shows too many changes

Stop and inspect these files first:

```text
home/.chezmoi.toml.tmpl
home/.chezmoiignore.tmpl
home/.chezmoiexternal.toml.tmpl
home/.chezmoiremove.tmpl
```

Then rerun:

```powershell
chezmoi diff
```
