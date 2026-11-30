# shellcheck shell=bash
# shellcheck disable=SC2034
# Distro detection + what to install.

DISTRO_ID=linux; DISTRO_NAME=Linux; DISTRO_LIKE=
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  DISTRO_ID="${ID:-linux}"; DISTRO_NAME="${NAME:-Linux}"; DISTRO_LIKE="${ID_LIKE:-}"
fi
FAMILY=other
case " $DISTRO_ID $DISTRO_LIKE " in
  *" nixos "*) FAMILY=nixos ;;
  *" arch "*|*" archlinux "*|*" artix "*|*" cachyos "*|*" endeavouros "*|*" manjaro "*|*" garuda "*) FAMILY=arch ;;
  *" fedora "*|*" nobara "*|*" ultramarine "*) FAMILY=fedora ;;
  # V6.70: Gentoo and the distros built on it (Calculate, Redcore, Funtoo ...): Portage, install/gentoo.sh
  *" gentoo "*|*" funtoo "*|*" calculate "*|*" redcore "*) FAMILY=gentoo ;;
esac
# the flavour inside a family, for messages (CachyOS, EndeavourOS, Manjaro, Nobara, Bazzite ...)
DISTRO_FLAVOR="$DISTRO_ID"
case "$FAMILY" in arch|fedora|gentoo) : ;; *) DISTRO_FLAVOR="$FAMILY" ;; esac
# the init system: systemd, or (Artix, Void) OpenRC, runit, s6, dinit. Without systemd the installer turns services on
# with that init, installs Artix's service scripts (NAME-openrc ...), and the session starts PipeWire itself
INIT_SYS=other
if [ -d /run/systemd/system ]; then INIT_SYS=systemd
else
  case "$(cat /proc/1/comm 2>/dev/null)" in
    runit*) INIT_SYS=runit ;; dinit*) INIT_SYS=dinit ;; s6-svscan*) INIT_SYS=s6 ;;
    *) if [ -d /run/openrc ]; then INIT_SYS=openrc
       elif [ -d /run/runit ] || [ -d /etc/runit/sv ]; then INIT_SYS=runit
       elif [ -d /run/s6-rc ] || [ -d /etc/s6/sv ]; then INIT_SYS=s6
       elif [ -d /etc/dinit.d ]; then INIT_SYS=dinit; fi ;;
  esac
fi
# Artix: the service script packages for its init (networkmanager-openrc ...), the ones that exist are installed
ARTIX_SVC_PKGS=(elogind dbus networkmanager bluez power-profiles-daemon)
# the services turned on at boot without systemd (Bluetooth and power modes are turned on where they are installed)
ARTIX_SERVICES=(dbus elogind NetworkManager)

# the Hyprland config is Lua, which needs Hyprland 0.55 or newer
HYPR_MIN_MAJOR=0; HYPR_MIN_MINOR=55
# Fedora Atomic (Bazzite, Silverblue, Kinoite...): packages are layered with rpm-ostree, not dnf
FEDORA_ATOMIC=0
if [ "$FAMILY" = fedora ] && [ -e "${OSTREE_BOOTED:-/run/ostree-booted}" ]; then FEDORA_ATOMIC=1; fi

# Arch packages, grouped so the installer can explain what it is doing.
PKG_DESKTOP=(hyprland hyprlock hypridle xdg-desktop-portal-hyprland xdg-desktop-portal-gtk hyprpolkitagent qt5-wayland qt6-wayland)
PKG_SHELL=(quickshell qt6-multimedia waybar swaync awww cava kitty fish fastfetch nautilus matugen)
PKG_TOOLS=(wf-recorder grim slurp wl-clipboard cliphist wtype libnotify xdg-user-dirs jq curl python playerctl brightnessctl pamixer
           imagemagick ffmpeg mpvpaper zenity networkmanager bluez bluez-utils pipewire pipewire-pulse pipewire-audio wireplumber
           btop cmatrix peaclock pavucontrol gnome-calendar hyprsunset upower power-profiles-daemon)
PKG_FONTS=(ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols noto-fonts noto-fonts-emoji inter-font)
# adwaita-cursors: a cursor from the repositories, so there is always one (Bibata is in the AUR; without an
# AUR helper it is downloaded from GitHub)
PKG_LOOK=(papirus-icon-theme gnome-themes-extra adw-gtk-theme adwaita-cursors bibata-cursor-theme-bin)
ARCH_PKGS=("${PKG_DESKTOP[@]}" "${PKG_SHELL[@]}" "${PKG_TOOLS[@]}" "${PKG_FONTS[@]}" "${PKG_LOOK[@]}")
# AUR packages the shell cannot work without (on Arch versions that do not have them in the repositories):
# yay is built for these by itself (mpvpaper: live wallpapers). The others (the Bibata cursor, peaclock ...) are skipped without an AUR helper:
# the installer downloads the cursor from GitHub instead.
AUR_NEEDED=(quickshell awww matugen niri xwayland-satellite mpvpaper)

# programs the desktop needs at runtime (shown at the end if something is missing)
NEED_CMDS=(Hyprland hyprlock hypridle waybar qs swaync-client awww matugen cava jq python3 grim slurp wl-copy wf-recorder notify-send)

# niri: the scrollable-tiling window manager. The shell runs on it as on Hyprland (install.sh asks which one:
# Hyprland, niri or both). xwayland-satellite runs X11 apps there; the GNOME portal gives screen sharing.
# hyprlock, hypridle and hyprpolkitagent stay: the lock screen, the idle timers and password prompts use them on niri too.
# gammastep is the night light there (hyprsunset needs Hyprland).
PKG_NIRI=(niri xwayland-satellite xdg-desktop-portal-gnome gammastep)
FPKG_NIRI=(niri xwayland-satellite xdg-desktop-portal-gnome gammastep)
# the newest niri for Fedora (blur needs niri 26.04): the COPR of niri's author, next to Fedora's own package
FEDORA_NIRI_COPR=yalter/niri

