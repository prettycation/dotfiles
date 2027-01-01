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
   recorded in `@abgox.abyss.json`. If the installed manifest declares a link,
   an empty or unmatched `target_base` causes the hook to skip the mapping.
3. For an app without a link, `target_base` is relative to the app's existing
   persist directory. Omit it to use that directory itself.

Set `ignore_path` for files or directories that would otherwise be applied
directly through a Scoop-managed link. If a target or cache path is unexpected,
see [Scoop deployment troubleshooting](troubleshooting.md#scoop-deployment-paths).

The [Windows Scoop deployment hook](../home/.chezmoiscripts/windows/run_after_deploy-scoop.ps1.tmpl)
copies the mapped files. Review the scope of the apply before running it.
A file-only apply excludes the hook and bypasses this deployment workflow.

The hook uses `SCOOP` from the current process or defaults to `~/scoop`.
It stores its cache in `$XDG_STATE_HOME/chezmoi/scoop-deploy-state.json`.
Check both variables in the shell running chezmoi. If `XDG_STATE_HOME` is
empty or relative, the cache path can resolve inside the working directory.
For a shared template used by a mapped file, list its source-relative path
in `template_dependencies` so a change invalidates the cached render.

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
installation. Set `SCOOP` if the installation is outside `~/scoop`, and set
`XDG_STATE_HOME` for the hook's cache. The shared Scoop hook resolves the
destination from the Scoop link record or the application's persist
directory. It can also select a global installation. Before deploying
private rules, check that the target belongs to your user account.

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
Unlock the CLI as described above. In the same shell, keep `BW_SESSION`
available, set `BW_NOINTERACTION=true`, run `bw sync` and review the scope
of `chezmoi apply`. If the template cannot read the note or validate its
fields, rendering stops before the script is written. Clash runs last so
the other apps can deploy first. A render error still fails the hook and
prevents its cache update. The hook can create parent directories before
rendering and writes directly to the target file after rendering.

The Clash mapping in `scoop.yaml` lists the shared rules template under
`template_dependencies`. The hook hashes the entry template and its listed
dependencies. A cache hit skips rendering and the Bitwarden lookup. Unlock
the vault for the first run after upgrading, a cache miss, or a change to
either template. Identical output leaves the target file untouched.

Changes to the Bitwarden note alone do not invalidate the cache. After
`bw sync`, the next cache miss picks up the updated rules. The existing
`CHEZMOI_SCOOP_FORCE=1` option rewrites **all** Scoop mappings and can
overwrite local changes.

The rendered script and the YAML files generated by Clash Verge Rev can
contain the rules in plain text. Keep them and any backups out of Git.
Only the template belongs in the source tree.

## Windows client-area animations

On personal Windows desktops, the [animation hook](../home/.chezmoiscripts/windows/run_onchange_after_enable-client-animations.ps1.tmpl)
enables **Animate controls and elements inside windows** for the current user.
It verifies the saved preference and sets only the corresponding bit in
`UserPreferencesMask` if the session changed without updating the profile.

The hook skips headless and ephemeral hosts. It runs on the first full
`chezmoi apply` and when the rendered script changes. Later manual changes
survive unchanged applies and logins. If a running leopardwm still reports
reduced motion in `lwm doctor`, run `lwm reload` to refresh it.

## Windows login tasks

The [registration hook](../home/.chezmoiscripts/windows/run_onchange_after_setup-autostart.ps1.tmpl)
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
