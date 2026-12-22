# Customize

Everything is in **Settings** (`SUPER+U`). The same actions exist as commands:

```bash
rice-bar set style dynamic|flat|islands|island|pills|notch
rice-bar set position top|bottom|left|right
rice-bar set opacity 0.6
rice-bar set autohide on|off
```

## Rofi
Use **Settings > Rofi**, or the command line:

```bash
rice-rofi set theme shadow|graphite|midnight|rose|paper
rice-rofi set layout list|grid|bar
rice-rofi set position top|center|bottom
rice-rofi set transparency on|off
rice-rofi set blur on|off
rice-rofi reset          # defaults
rice-rofi restore        # give back your original rofi files
```
The theme is written to `~/.config/rofi/shadows.rasi` and loaded from `~/.config/rofi/config.rasi`. Your previous `@theme` lines are commented out (backup: `config.rasi.bak-rice-rofi`).

## Theme
```bash
rice-colors list             # all schemes
rice-colors mode ocean       # auto, grey, navy, mono, slate, stone, steel, ash, ink, ocean, sky, ...
```

## Notifications
```bash
rice-notify set pos_x left|center|right
rice-notify set style glass|solid|outline
rice-notify test             # send a test notification
rice-cc dnd on|off           # Do Not Disturb
```

## Idle & Lockscreen (hypridle + hyprlock)
```bash
rice-lock set lock_after 5          # minutes, 0 = never
rice-lock set suspend_after 30
rice-lock set clock big|stacked|minimal
rice-lock set background screenshot|wallpaper|color
rice-lock restore                   # give back your original hyprlock.conf and hypridle.conf
```

## Screenshots and recording
```bash
rice-hotcorner shot region   # screenshot of a region
rice-hotcorner record full   # start recording (run "record stop" to stop)
```
