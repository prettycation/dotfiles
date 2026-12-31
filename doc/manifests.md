# Manifests and generated data

Generated manifests are runtime inputs for bootstrap scripts. Treat the YAML and
template data under `home/.chezmoidata/` as the preferred source of truth when
editing package metadata.

## Windows package manifest

Windows packages are declared in:

```text
manifests/windows.packages.json
```

The Scoop exporter combines `scoop export` with the group definitions and
package overrides in `home/.chezmoidata/windows/scoop.packages.yaml`. It
uses the installed buckets and packages, so a package listed in YAML may be
absent from the exported JSON on a machine where it is missing. The separate
PowerShell completions hook reads `psc list` and updates
`powershellCompletions` in the same manifest.

### Scoop package group selection

| Selection | Meaning |
| --- | --- |
| `required` | Installed first; needed by the bootstrap flow. |
| `default` | Installed unless skipped at the group prompt. |
| `optional` | Not installed unless selected interactively. |

In default and optional groups, the bootstrap prompts separately for packages
marked `optional` in `packageOptions`. The required group step skips them.

### Package install modes

| Mode | Meaning |
| --- | --- |
| `auto` or omitted | Installed by Scoop when the package's group is selected. |
| `manual` | Not installed automatically; shown as a manual follow-up. |
| `skip` | Excluded by the Scoop exporter and ignored by the bootstrap. |

The `bootstrap-core-cli` group contains 7zip, aria2, Git and PowerShell 7. Other groups cover CLI utilities,
shell workflow tools, Git/development tools, build/runtime tooling, file/PDF/image
tools, terminals, fonts, input methods, browsers, window management, desktop
customization, editors, AI tooling, media, networking, security, and system
utilities.

## Runtime, Cargo, and VS Code manifests

| Manifest | Purpose |
| --- | --- |
| `manifests/windows.runtimes.json` | Runtime declarations for mise. The bootstrap keeps an existing mise config and uses the manifest to create one when needed. |
| `manifests/cargo.packages.json` | Installed crates from `cargo install --list` with metadata from `home/.chezmoidata/cargo.packages.yaml`. |
| `manifests/windows.vscode-extensions.json` | VS Code extension recommendations installed by the VS Code task when `code` is available. |

These steps can be skipped with `-SkipMise`, `-SkipCargo`,
`-SkipPSCompletions`, and `-SkipVSCode`.

## Generated manifest hooks

The Windows export hooks run on apply when their rendered script changes
and the required tools are available. The Scoop hook includes a three-day
time marker, so a later apply can refresh the inventory even without a YAML
change. The hooks live under:

```text
home/.chezmoiscripts/windows/export/
├── run_onchange_after_convert-cargo-export.ps1.tmpl
├── run_onchange_after_convert-pscompletions-export.ps1.tmpl
└── run_onchange_after_convert-scoop-export.ps1.tmpl
```

On Arch, `home/.chezmoiscripts/linux/run_onchange_after_convert-paru-export.sh.tmpl`
uses the local package inventory and `home/.chezmoidata/linux/paru.packages.yaml`
to update `manifests/linux.arch.packages.json`. It also uses a three-day marker.

Review generated diffs before committing. Keep classification changes in the
corresponding YAML. The Debian and Ubuntu manifests, Windows runtimes and
VS Code recommendations are separate bootstrap inputs outside these exporters.
