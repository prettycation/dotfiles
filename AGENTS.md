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

For Windows apps installed through abyss or margin, check the installed Scoop link record and [deployment mapping](home/.chezmoidata/windows/scoop.yaml) before applying changes. Route linked configuration through the Scoop deployment hook. Keep package grouping in `scoop.packages.yaml`.

When changing a dotfile, check where it applies and how it is deployed. Read the app's existing templates and `home/.chezmoiignore.tmpl` before deciding its scope. Use a `.tmpl` with `.chezmoi.os` or existing profile data when commands, paths, or content differ by host. Keep shared content in one source and verify the rendered output and target selection for each affected platform.
