# Applying with chezmoi

This repository uses `home/` as the chezmoi source root. File and directory names
inside `home/` follow chezmoi conventions, for example `dot_config` maps to
`~/.config` and `dot_gitconfig.tmpl` renders to `~/.gitconfig`.

The repository records the expected chezmoi version in `.chezmoiversion`.
Upgrade chezmoi before applying if your local version is older or incompatible.

## First apply

Initialize the source:

```powershell
chezmoi init https://github.com/prettycation/dotfiles
```

Inspect changes before writing to the target home directory:

```powershell
chezmoi diff
chezmoi apply
```

If the repository is already initialized as your source:

```powershell
chezmoi source-path
chezmoi diff
chezmoi apply
```

Always review `chezmoi diff` before applying changes on a machine with existing
configuration.

## Bitwarden and secrets

For Bitwarden-backed templates, run `bw login` if needed and unlock the vault
in the shell where you will run `chezmoi init`.

```powershell
$env:BW_SESSION = bw unlock --raw
```

If GitHub API access is needed by chezmoi externals or templates, set
`CHEZMOI_GITHUB_ACCESS_TOKEN` before rendering templates:

```powershell
$env:CHEZMOI_GITHUB_ACCESS_TOKEN = "<token>"
```

On a non-headless host, the config template reads the GitHub token from
Bitwarden when `CHEZMOI_GITHUB_ACCESS_TOKEN` is unset and `BW_SESSION` is
available. These checks run when chezmoi generates its configuration.
If you unlocked Bitwarden after initialization, rerun `chezmoi init` from the
existing source with `BW_SESSION` set to populate personal template data.

## Host and profile detection

Review `home/.chezmoi.toml.tmpl` before first apply. It controls local profile
data such as:

- `personal`
- `work`
- `headless`
- `ephemeral`
- `osid`
- email and account fields
- selected secret values
- GitHub token exposure
- Bitwarden command behavior

The Debian VPS installer sets `DOTFILES_HEADLESS=1` for Linux initialization.
This selects the headless profile before hostname checks. The ignore template
then limits deployment to the terminal tools listed in its headless block.

For regular hosts, known personal hostnames are classified as personal. The placeholder work host
is classified as work. Unknown interactive hosts ask whether they are headless or
ephemeral. Unknown non-interactive hosts default to headless and ephemeral.

Some environments skip hostname detection. When `CODESPACES` or
`REMOTE_CONTAINERS_IPC` is nonempty, or the username is `root`, `ubuntu`,
`vagrant` or `vscode`, the template sets both `headless` and `ephemeral`.
On Linux, `DOTFILES_HEADLESS=1` sets `headless` and leaves `ephemeral` unchanged.

Personal secrets require a personal host and `BW_SESSION`. This also applies
to non-interactive sessions.

## Conditional files

`home/.chezmoiignore.tmpl` controls which files apply on each platform and
profile. Many checked-in files are intentionally ignored depending on:

- `.chezmoi.os`
- Linux, Darwin, or Windows platform checks
- whether the profile is personal
- package metadata that declares `ignore_path`
- generated template data

The file list shown in repository documentation is therefore the source tree, not
necessarily the exact target tree that will be applied on a given host.

## LazyVim news and Tacky Borders colors

[LazyVim](../home/dot_config/nvim/lazyvim.json.tmpl) records which news you have
read in `~/.config/nvim/lazyvim.json`. The template keeps the local `news` map
and generates the extras and version fields. On a new machine, LazyVim fills in
the empty map on first use. If the file contains invalid JSON or an unexpected
`news` value, rendering stops so you can repair the file before applying.

On Windows, [Tacky Borders](../home/dot_config/tacky-borders/config.yaml.tmpl)
uses the palette that YASB's wallpaper script writes to
`~/.config/yasb/matugen/tacky-colors.txt`. If you set `YASB_CONFIG_HOME`,
chezmoi looks under that directory instead. The palette must contain one
`name=#RRGGBB` line for each of `active`, `inactive`, `stack`, `monocle` and
`floating`. A missing or invalid palette selects the default colors as a group.
The wallpaper script still updates colors live. Edit the template for other
settings such as window rules and animations.

