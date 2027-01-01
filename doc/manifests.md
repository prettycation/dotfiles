# Manifests and generated data

Generated manifests are runtime inputs for bootstrap scripts. Treat the YAML and
template data under `home/.chezmoidata/` as the preferred source of truth when
editing package metadata.

## Windows package manifest

Windows packages are declared in:

```text
manifests/windows.packages.json
```

Edit [scoop.packages.yaml](../home/.chezmoidata/windows/scoop.packages.yaml)
to change the shared Scoop inventory. The exporter builds `scoopGroups` and
`scoopBuckets` from the declarations alone. It orders groups by prompt order,
install priority and ID, sorts bucket aliases and keeps package order within
each bucket. Empty groups are omitted. Uninstalling Zed locally, for example,
leaves `zed/zed-loc` in the optional `editor-gui-zed` group.

Declare each package in one group. Add its approved HTTPS repository to
`scoopClassification.buckets` before enabling automatic installation. The
built-in `main` maps to ScoopInstaller/Main and stays out of `scoopBuckets`.
The `bootstrap-core-cli` group includes Git and PowerShell 7.
[Install both first](windows-bootstrap.md#prerequisites) because bootstrap
uses them before processing that group.

To compare this machine with the checked-in manifest, run this command
from the repository root in PowerShell 7.

```powershell
./scripts/windows/compare-scoop.ps1
```

It reads `scoop export` and reports local additions and missing packages,
including optional and manual entries. It never edits the manifest or adds
packages to `misc-lab`. Review differences before editing YAML.

The PowerShell completions hook reads `psc list --json` through the
PSCompletions module on version 8 and later. Older versions can return
objects or a two-column `Completion Alias` table. Each entry in
`powershellCompletions` stores one alias as a string or multiple aliases
as an array of strings. A multi-word alias stays a single string.
An empty, failed or invalid export leaves the manifest unchanged.

Both writers validate their input, lock the
read-modify-write operation and replace the file atomically. Each preserves
the other's sections and any unrelated fields. Only the Scoop sections
are independent of local inventory.

### Scoop package group selection

Step 15 processes required groups. Step 20 asks which default groups to skip
and which optional groups to add. A package marked `selection: optional` is
only offered in step 20, so putting it in a required group leaves it out of
both steps.

| Selection | Meaning |
| --- | --- |
| `required` | Installed first; needed by the bootstrap flow. |
| `default` | Installed unless skipped at the group prompt. |
| `optional` | Not installed unless selected interactively. |

In default and optional groups, the bootstrap prompts separately for packages
marked `optional` in `packageOptions`. The required group step skips them.

### Package install modes

Set `installMode` and `requiresAdmin` in `packageOverrides` for individual
packages. The exporter ignores these keys under `defaults`. Bootstrap assumes
`auto` and `false` when omitted. `requiresAdmin` labels optional packages in
the prompt. The bootstrap already runs elevated.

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

The Windows runtime manifest is maintained by hand. Edit the `runtimes`
array in `manifests/windows.runtimes.json`.
Use `node@22` to select a version or `node` for `latest`. The array is empty
by default. The Linux bootstrap reads `miseRuntimes` separately.

With `mise` on `PATH`, step 40 keeps an existing `$XDG_CONFIG_HOME/mise/config.toml`
or creates one from the declared runtimes. Without either, it skips installation.
Otherwise, it runs `mise install` and `mise reshim`, then checks the commands
for any declared runtimes on `PATH`.

The bootstrap accepts `-SkipMise`, `-SkipCargo`, `-SkipPSCompletions` and
`-SkipVSCode`. It still loads the runtime and Cargo manifests before these steps.

Only `cargo.packages.json` and `windows.packages.json` are updated by the
Windows hooks. After the first applicable apply, `run_onchange` compares
the rendered script with its last run. The completions hook tracks the
inventory reader and manifest writer. Installing a crate or changing the
local completion list alone does not trigger either hook.

## Generated manifest hooks

The Windows export hooks run on apply when their rendered script changes
and the required tools are available. The Scoop hook tracks the declarations
and its PowerShell helpers. It needs PowerShell 7 and has no scheduled
refresh or dependency on the local Scoop installation. The hooks live under
the following directory.

```text
home/.chezmoiscripts/windows/export/
├── run_onchange_after_convert-cargo-export.ps1.tmpl
├── run_onchange_after_convert-pscompletions-export.ps1.tmpl
└── run_onchange_after_convert-scoop-export.ps1.tmpl
```

On Arch, `home/.chezmoiscripts/linux/run_onchange_after_convert-paru-export.sh.tmpl`
uses the local package inventory and `home/.chezmoidata/linux/paru.packages.yaml`
to update `manifests/linux.arch.packages.json`. It uses a three-day marker.

Review generated diffs before committing. Keep classification changes in the
corresponding YAML. The Debian and Ubuntu manifests, Windows runtimes and
VS Code recommendations are separate bootstrap inputs outside these exporters.
