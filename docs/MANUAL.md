# Manual install

For a distro the installer has no package step for (Chimera Linux, Void, Alpine, Debian, openSUSE ...), or when you
want to pick every piece yourself. There are two ways:

- **A. Packages by hand, files by the installer** (recommended). You install the programs, then
  `./install.sh --no-packages` puts the files in place. It never runs your package manager, backs up every file it
  replaces, and `rice-uninstall` can take it all off again.
- **B. Everything by hand.** You copy the files yourself. Nothing runs that you did not type.

Either way, start with the repo:
```bash
git clone https://github.com/shadowww-dev/DarkShadowShell && cd DarkShadowShell
```

## 1. The programs

### Needed
The shell does not start, or a main part of it does not work, without these.

| What | Command it gives | Notes |
| --- | --- | --- |
| Hyprland **0.55 or newer** (or niri) | `Hyprland` / `niri` | the config is written in Lua, which needs 0.55. niri: blur needs 26.04 |
| Quickshell | `qs` | with Qt 6 Declarative, SVG, Multimedia and Wayland. Not packaged? Build it: quickshell.org |
| awww | `awww` | the wallpaper daemon (it was called swww) |
| matugen | `matugen` | the colors from the wallpaper. A release binary works: put it in `~/.local/bin` |
| Python 3, bash, jq, curl | `python3` `bash` `jq` `curl` | the helper scripts are bash and Python |
| core tools | `flock` `setsid` `timeout` `sha256sum` `find` `sed` `awk` | util-linux and coreutils (see *Chimera* below) |
| grim, slurp, wl-clipboard | `grim` `slurp` `wl-copy` | screenshots and the clipboard |
| playerctl, brightnessctl, pamixer | | media keys, brightness and volume |
| libnotify | `notify-send` | notifications from the scripts |
| PipeWire + WirePlumber | `wpctl` | sound |
| xdg-desktop-portal-hyprland + -gtk | | screen sharing, file pickers |
| a polkit agent | `hyprpolkitagent` | password prompts of apps |
| hypridle | `hypridle` | the screen turning off when idle |
| fonts | | a Nerd Font (JetBrains Mono Nerd), Noto, Noto Emoji. `rice-fonts` downloads the rest (Google Sans Flex, Material Symbols) into `~/.local/share/fonts` |

### Good to have
Each one adds a feature; without it that one feature is missing.

| What | For |
| --- | --- |
| NetworkManager (`nmcli`) | the Wi-Fi menu |
| bluez (`bluetoothctl`) | the Bluetooth menu |
| wf-recorder | the screen recorder |
| cliphist, wtype | clipboard history and pasting from it |
| ffmpeg, ImageMagick | thumbnails, the wallpaper picker, the login screen picture |
| zenity | file pickers of the scripts |
| upower, power-profiles-daemon | the battery and power modes |
| hyprsunset (niri: gammastep) | night light |
| xdg-user-dirs, xdg-utils | your Pictures folder, default apps |
| Papirus icons, adw-gtk theme, a cursor (Bibata) | the look of GTK apps; `rice-cursor` can download cursors |

### Extras you can leave out
The shell runs fine without any of these. With the installer, leave them out with `--skip=` (or `--minimal` for
all of them); it then does not copy their configs either.

| `--skip=` name | What |
| --- | --- |
| `waybar` | Waybar: only used when you turn the DarkShadow bar off |
| `kitty` | kitty. Keep another terminal: `rice-term` takes foot, alacritty, ghostty, wezterm, konsole or xterm |
| `fish` | fish shell and its config |
| `nautilus` | Nautilus: the shell has its own Files app |
| `fastfetch` | fastfetch |
| `btop` | btop |
| `cava` | the audio visualizer in the bar and widgets |
| `toys` | cmatrix and peaclock |
| `calendar` | GNOME Calendar (the clock opens it) |
| `pavucontrol` | the volume mixer window |
| `mpvpaper` | live (video) wallpapers |

### Chimera Linux
- Install with `apk add`. When you do not know a package name, ask for the command: `apk add cmd:jq cmd:grim cmd:slurp`.
- Chimera's core tools come from FreeBSD. The scripts need a few that are not there by default: check with
  `command -v flock setsid timeout sha256sum`, and add what is missing (`apk add cmd:flock` ...).
- Chimera has no systemd. It starts your D-Bus session and user services by itself (turnstile). Check in a terminal
  that `echo $DBUS_SESSION_BUS_ADDRESS` prints something. If it is empty, start Hyprland with `dbus-run-session Hyprland`.