# Fedora packages (dnf). Hyprland, its tools and Quickshell come from the nett00n/hyprland COPR (the newest
# Hyprland, needed for the Lua config); awww from scottames/awww. Nerd Font icons and the Bibata cursor are not
# in Fedora: rice-fonts and the installer download them.
# "a|b": the first of these names your Fedora has (package names that changed between Fedora releases).
# Quickshell: errornointernet/quickshell is the COPR the Quickshell docs point to (nett00n/hyprland has it too).
# matugen is in Fedora 44 and newer; on older ones the installer downloads it from its GitHub releases.
FEDORA_COPRS=(nett00n/hyprland errornointernet/quickshell scottames/awww)
FPKG_DESKTOP=(hyprland hyprlock hypridle hyprsunset hyprpolkitagent xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
              qt5-qtwayland qt6-qtwayland)
FPKG_SHELL=(quickshell qt6-qtmultimedia waybar SwayNotificationCenter "awww|swww" cava kitty fish fastfetch nautilus matugen)
FPKG_TOOLS=(wf-recorder grim slurp wl-clipboard cliphist wtype libnotify xdg-user-dirs jq curl python3 playerctl brightnessctl pamixer
            ImageMagick "ffmpeg-free|ffmpeg" mpvpaper zenity NetworkManager bluez pipewire pipewire-pulseaudio wireplumber
            btop cmatrix pavucontrol gnome-calendar upower power-profiles-daemon tar xz unzip)
FPKG_FONTS=(rsms-inter-fonts google-noto-sans-fonts google-noto-emoji-fonts)
FPKG_LOOK=(papirus-icon-theme adw-gtk3-theme adwaita-cursor-theme)
FEDORA_PKGS=("${FPKG_DESKTOP[@]}" "${FPKG_SHELL[@]}" "${FPKG_TOOLS[@]}" "${FPKG_FONTS[@]}" "${FPKG_LOOK[@]}")


# V6.83: the extras. The shell runs without each of these; "Choose what to install" (or --skip=, --minimal) leaves
# them out, and an update remembers it (~/.config/rice/skip, one name per line).
# NAME|label|what it is|Arch packages|Fedora packages|Gentoo packages|commands|config folders
EXTRAS=(
  "waybar|Waybar|the old bar, used only when the DarkShadow bar is off|waybar|waybar|gui-apps/waybar|waybar|waybar waybar-presets"
  "kitty|Kitty terminal|keep another terminal (foot, alacritty ...) if you leave it out|kitty|kitty|x11-terms/kitty||kitty"
  "fish|Fish shell|the terminal configs are made for it|fish|fish|app-shells/fish||fish"
  "nautilus|Nautilus|the shell has its own Files app|nautilus|nautilus|gnome-base/nautilus||"
  "fastfetch|Fastfetch|system info in the terminal|fastfetch|fastfetch|app-misc/fastfetch||fastfetch"
  "btop|btop|system monitor|btop|btop|sys-process/btop||btop"
  "cava|Cava|the audio visualizer of the bar and widgets|cava|cava|media-sound/cava|cava|"
  "toys|Terminal toys|cmatrix and peaclock|cmatrix peaclock|cmatrix|app-misc/cmatrix||"
  "calendar|GNOME Calendar|the calendar app the clock opens|gnome-calendar|gnome-calendar|gnome-extra/gnome-calendar||"
  "pavucontrol|Pavucontrol|the volume mixer window|pavucontrol|pavucontrol|media-sound/pavucontrol||"
  "mpvpaper|Live wallpapers|video wallpapers (mpvpaper)|mpvpaper|mpvpaper|gui-apps/mpvpaper||"
)
extra_field() { local IFS='|' a; read -r -a a <<<"$1"; printf '%s' "${a[$2]:-}"; }
# drop_extras NAME...: the packages, commands and config folders of these extras are left out
SKIP_CONF=()
drop_extras() {
  local e n x drop=() keep p alt hit
  for e in "${EXTRAS[@]}"; do
    n="$(extra_field "$e" 0)"
    for x in "$@"; do [ "$x" = "$n" ] || continue
      # shellcheck disable=SC2207
      drop+=($(extra_field "$e" 3) $(extra_field "$e" 4) $(extra_field "$e" 5) $(extra_field "$e" 6))
      # shellcheck disable=SC2207
      SKIP_CONF+=($(extra_field "$e" 7))
    done
  done
  [ "${#drop[@]}" -gt 0 ] || return 0
  _in_drop() { local d; for d in "${drop[@]}"; do [ "$1" = "$d" ] && return 0; done; return 1; }
  keep=(); for p in "${ARCH_PKGS[@]}"; do _in_drop "$p" || keep+=("$p"); done; ARCH_PKGS=("${keep[@]}")
  keep=(); for p in "${FEDORA_PKGS[@]}"; do hit=0; IFS='|' read -r -a alt <<<"$p"; for x in "${alt[@]}"; do _in_drop "$x" && hit=1; done; [ "$hit" = 1 ] || keep+=("$p"); done; FEDORA_PKGS=("${keep[@]}")
  keep=(); for p in "${NEED_CMDS[@]}"; do _in_drop "$p" || keep+=("$p"); done; NEED_CMDS=("${keep[@]}")
  GENTOO_DROP=("${drop[@]}")
  return 0
}
GENTOO_DROP=()
skip_conf() { local c; for c in "${SKIP_CONF[@]}"; do [ "$1" = "$c" ] && return 0; done; return 1; }