After reading news or changing the wallpaper, preview either file with
`chezmoi diff ~/.config/nvim/lazyvim.json` or
`chezmoi diff ~/.config/tacky-borders/config.yaml`.

## Pausing configuration deployment

Edit [deprecated.yaml](../home/.chezmoidata/deprecated.yaml) to keep an app's
files in Git while skipping deployment. Remove the entry to resume deployment.

- Put home-relative target paths in `deprecated.paths.all` or under
  `windows`, `linux`, or `darwin`. For example, use `.config/yazi`.
- For Scoop, add the exact `name` or `scoop_app` from
  [scoop.yaml](../home/.chezmoidata/windows/scoop.yaml) to `deprecated.scoop`.
  This also works for template-only apps such as SpaceKey.
- An exact `ignore_path` in `paths.all` or `paths.windows` also skips that
  Scoop mapping. A trailing `/` or `/**` is optional. Other glob patterns
  only affect chezmoi's own ignore rules. Keep the mapping in place so
  chezmoi continues to ignore the linked path.

These settings leave existing files, package installation and login tasks alone.

## Windows Scoop-managed configuration

For applications installed through the abyss or margin bucket, check the
installed link records under `scoop prefix <package>` to locate the real
configuration directory. Codex, for example, links `~/.codex` to a shared
Scoop persist directory.

Declare the source and destination in
[`home/.chezmoidata/windows/scoop.yaml`](../home/.chezmoidata/windows/scoop.yaml).
Paths in `source_base` are relative to `home/`. For a single source file,
include the filename in the destination. The hook resolves destinations in
this order.

1. If `current_path` is present, it selects a path under the app's `current`
   directory. An empty string selects the directory itself.
2. Otherwise, the hook matches `target_base` against the end of a link target
   recorded in `@abgox.abyss.json`. A declared link requires a valid record
   and exactly one matching target. Missing or ambiguous matches block deployment.
3. For an app without a link, `target_base` is relative to the app's existing
   persist directory. Omit it to use that directory itself. This also applies
   to an Abyss v2 record with no `links` field, such as InputTip, when the
   installed manifest declares neither `link` nor `abyss.link`.

