# Manifests and generated data

Generated manifests are runtime inputs for bootstrap scripts. Treat the YAML and
template data under `home/.chezmoidata/` as the preferred source of truth when
editing package metadata.

## Windows package manifest

Windows packages are declared in:

```text
manifests/windows.packages.json
```

This manifest is generated from:

```text
home/.chezmoidata/windows/scoop.packages.yaml
```

It contains Scoop bucket declarations, package groups, package metadata, and
PowerShell completion specifications.

The exporter omits `main` from `scoopBuckets` but keeps its packages in
`scoopGroups`. The `bootstrap-core-cli` group includes Git and PowerShell 7.
[Install both first](windows-bootstrap.md#prerequisites) because the bootstrap
uses them before processing that group.

### Scoop package group selection

Step 15 processes required groups. Step 20 asks which default groups to skip
and which optional groups to add. A package marked `selection: optional` is
only offered in step 20, so putting it in a required group leaves it out of
both steps.

| Selection | Meaning |
| --- | --- |
| `required` | Installed first; needed by the bootstrap flow. |
| `default` | Offered as the default selection during interactive install. |
| `optional` | Not installed unless selected interactively. |

### Package install modes

Set `installMode` and `requiresAdmin` in `packageOverrides` for individual
packages. The exporter ignores these keys under `defaults`. Bootstrap assumes
`auto` and `false` when omitted. `requiresAdmin` labels optional packages in
the prompt. The bootstrap already runs elevated.

| Mode | Meaning |
| --- | --- |
| `auto` or omitted | Installed by Scoop when the package's group is selected. |
| `manual` | Not installed automatically; shown as a manual follow-up. |
| `skip` | Ignored by the bootstrap. |

The required bootstrap group covers core bootstrap tools such as archive support,
download acceleration, Git, and PowerShell 7. Other groups cover CLI utilities,
shell workflow tools, Git/development tools, build/runtime tooling, file/PDF/image
tools, terminals, fonts, input methods, browsers, window management, desktop
customization, editors, AI tooling, media, networking, security, and system
utilities.

## Runtime, Cargo, and VS Code manifests

| Manifest | Purpose |
| --- | --- |
| `manifests/windows.runtimes.json` | Runtime/toolchain declarations for mise. |
| `manifests/cargo.packages.json` | Cargo package declarations consumed by the Windows bootstrap Cargo step. |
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
the rendered script with its last run. Installing a crate or changing
`psc list` alone does not trigger the Cargo or PowerShell completions hook.

## Generated manifest hooks

Generated manifests are refreshed by chezmoi onchange export hooks under:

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