- Quickshell and awww may not be packaged: build them from source (both are a CMake or Cargo build), or check
  `apk search quickshell`.

## 2A. The files, with the installer
```bash
./install.sh --no-packages                     # everything
./install.sh --no-packages --minimal           # without any extra
./install.sh --no-packages --skip=kitty,fish   # without some of them
```
Pick **Choose what to install** in the menu to turn whole parts off (fonts, config files, apps, saved settings) and
then each extra one by one. What you leave out stays out on updates (`~/.config/rice/skip`; `--all-extras` brings
everything back).

It shows the programs that are still missing at the end. Then log out, start Hyprland and press `SUPER + U`.

## 2B. The files, by hand
Some files have `@HOME@` and `@USER@` in them, which become your home folder and user name. Back up your own
`~/.config/hypr` (and any other folder below that you have) first.

```bash
sub() { if grep -qI . "$1"; then sed -e "s|@HOME@|$HOME|g" -e "s|@USER@|$USER|g" "$1" >"$2"; else cp "$1" "$2"; fi; }
tree() { (cd "$1" && find . -type f ! -name '.gitkeep') | while read -r f; do mkdir -p "$2/$(dirname "$f")"; sub "$1/$f" "$2/$f"; done; }

# the helper scripts (put ~/.local/bin in your PATH)
mkdir -p ~/.local/bin
for f in bin/*; do [ -f "$f" ] && sub "$f" ~/.local/bin/"${f##*/}" && chmod +x ~/.local/bin/"${f##*/}"; done

# the shell itself: bar, widgets, dock, launcher, Settings, the apps
for d in quickshell/*/; do tree "$d" ~/.config/quickshell/"$(basename "$d")"; done

# Hyprland's config and the shell's modules for it
tree config/hypr ~/.config/hypr
cp lua/*.lua ~/.config/hypr/

# the rest: take only the ones you want
for d in swaync matugen rofi; do tree config/$d ~/.config/$d; done
# extras: kitty fish fastfetch btop waybar waybar-presets
# for d in kitty fish; do tree config/$d ~/.config/$d; done

# sounds, the app icon, the download hashes, and where this copy lives (for rice-update and rice-uninstall)
tree sounds ~/.local/share/rice/sounds
cp assets/icon.png install/checksums.txt ~/.local/share/rice/
mkdir -p ~/.config/rice ~/Pictures/Wallpapers
echo "$PWD" >~/.config/rice/repo
cp VERSION ~/.config/rice/version
cp -n wallpapers/* ~/Pictures/Wallpapers/
```

Then let the shell set itself up, in this order (these are what the installer runs at the end):
```bash
python3 ~/.local/bin/hypr-set regen      # your Settings for Hyprland
rice-app install                         # Files, Photos, Music and Videos in the app menu
desktop-set state; rice-cc migrate; rice-notify apply; rice-rofi apply
rice-bar migrate                         # the DarkShadow bar (Waybar stays off)
rice-effects apply --no-reload; rice-minimal apply --no-reload
rice-fonts; font-set migrate             # downloads the fonts into ~/.local/share/fonts
rice-look apply                          # your terminal and shell follow the wallpaper
rice-cursor restore
```
Log out, start Hyprland and press `SUPER + U`. Hyprland starts the bar, the widgets and the wallpaper itself
(the `hl.exec_cmd` lines at the top of `~/.config/hypr/hyprland.lua`).

niri instead of Hyprland: copy everything the same way and run `rice-niri apply`, which writes
`~/.config/niri/config.kdl` (your own niri settings go in `~/.config/niri/user.kdl`).

## Updating
- Installed with 2A: `rice-update`, or Settings > Update Center.
- Installed with 2B: `git pull`, then copy the files again. Or switch to 2A for updates: `./install.sh --no-packages`.

## Uninstall
`rice-uninstall` (it needs this folder; `~/.config/rice/repo` tells it where it is). It stops the shell, puts back the
files you had before the first install, and moves everything the shell added to
`~/darkshadows-shell-removed-<time>/`. Look through that folder, then delete it. `-n` only shows what it would do,
`--keep-settings` keeps your Settings, and `--packages` also offers to remove the programs (on Arch, Fedora and Gentoo).

By hand: take out `~/.config/quickshell/{rice-*,hyprquickpaper}`, the scripts in `~/.local/bin` that are in this
repo's `bin/`, `~/.config/rice`, `~/.local/share/rice` and `~/.cache/rice`, then put your own `~/.config/hypr` back.
