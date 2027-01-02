# Repository guide

Source root: `home/`. Read the relevant guide first.

- [Layout](doc/repository-layout.md) · [Preview and deployment](doc/chezmoi.md) · [Troubleshooting](doc/troubleshooting.md)
- [Manifests](doc/manifests.md) · [Windows bootstrap](doc/windows-bootstrap.md) · [Linux/POSIX](doc/linux-posix.md)

## Trace changes

- Check app templates and `home/.chezmoiignore.tmpl`. Share common content. Template host differences via `.chezmoi.os` or profile data. Verify rendering and target selection per platform.
- Edit [global Codex rules](home/dot_codex/AGENTS.md.tmpl) for user-wide behavior, this file for repo rules. Windows deploys only Codex AGENTS.md via Scoop. Linux applies directly except headless.
- Always trace Windows apps through [Scoop mappings](home/.chezmoidata/windows/scoop.yaml) (`source_base`, `includes`). Verify abyss/margin link records. Use [targeted deployment](scripts/windows/deploy-scoop.ps1) or the [hook](home/.chezmoiscripts/windows/deploy/run_after_deploy-scoop.ps1.tmpl). Keep `ignore_path` for linked targets even when [paused](home/.chezmoidata/deprecated.yaml).
- Check [login scripts](home/Documents/Scripts/) and [tasks](home/.chezmoiscripts/windows/startup/run_onchange_after_setup-autostart.ps1.tmpl) together. Review [WezTerm sync](.github/workflows/sync-wezterm-config.yml) before moves or metadata edits.
- Trace [Scoop](home/.chezmoidata/windows/scoop.packages.yaml) or [Paru](home/.chezmoidata/linux/paru.packages.yaml) groups through export and bootstrap. Inspect manifest diffs before regeneration and preserve unrelated edits. Arch includes local inventory.

## Verify

- Confirm `chezmoi source-path` matches this checkout. Preview targets or render hooks. Check `exact_` deletions. File-only applies skip hooks. Review startup, cleanup, install and export scripts before full applies.
- Trace shared fragments through `template_dependencies` and `run_onchange`. Test fragment-only refresh. Rendered comments can trigger reruns. Use `{{/* ... */}}` for template notes and verify identical bytes.
- After config or script edits, check related docs and fix stale information in the same PR.
- Keep one-off scripts in Codex temp outside the repo. Check [bootstrap](.github/workflows/bootstrap.yml) and [deployment tests](.github/tests/deployment/README.md) before cleanup. Recommend coverage for gaps. Get user approval for persistent tests or CI changes. Reuse fixtures and runners and verify path triggers.

