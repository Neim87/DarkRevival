# How DarkShadow's Shell is put together

A map for anyone who wants to fix or change something. The shell is three things: Quickshell apps (QML) that draw
everything, small programs in `bin/` that do the work and keep the settings, and the window manager's config
(the niri config that `rice-niri` writes).

## The folders

| Folder | What is in it | Where it goes |
| --- | --- | --- |
| `quickshell/rice-desktop/` | the bar, the island, dock, widgets, launcher, menus, notifications, Infinite Desktop's view | `~/.config/quickshell/rice-desktop` |
| `quickshell/rice-settings/` | the Settings app (`SUPER + U`), one `*Page.qml` per page | `~/.config/quickshell/rice-settings` |
| `quickshell/rice-apps/` | Files, Photos, Music, Videos | `~/.config/quickshell/rice-apps` |
| `quickshell/rice-lockscreen/`, `rice-scene/`, `hyprquickpaper/` | lock screen, scenes, the old wallpaper picker | `~/.config/quickshell/…` |
| `bin/` | about 100 scripts (bash and Python), all named `rice-*` and a few others | `~/.local/bin` |
| `config/` | configs of other programs: hyprlock and hypridle (`hypr/`), kitty, fish, btop, matugen, rofi … | `~/.config/<name>` |
| `settings/` | default settings (`~/.config/rice/*.json`) for a fresh install | `~/.config/rice` |
| `sddm/` | the login screen theme | `/usr/share/sddm/themes/darkshadow-shell` (via `rice-sddm`) |
| `tests/` | checks to run by hand | |

`@HOME@` and `@USER@` in any file stand for your home and user name: replace them when you copy the file.

## Settings: one file, one writer

Every setting lives in a JSON file in `~/.config/rice/`, and each file has one program that writes it:

| File | Writer | Read by |
| --- | --- | --- |
| `hypr.json` | `hypr-set` (calls `rice-niri apply`) | `rice-niri`, Settings |
| `bar.json` | `rice-bar` | `Bar.qml`, `VBar.qml` |
| `desktop.json` | `desktop-set` | `shell.qml` (widgets, dock), Settings |
| `colors.css` | matugen (`config/matugen/`) | the accent color, read by the whole shell |
| `shadows.json`, `effects.json`, `minimal.json`, … | `rice-shadows`, `rice-effects`, `rice-minimal`, … | `Look.qml` |

The QML never writes these files itself: it runs the writer (`Quickshell.execDetached([... "desktop-set", ...])`),
shows the change at once, and reads the file back when it changes (a `FileView` with `watchChanges`, or the small
`Trigger` component). `hypr-set` takes `~/.config/rice/.hypr.lock` so two writers never meet; every writer saves to
`FILE.tmp` and renames it.

## niri

`rice-niri apply` writes `~/.config/niri/config.kdl` from the same settings, for the niri version it finds (a feature
newer niri has is only written for that version), checks it with `niri validate`, and falls back to a safer config
when it does not pass. Your own niri settings go in `~/.config/niri/user.kdl`.

Every keybind is in `~/.config/niri/binds.kdl` (the copy in `config/niri/`), sorted and commented, and nowhere else.
`rice-keymap` reads its sections and comments for the cheatsheet and Settings > Keybinds, and edits the same file.

## The desktop shell (rice-desktop)

`shell.qml` starts everything; most parts are loaded only while they are on or open (`LazyLoader`, `LazyPanel`).
Singletons hold what many parts share: `Look` (theme, blur, shadows, Minimal mode), `Player` (music), `Wm` (niri:
workspaces, windows), `BarSvc`, `Vibe`, `Fonts`, `Icons`, `Tr` (translations from `lang/*.json`).

Two rules that kept the shell from crashing:
- Never keep a Quickshell object (a `Toplevel`, a `DesktopEntry`) inside a JS object or array that outlives it.
  Keep its id and look it up when it is used. A binding that reads a deleted one crashes Quickshell (issue #21).
- Never bind a property twice in one object: the whole component then fails to load. `tests/qml-syntax.sh` catches it.

## Checking a change

```bash
bash tests/security.sh && bash tests/dock.sh && python3 tests/hotcorner.py && python3 tests/profile.py
bash tests/qml-syntax.sh          # needs qmllint (qt6-declarative)
```

Then copy the changed files to where they go (the table above), restart the shell with `rice-desktop restart` and
watch `~/.cache/rice/desktop.log`.
