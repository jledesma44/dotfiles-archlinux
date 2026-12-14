# dotfiles-archlinux

Arch Linux dotfiles, with one folder per machine. Managed with [dotbot](https://github.com/anishathalye/dotbot) and layered on top of [dotfiles-base](https://github.com/jledesma44/dotfiles-base), which holds the configs shared with macOS (shell, git, tmux, nvim, kitty and more).

## Machines

| Machine | Folder | Config | Notes |
| --- | --- | --- | --- |
| iMac Pro | `imacarch-pro/` | `imacarch-pro.yaml` | Omarchy; T2 audio fixes, kmonad keyboards |
| Archbook | `archbook/` | `archbook.yaml` | Hyprland with waybar, rofi, hyprpanel, wlogout |

Each machine folder follows the same layout:

- `1.Scripts/`: setup scripts the install runs
- `2.Package-lists/`: `pkglist_pacman.txt` and `pkglist_yay.txt`
- Everything else: config folders linked into `~/.config` by the machine's `.yaml`

## Install

Clone `base` and `archlinux` side by side in `~/.dotfiles`. The folder names matter: the installer looks for base at `../base`.

```sh
mkdir -p ~/.dotfiles && cd ~/.dotfiles
git clone --recursive https://github.com/jledesma44/dotfiles-base.git base
git clone --recursive https://github.com/jledesma44/dotfiles-archlinux.git archlinux
```

Then run the installer with the machine name:

```sh
./archlinux/install imacarch-pro     # iMac Pro
./archlinux/install archbook         # Archbook
```

It installs base first, then that machine's configs and scripts. Run it without a name to list the machines it knows about.

Run it in your own terminal: the scripts ask for your `sudo` password. Running it again is safe.

If base isn't cloned yet, the installer clones it to `../base`. To keep base somewhere else, set `DOTFILES_BASE=/path/to/base`.

## Packages

Each machine's `1.Scripts/packages_install_update.zsh` installs whatever is missing from its package lists. It doesn't run a full system update.

- On Omarchy, update with `omarchy-update` first.
- Elsewhere, update with `sudo pacman -Syu` first.

Shell commands from base's zshrc (they use the hostname, so it must match the machine folder name):

| Command | What it does |
| --- | --- |
| `pacupdate` | Run this machine's package install script |
| `pd` | Save explicitly installed official packages to `pkglist_pacman.txt` |
| `yd` | Save explicitly installed AUR packages to `pkglist_yay.txt` |

Run `pd` and `yd` after installing new packages, then commit the updated lists.

## Adding a new machine

1. Create a folder named after the machine's hostname, plus a matching `.yaml`. Copying the closest existing machine is the easiest start:

   ```sh
   cd ~/.dotfiles/archlinux
   cp -r imacarch-pro thinkpad
   cp imacarch-pro.yaml thinkpad.yaml
   ```

2. In `thinkpad.yaml`, replace `imacarch-pro/` with `thinkpad/`, and remove anything the new machine doesn't need.
3. In any copied script, change `PROFILE_DIR="${DOTFILES_DIR}/imacarch-pro"` to the new folder name.
4. Only keep machine-specific configs. Anything shared belongs in dotfiles-base.
5. Commit and push, then on the new machine run `./archlinux/install thinkpad`.

The installer finds new machines automatically; it doesn't need editing.

## Updating

```sh
git -C ~/.dotfiles/archlinux pull
git -C ~/.dotfiles/base pull
```
