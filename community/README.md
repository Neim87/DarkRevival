# Explore: themes from the community

Settings > Appearance > Explore shows the themes listed in `index.json`. Each one is a `.dstheme` file in `themes/`
(its settings and its wallpaper) with a small picture in `previews/`. `rice-explore` only downloads files from this
repo, and it checks each one against the size and SHA-256 written in `index.json` before it is used.

## Sending yours in

1. Settings > Appearance > Explore > **Share my setup**. Your desktop is saved in `~/DarkShadow-themes`, and the
   GitHub page to send it in opens.
2. Drop the `-for-github.zip` file on that page (GitHub does not take `.dstheme` files), add a name and send it.

Only send wallpapers you made yourself or whose license lets them be shared.

## Adding one (for the maintainer)

Download the `-for-github.zip` from the issue, then:

```bash
python3 community/add-theme.py ~/Downloads/user-s-setup-for-github.zip lake-maggiore "Lake Maggiore" "aLiveOS-Project" "Slow animations, an island bar and Lake Maggiore from above" cool,soft
```

It checks the file (a theme, a picture wallpaper, at most 60 MB), copies it to `themes/ID.dstheme`, makes
`previews/ID.jpg` and writes the entry with its `sha256` and `size` into `index.json`. Look at the preview, commit,
push, and close the issue. A theme with a live (video) wallpaper is refused: Explore takes pictures only.

The first four themes (Polar Lights, Dunes, Orbit, Mesh) have wallpapers drawn by a script, free to use.
