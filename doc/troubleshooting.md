# Troubleshooting

## `Scoop is not available on PATH`

Install Scoop first in a non-admin PowerShell session:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
irm get.scoop.sh | iex
```

Close and reopen PowerShell, then rerun the bootstrap from an elevated
PowerShell session.

## The bootstrap says PowerShell 7 was installed

Close the current window, open PowerShell 7 (`pwsh`) as Administrator, return to
the repository, and rerun:

```powershell
./scripts/bootstrap/windows/bootstrap.ps1
```

## Bitwarden secrets are empty

Make sure Bitwarden is unlocked and `BW_SESSION` is exported in the same shell
that runs chezmoi:

```powershell
$env:BW_SESSION = bw unlock --raw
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

The PowerShell completions step is skipped if `-SkipPSCompletions` is passed or
if no `powershellCompletions` entries are declared in the Windows package
manifest. Refresh the generated manifests from the chezmoi source data, then
rerun without `-SkipPSCompletions`.

## VS Code extensions were skipped

The VS Code step only runs when the `code` command exists. Install VS Code
through the optional editor group or manually, make sure `code` is available on
`PATH`, then rerun the bootstrap without `-SkipVSCode`.

## mise was skipped

The mise step is skipped if `mise` is not installed, if no runtime configuration
exists, or if runtime setup was explicitly disabled with `-SkipMise`. Install or
select the relevant runtime tooling group, then rerun as needed.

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
