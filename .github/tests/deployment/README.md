# Windows deployment regressions

Run the same entry point as GitHub Actions from the repository root on Windows.
Use PowerShell 7.2+ with `pwsh`, `chezmoi.exe` and `nvim.exe` on PATH and a
temporary directory that supports hard links. CI uses chezmoi 2.75.1 and
Neovim 0.13.0. The local runner does not install tools.

```powershell
pwsh -NoProfile -File .github/tests/deployment/run.ps1
pwsh -NoProfile -File .github/tests/deployment/run.ps1 -Suite flow
```

Each suite runs in a separate PowerShell process with temporary state and
destinations. The runner removes its fixture even on failure. A failed
assertion stops the run with a nonzero exit code.

| Suite | What it exercises |
| --- | --- |
| lazyvim | LazyVim news, malformed JSON, managed settings and platform selection. |
| tacky | Wallpaper palettes, fallback gradients, static YAML changes and platform selection. |
| core | Temporary Scoop and Abyss metadata, hard links, cache invalidation, exclusions and encoding. |
| flow | Repository JSON, simulated Flow process state, conflicts, local deletion, runtime detection and private refresh. |
| windhawk | Repository INI files, style conflicts, no-op writes and index gaps. |
| completions | Real bootstrap child processes with an offline PSCompletions module and legacy inventory data. |
| registry | In-memory registry operations, scope, elevation preflight, hook rendering, animation and accessibility bits, simulated service and task backup, disable and restore. |
| saves | Headless Neovim save events and real chezmoi commands with a stand-in for the plugin adapter. |

Use `-Suite scoop` for core, flow and windhawk, or `-Suite config` for lazyvim and tacky.

## CI selection

An Ubuntu job runs `check-selection.ps1` and compares the PR merge commit to
its base or the main push to its previous commit. Linux-only and documentation
changes start no Windows deployment jobs. Each selected suite runs separately.
Manual runs, missing base commits and changes to the runner or workflow run
all suites. The existing bootstrap workflow has separate rules.

For example, editing Flow settings selects flow alone. Editing the shared
merge policy selects flow and windhawk. Update `select.ps1` and
`check-selection.ps1` together when adding new inputs. To preview a change
from the repository root in PowerShell, run

```powershell
./.github/tests/deployment/select.ps1 -Paths 'scripts/windows/scoop/flow.ps1'
```

Run the full command before submitting changes. To debug a failure, rerun
the named suite and look for the first failing assertion. Some scenarios
intentionally trigger warnings and failed or pending saves.