Set `ignore_path` for files or directories that would otherwise be applied
directly through a Scoop-managed link. If a target or cache path is unexpected,
see [Scoop deployment troubleshooting](troubleshooting.md#scoop-deployment-paths).

The [full hook](../home/.chezmoiscripts/windows/deploy/run_after_deploy-scoop.ps1.tmpl)
and [targeted command](../scripts/windows/deploy-scoop.ps1) use the same
mappings and write policies. A file-only `chezmoi apply` skips the hook.
From the repository root in PowerShell 7, preview and deploy a single file
without running other hooks, installing packages or updating manifests.

```powershell
$deploy = './scripts/windows/deploy-scoop.ps1'
$source = '.chezmoitemplates/windows/windows-apps/wiri/config/binds.kdl'
& $deploy -Source $source -Preview
& $deploy -Source $source
& $deploy -App Wiri -Preview
& $deploy -All -Preview
```

`-Source` accepts absolute paths or paths relative to `home/`. It selects the
mapped file and templates that list the source in `template_dependencies`.
`-App` accepts `name` or `scoop_app`. Use `-All` for every active mapping.
Excluded, paused, unknown or ambiguous paths never widen the request.
Preview lists each destination, scope, action and reason without writing
targets or state. Exit codes are 0 for success, 1 for failure and 2 for
pending work. Failures take precedence. A full run skips uninstalled apps.
It saves successful results even if a different file fails.

The resolver checks absolute Process, User and Machine settings in that
order. For `SCOOP` and `SCOOP_GLOBAL` the first configured root with an
`apps` directory wins. Without an absolute setting the defaults are
`~/scoop` and `$env:ProgramData/scoop`. For `XDG_STATE_HOME` the first
absolute setting wins even if the directory is new. It defaults to
`~/.local/state`. Preview identifies the selected scope and reports differing
settings. A valid but outdated override can be corrected for the current
shell. See [troubleshooting](troubleshooting.md#scoop-deployment-paths).

An installation needs a valid `current` directory and matching manifest and
install records. User installations take precedence over global ones.
Declared abyss links require exactly one matching record of the expected
type under the installation's persist tree. Static files copy byte for byte.
Templates use `target_encoding`. Unchanged bytes are left alone. `-Force`
or `CHEZMOI_SCOOP_FORCE=1` bypasses ordinary cache hits while preserving
merge and private-input checks. A missing merge policy leaves its file pending.

The Windows Weasel mapping targets `Rime.Weasel.nightly` and shares its
Rime source with Linux. It copies the top-level and dictionary YAML files,
the Lua modules listed in `includes` and `lua/simplehttp.dll`. Add new Windows
modules to that list explicitly. Local Lua files and the Linux `.so` stay out.

Under the selected state directory, `chezmoi/scoop-deploy-state.json` is
a disposable render cache. Version 1 entries are rechecked on first use.
Keep `chezmoi/scoop-merge-baselines.json` separately. Removing it loses
accepted decisions. Concurrent jobs serialize reads and updates. An app or
full run prunes obsolete cache entries without deleting deployed files.

Declare private template inputs in `private_inputs`. Only explicit
`-RefreshPrivate` with `-Source` or `-App` can render them, and only for a
user installation. Refresh after changing a secret or reinitializing the
personal profile. Missing inputs leave the existing output alone. Preview,
ordinary saves and full runs never retrieve private inputs from the vault.

```powershell
& $deploy -Source dot_espanso/match/account.yml.tmpl -RefreshPrivate
```

### Saving from Neovim on Windows

Apply the Neovim configuration and restart Neovim after changing Scoop
mappings. The Windows [save handler](../home/.chezmoitemplates/windows/windows-apps/chezmoi-save.lua.tmpl)
replaces the LazyVim watcher. Each write checks the actual path, including
after `:saveas`. Before recording an ordinary save, the handler checks
`chezmoi managed` with secrets and external refreshes disabled. It skips
sources ignored on this platform and clears their old retry entries.
Before a file-only apply through `chezmoi.nvim`, the handler checks managed
templates with `chezmoi cat --skip-secrets`. If chezmoi skips a template
because it needs a secret, even through an include, the save stays
`pending` and the destination stays untouched. An empty render is valid.
SSH and private Mihomo templates need a manual apply with the vault unlocked.
Saving a mapped source or declared dependency runs only `-Source`. The
command checks the current mapping, installation and merge policy again.

Rapid saves to the same path coalesce. Different paths run in sequence.
On exit Neovim waits up to five seconds for the queue. Run
`:ChezmoiSaveStatus` in the current or next session to see unconfirmed
(`pending`) and failed saves. The status stores the source-relative path
and outcome under Neovim's state directory. It omits file contents and
child process output. A timeout leaves the saved source intact.

To investigate, use the reported path in a preview. Resolve any conflict
or exit the running app, then save the file again to retry and clear its
status on success. You can also retry just that source from the repository
root. A manual command does not update Neovim's status.

```powershell
$source = '.chezmoitemplates/windows/windows-apps/wiri/config/binds.kdl'
./scripts/windows/deploy-scoop.ps1 -Source $source -Preview
./scripts/windows/deploy-scoop.ps1 -Source $source
```

For a private Scoop input, use the explicit refresh above. For an ordinary
source, inspect the target with `chezmoi diff --source-path <source-file>`
and apply only that file with `chezmoi apply --source-path <source-file>`.

### Flow Launcher and Windhawk

The `merge` patterns in each mapping match output paths. Each setting or
group has two accepted fingerprints, one for the repository and one for
the destination. A local edit alone stays local. An independent repository
edit updates just its group. If both sides changed the same group to
different values, deployment keeps the local value and lists that group
as pending. Other groups can still be applied.

With no baseline, an existing file keeps all differences pending, including
missing keys. Dropping the last managed group leaves an empty baseline.
If the file still exists, deployment can then add a new group automatically
when all its keys are absent locally.

Use the names from preview to accept individual differences.
Either decision persists until another edit. The command still checks the
rest of that file. Preview a decision by adding `-Preview`.

```powershell
$flow = '.chezmoitemplates/windows/windows-apps/flow-launcher/Settings/Settings.json.tmpl'
& $deploy -Source $flow -Preview
& $deploy -Source $flow -KeepLocal Hotkey -ApplyRepository CustomBrowser
$mod = '.chezmoitemplates/windows/windows-apps/windhawk/Engine/Mods/windows-11-taskbar-styler.ini.tmpl'
& $deploy -Source $mod -ApplyRepository 'Settings.controlStyles[0]'
```

- **Flow Launcher** can initialize absent files on first use. Once a baseline
  exists, deleting a file locally keeps it absent, even if a runtime becomes
  available or the repository drops the last managed group. To restore all
  managed settings for that file, preview
  `& $deploy -Source $flow -ApplyRepository '*' -Preview`, then repeat
  without `-Preview`. A partial decision cannot recreate a deleted file.
  Exit Flow completely and rerun the file command if it reports a running instance.
  Flow saves on exit, so the retry reads that final version. Shortcut fields
  are independent. Each browser or explorer list travels with its selected
  index. Arrays retain their order. The plugin map uses IDs and manages
  keywords, priority, search delay and the two disabled flags. Existing
  version information, window placement, counters, history, credentials
  and unknown local fields stay local. Only an explicit private refresh can
  update the GitHub plugin token.

  Flow's main settings keep working Python and Node paths. For each missing
  or stale local path, deployment checks the user installation and then the
  global installation for `python312/current/pythonw.exe` or
  `nodejs-lts/current/node.exe`. A missing runtime leaves that field alone.
  Deployment rechecks both choices on each run and includes only a fingerprint
  in the cache. After installing a runtime, exit Flow and rerun
  `& $deploy -Source $flow`.
- **Windhawk** requires an existing UTF-16LE mod INI and an installed DLL.
  It manages `Mod.Disabled` and declared `[Settings]` keys. Each indexed
  style target and all its local styles form a group. Adding a local style
  conflicts with a repository change to a different target. If both sides
  switch to the same target and all managed styles agree, deployment
  accepts the change without rewriting the INI. Accepting the repository
  updates only declared keys and explicit removals. Local-only styles,
  the installed DLL, architecture and version stay local. Full runs skip
  missing or invalid local mods. Targeted runs report them as pending.
  A malformed repository INI fails either run.
  Only settings changes update `SettingsChangeTime`.
  A locked or changing destination is retried up to three times. Retry
  the same command after the app finishes writing.

Omitting a field from the repository stops managing it. An empty value
remains a value. For an intentional deletion, omit the field and list it
under `remove_settings` in the mapping, keyed by output path. Use dotted
JSON field names for Flow and keys relative to `[Settings]` for Windhawk.
Adding a style to `remove_settings` counts as a repository change even
if the repository stopped managing that style in an earlier deployment.
Local edits to the same style group still trigger a conflict if the
proposed result differs from the local settings.

Taskbar Styler stops at the first missing or empty entry in each list.
This applies to `controlStyles[n].target`, each target's `styles[n]`,
`styleConstants[n]` and `themeResourceVariables[n]`. Preview and deployment
check the proposed INI, including local-only entries. If a gap would hide
a previously readable or newly added entry, the responsible group stays
pending and keeps its previous baseline, even with `-ApplyRepository`.
If a local target is already missing or empty, new styles for that target
or later targets wait until the gap is filled. Adding a style alone leaves
the gap untouched. Restoring the target in the same deployment lets the
new styles apply immediately.
Independent changes and safe trailing deletions can still proceed.

To disable a middle entry, keep its key in the template with `//` as the
value, for example `controlStyles[1].target=//` or
`controlStyles[0].styles[1]=//`. Remove that key from `remove_settings`.

**Upgrading from `3136f70` with custom removal rules.** The first
deployment can reapply removals you previously declined with `-KeepLocal`.
Before deploying, preview each affected file with
`& $deploy -Source $mod -Preview`. To keep those local values, pass all
affected groups for that file together, for example
`& $deploy -Source $mod -KeepLocal 'Settings.controlStyles[0]','Settings.controlStyles[1]'`.
The shipped mappings have no removal rules.

For example, a Flow mapping can include the following declaration.

```yaml
remove_settings:
  Settings/Settings.json: [PreviewHotkey]
```

### btop on Windows

Scoop links `btop.conf` and `themes` to `persist/btop`. Before the first
apply on an existing installation, close btop. From the Scoop root that
contains both `apps` and `persist`, compare the two file IDs.

```powershell
fsutil file queryfileid .\apps\btop\current\btop.conf
fsutil file queryfileid .\persist\btop\btop.conf
```

If the IDs differ, btop reads a separate file and the hook updates only
the persistent copy. Back up both files outside Scoop and transfer any
settings you want to keep to `home/dot_config/btop/btop.conf.tmpl`. Run
`scoop reset btop` to restore the hard link from the persistent copy.
Global installations require administrator rights for this step. Verify
that the IDs match before applying.

### Clash Verge Rev

The Clash Verge Rev entry in `scoop.yaml` maps only `profiles/Script.js.tmpl`
to `profiles/Script.js`. Keep subscription scripts separate to avoid running
the global logic twice. The mapping leaves client settings and TUN controls
alone. It does not reload Clash Verge Rev.

Use a personal Windows profile with PowerShell 7 and a per-user abyss
installation. Check the selected user destination with `-Preview` before
refreshing the private rules.

Create one personal Bitwarden Secure Note named `clash-verge-private-rules`.
Put a JSON object in its Notes field. Replace these examples with your rules.

```json
{
  "blockKeywords": ["Traffic remaining"],
  "blockedDomains": ["ads.example.org"],
  "directDomains": ["local.example.org"],
  "proxyDomains": ["service.example.org"],
  "proxyGroup": "Example service",
  "excludeKeywords": ["Trial"]
}
```

Use nonempty arrays of literal keywords and domain suffixes. Mihomo uses
backticks to separate filters, so keywords cannot contain backticks.
Choose a unique proxy group name without commas. `blockKeywords` filters all nodes.
`excludeKeywords` filters the dedicated group used by `proxyDomains`.

Mihomo and Clash Verge Rev use the same note. Mihomo filters the Airport
provider with all block keywords and applies the extra exclusions only to
the dedicated group. Empty Mihomo fallback, regional and dedicated groups
reject traffic. Region filters stay in each client. Mihomo checks
blocked suffixes first, then custom direct rules, Microsoft rules and
private proxy suffixes. Clash keeps its own rule order.

Without a personal profile or a nonblank `BW_SESSION`, chezmoi skips
`.config/mihomo/config.yaml`. The `private_` source prefix restricts the
rendered file to the owner on POSIX systems.

Use the same Bitwarden account for chezmoi and the CLI. If the generated
configuration selects `rbw`, set `bitwarden.command` to `bw` for this workflow.
After unlocking the CLI as described above, keep `BW_SESSION` available
in the same shell. Run `bw sync` and refresh just this file.

```powershell
$rules = '.chezmoitemplates/private-rules.json.tmpl'
& $deploy -Source $rules -Preview
& $deploy -Source $rules -RefreshPrivate
```

This dependency selects only Clash's `profiles/Script.js` in Scoop.
Mihomo keeps its own profile and vault checks under chezmoi. Changing the
note alone cannot invalidate a cache hit. Refresh explicitly after a note
change. Invalid rules fail rendering before the existing script is touched.

The rendered script and the YAML files generated by Clash Verge Rev can
contain the rules in plain text. Keep them and any backups out of Git.
Only the template belongs in the source tree.

## Windows client-area animations

On personal Windows desktops, the [animation hook](../home/.chezmoiscripts/windows/registry/run_onchange_after_enable-client-animations.ps1.tmpl)
enables **Animate controls and elements inside windows** for the current user.
It verifies the saved preference and sets only the corresponding bit in
`UserPreferencesMask` if the session changed without updating the profile.

The hook skips headless and ephemeral hosts. It runs on the first full
`chezmoi apply` and when the rendered script changes. Later manual changes
survive unchanged applies and logins. If a running leopardwm still reports
reduced motion in `lwm doctor`, run `lwm reload` to refresh it.

## Windows login tasks

The [registration hook](../home/.chezmoiscripts/windows/startup/run_onchange_after_setup-autostart.ps1.tmpl)
tracks the contents of `NuisanceWindow-manager.ps1` and the rendered `startup.ps1`
and `startup-admin.ps1` scripts. A change can prompt for elevation and register
tasks again on the next full apply. `Enabled = $false` skips registration and
leaves any existing task and its enabled state untouched.

[The desktop startup template](../home/Documents/Scripts/startup.ps1.tmpl) checks
for `leopardwm.exe` on `PATH` at render time. Only when it finds the executable
does it include the call to `Switch-WindowManager.ps1` at login.

## External resources

`home/.chezmoiexternal.toml.tmpl` declares external resources that chezmoi can
fetch or update. Review it before applying on a new machine. External downloads
may require network access to GitHub and may benefit from an authenticated GitHub
token.

## Removal rules

`home/.chezmoiremove.tmpl` is currently an empty placeholder for future
conditional cleanup/removal rules. If removal rules are added later, review them
carefully before applying on a machine with existing configuration.

## Windows script directories

Under [Windows hooks](../home/.chezmoiscripts/windows/), `deploy/` configures
Scoop before apply and deploys app files before generating shortcut guides.
`export/` updates manifests, `maintenance/` handles PSReadLine and Neovim,
`registry/` contains user settings, machine policies and client animations,
`remove/` handles cleanup, and `startup/` registers login tasks.
Manual commands remain in `scripts/windows/`.

Moving an onchange hook changes its state key. On the first script-enabled
apply after this move, expect eligible maintenance, registry and startup
hooks to run again, including possible elevation for login tasks or machine
changes. Review `chezmoi apply --dry-run --verbose` first.

## Windows registry

The machine hook also manages Windows Update independently of RyTuneX on
persistent personal Windows 11 Pro/Pro N desktops (build 22621 or newer).
It skips domain and WSUS clients. Do not apply on MDM-managed devices.
Back up the WindowsUpdate policy key and its AU subkey before applying.
The hook pins the installed DisplayVersion, excludes drivers from quality
updates and disables optional previews. It removes DisableWindowsUpdateAccess,
DoNotConnectToWindowsUpdateInternetLocations, AUOptions and NoAutoUpdate to
restore automatic servicing defaults. It leaves reboot preferences, services,
tasks and Store settings alone. No update scan or installation is requested.
The [release target](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-update#targetreleaseversion)
only applies through end of service. [Windows 11 Pro 24H2](https://learn.microsoft.com/en-us/lifecycle/products/windows-11-home-and-pro)
ended support on 2026-10-13. The pin cannot extend patch availability.
After a manual upgrade, an unchanged onchange hook will not run on a normal
apply. From the active checkout, render the machine hook to a temporary
file in PowerShell, review all machine policies and run the file only if
they are still wanted. This refreshes the target from the installed release.

```powershell
$hook = 'home/.chezmoiscripts/windows/registry/run_onchange_after_registry-machine.ps1.tmpl'
$file = Join-Path $env:TEMP ("registry-machine-{0}.ps1" -f [guid]::NewGuid())
Get-Content -Raw $hook | chezmoi execute-template | Set-Content -Encoding utf8 $file
if ($LASTEXITCODE -ne 0) { throw 'Machine hook rendering failed' }
Get-Content $file
# After review
pwsh -NoProfile -File $file
Remove-Item -LiteralPath $file
```

On persistent personal Windows desktops, the [RyTuneX backup](../assets/RyTuneX/RyTuneX_Backup.reg)
selects reviewed groups from the [registry catalog](../home/.chezmoitemplates/windows/registry/rytunex.yaml).
The current profile selects 58 groups, including 84 machine registry targets affecting all users.
The maintenance hook can also stop and disable nine services, disable VS collector startup and disable five scheduled tasks.
[Device options](rytunex.md#device-options) require separate consent.
See [recovery instructions](rytunex.md#services-and-scheduled-tasks) before applying.
Review the [audit](rytunex.md) before applying. The hooks read switches only and
never import the file. Setting a switch to zero or removing it leaves existing
values in place. A change to the rendered entries triggers a new check on the
next script-enabled apply.

The machine registry hook replaces remove-wsb on Windows. Its first render
checks the Windows Search dynamic content policy. It requests elevation only
for pending changes and checks again in the elevated child. User preferences
use the current SID without elevation. Registry entries use relative paths,
typed values and explicit null for deletion. A createUserKey entry only creates a missing key. The shared StdRegProv helper
checks types and reads back changes. Changes to the included helper invalidate
the rendered hook. Client animations keep their own desktop-only hook because
the session also requires a Windows API call.
