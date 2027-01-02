# Repository Guide

Use the guide for the task at hand. The chezmoi source root is `home/`.

| Task | Read first |
| --- | --- |
| Locate a dotfile or template | [Repository layout](doc/repository-layout.md) |
| Change, preview, or deploy configuration, including Scoop-managed Windows apps | [Applying with chezmoi](doc/chezmoi.md) |
| Change package groups, runtimes, or generated manifests | [Manifests and generated data](doc/manifests.md) |
| Change or test Windows bootstrap | [Windows bootstrap](doc/windows-bootstrap.md) |
| Work on Linux or POSIX setup | [Linux and POSIX setup](doc/linux-posix.md) |
| Diagnose setup or deployment failures | [Troubleshooting](doc/troubleshooting.md) |

## Trace the source and deployment path

- For Codex rules, edit [the global template](home/dot_codex/AGENTS.md.tmpl) for user-wide behavior and this file for repository-specific guidance. Windows ignores `.codex` in direct applies and deploys only `AGENTS.md.tmpl` through the Scoop hook. Linux applies the template directly except on headless hosts, where the allowlist excludes Codex.
- For Windows app settings, check [scoop.yaml](home/.chezmoidata/windows/scoop.yaml) even when the app has no directory under `dot_config`. Follow `source_base` and `includes`. Apps such as Wiri use files under `home/.chezmoitemplates/windows/windows-apps/`. For abyss or margin apps, verify the installed link record and use the [Scoop deployment hook](home/.chezmoiscripts/windows/run_after_deploy-scoop.ps1.tmpl). Keep `ignore_path` for linked targets even when deployment is paused in [deprecated.yaml](home/.chezmoidata/deprecated.yaml).
- When changing a shared template, trace its callers. Check `template_dependencies` for cached Scoop renders and the rendered inputs of any `run_onchange` hooks. Verify that changing the fragment alone triggers the intended refresh.
- For Windows login behavior, check both [startup scripts](home/Documents/Scripts/) and [task registration](home/.chezmoiscripts/windows/run_onchange_after_setup-autostart.ps1.tmpl). For WezTerm changes, check the [upstream sync workflow](.github/workflows/sync-wezterm-config.yml) before moving files or editing sync metadata.
- For package groups, edit [Scoop data](home/.chezmoidata/windows/scoop.packages.yaml) or [Paru data](home/.chezmoidata/linux/paru.packages.yaml). Trace the relevant export hook and bootstrap consumer. Check the existing manifest diff before regenerating and preserve unrelated changes. The Arch exporter also reads the local package inventory.

When changing a dotfile, check where it applies and how it is deployed. Read the app's existing templates and `home/.chezmoiignore.tmpl` before deciding its scope. Use a `.tmpl` with `.chezmoi.os` or existing profile data when commands, paths, or content differ by host. Keep shared content in one source and verify the rendered output and target selection for each affected platform.

## Verify changes

- After changing configuration or scripts, review the relevant documentation for outdated paths, defaults, behavior, and instructions. Update any outdated content in the same PR as the change.
- Check `chezmoi source-path` against the checkout before previewing or deploying. For `exact_` directories, review target-only files that an apply would remove.
- Preview the affected targets or render the relevant hook first. A file-only apply skips deployment hooks. Before a full apply, check which startup, cleanup, installation, and export scripts would run.
- `run_onchange` compares the rendered script hash. Even a shell or PowerShell comment can trigger a rerun. For template-only notes, use `{{/* ... */}}` and check that the rendered bytes stay the same.
- Keep one-off validation scripts in the Codex temporary directory outside the repository. Before cleanup, check the [bootstrap workflow](.github/workflows/bootstrap.yml) and [Windows deployment suites](.github/tests/deployment/README.md) for relevant coverage. If a regression could slip through, explain the gap and recommend a case for the closest existing suite.
- Get user approval before adding persistent tests or changing CI. Reuse the suite's fixtures and runner. Verify that changes to the affected paths select the test in CI.

