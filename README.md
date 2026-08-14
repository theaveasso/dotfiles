# dotfiles

Configs for Neovim, [herdr](https://herdr.dev), fish, Hyprland, Waybar and Zed.
Linux uses GNU stow; Windows uses `install.ps1`.

## Layout

```
.config/
  nvim/               Neovim config (plain files, tracked here)
  herdr/config.toml   herdr config -- only this file is tracked
  zed/                Zed config -- three files, linked individually
  fish/               Linux only
  hypr/               Linux only
  waybar/             Linux only
install.ps1           Windows linker
gf-install-*.sh       Arch bootstrap scripts
```

## Where things land

`nvim` is the one config whose path differs between platforms -- it is XDG on
Linux but `LOCALAPPDATA` on Windows, which has no `~/.config` counterpart.
herdr and Zed are XDG-clean on both (`APPDATA` is the `XDG_CONFIG_HOME`
equivalent).

| Repo path | Linux | Windows |
| --- | --- | --- |
| `.config/nvim/` | `~/.config/nvim` | `%LOCALAPPDATA%\nvim` |
| `.config/herdr/config.toml` | `~/.config/herdr/config.toml` | `%APPDATA%\herdr\config.toml` |
| `.config/zed/{settings,keymap,tasks}.json` | `~/.config/zed/<name>` | `%APPDATA%\Zed\<name>` |
| `.config/{fish,hypr,waybar}/` | `~/.config/<name>` | not linked |

Zed gets three file links rather than one directory link because `%APPDATA%\Zed`
is not config-only -- it also holds Zed's database, logs and installed
extensions, none of which belong in this repo. Same reasoning as herdr, enforced
by the link table instead of `.gitignore`.

## Setup -- Linux (Arch)

```sh
git clone git@github.com:theaveasso/dotfiles.git ~/dotfiles
cd ~/dotfiles
./gf-install-master.sh
```

To link configs without running the installers:

```sh
stow --no-folding -t ~/.config .config
```

`--no-folding` matters. Without it stow symlinks whole directories, and herdr
would write its logs, sockets and `session.json` into this repo. With it, stow
creates real directories and symlinks only leaf files, so runtime state stays
outside the working tree. The trade-off: a newly added file under `.config/`
needs a re-run of stow to show up. Re-running is idempotent.

## Setup -- Windows

Real symlinks need Developer Mode. Enable it once via
**Settings > System > For developers > Developer Mode**, or from an elevated
PowerShell:

```powershell
New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" `
  -Name AllowDevelopmentWithoutDevLicense -Value 1 -PropertyType DWord -Force
```

Then, unelevated:

```powershell
git clone git@github.com:theaveasso/dotfiles.git D:\dotfiles
cd D:\dotfiles
.\install.ps1 -WhatIf   # preview
.\install.ps1
```

The script never deletes anything. An existing real file or directory in the
way is moved to `<name>.bak-<timestamp>` and reported. A link that already
points at this repo is left alone; one pointing elsewhere is skipped unless you
pass `-Force`.

Without Developer Mode, directory links fall back to junctions (no privileges
needed), but the single-file links -- `herdr`'s `config.toml` and Zed's three --
will fail. A junction cannot point at a file.

Links are created with `cmd`'s `mklink`, not `New-Item -ItemType SymbolicLink`.
Developer Mode only waives the privilege check for callers that pass
`SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE` to `CreateSymbolicLink`, and
PowerShell 5.1 does not -- that support arrived in PowerShell 7. So `New-Item`
fails unelevated with "Administrator privilege required" even with Developer
Mode on, while `mklink` succeeds. Do not swap it back.

## Notes

- herdr reloads config without a restart: `herdr server reload-config`, or
  `prefix+shift+r` (prefix is `ctrl+a`).
- Only `.config/herdr/config.toml` is tracked. `.gitignore` allowlists it and
  excludes everything else in that directory, since herdr is on the preview
  channel and keeps adding state files a blocklist would silently commit.
- `.config/fish/fish_variables` is tracked but fish rewrites it itself, so
  expect recurring diff noise there.
