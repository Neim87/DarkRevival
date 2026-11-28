# Contributing

Thanks for helping. DarkShadow's Shell is in maintenance mode: bug fixes and small improvements are very welcome,
big new features are best talked about in an issue first.

## Reporting a bug

Run `rice-report` (or Settings > About > Report a problem) and paste what it puts on your clipboard into a new issue,
with what you did and what happened. A screenshot or a short video helps a lot.

## Sending a pull request

- **Small and one thing.** One fix or one feature per pull request, on top of the current `main`. A big branch with
  many changes cannot be reviewed and usually ends up in conflicts.
- **Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** first: where things are, which program writes which
  setting, and the two QML rules that keep the shell from crashing.
- **Run the checks** before you push (CI runs them too):
  ```bash
  bash tests/security.sh && bash tests/dock.sh && bash tests/gentoo.sh && python3 tests/hotcorner.py
  bash tests/qml-syntax.sh && bash tests/infinite.sh
  shellcheck -x install.sh sync.sh install/lib/*.sh
  ```
- **Say how you tested it**: on which distro, Hyprland or niri, and what you could not test.
- Keep the style of the file you change: comments say *why*, in plain words. New text in Settings goes through
  `I18n.t("…")` (the desktop shell: `Tr.t("…")`).
- Settings are written by their program in `bin/` (`hypr-set`, `rice-bar`, `desktop-set` …), never by the QML.

## Sharing a theme

Settings > Appearance > Explore > **Share my setup**, then open a "Theme:" issue with the `-for-github.zip` file.
Only wallpapers you made or whose license lets them be shared.

## License

By sending a contribution you agree that it is released under the project's MIT license.
