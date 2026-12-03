# Workflows

## Install / re-apply (user machine)

```sh
./install.sh        # asks language (ru/en) + workspaces (2/3/4)
```

Pipe install also works and self-bootstraps a fresh GitHub main copy before
prompting through the controlling terminal. The installer is portable `sh`
(it does not require Bash as the invoking shell); the deployed helper scripts
still require Bash at runtime:

```sh
curl -fsSL https://raw.githubusercontent.com/dustincorder/sweet-dots/refs/heads/main/install.sh | bash
```

Checks GitHub main (8-second timeout; no automatic pull), reports missing
packages with copyable pacman/AUR commands without installing them, explains
overwrites and asks consent. `--yes` skips consent; `--skip-update-check` is for offline
installs. Refuses root deployment: use the target user. Backs up replaced files under `$HOME/.local/state/sweet-dots/backups/<ts>/`,
copies `dotfiles/` (expanding `@HOME@` only), seeds
`$HOME/.local/share/sweet-dots/templates/`, runs
`settings.py --setup`. Then choose **Niri** on the login screen; the
previous session stays available.

Settings-rendered targets are skipped during the raw copy pass, so a live
Niri session never briefly receives unexpanded `@WORKSPACE_*@` templates.

Run the installer as the target user with that user's `$HOME`.
If the agent itself runs as root, scope the call down — never deploy
with root's environment:

```sh
runuser -u <target-user> -- env HOME=<target-home> ./install.sh
```

Same for everything user-scoped (`settings.py`, `systemctl --user`,
`gh`, wallpaper/matugen runs): `runuser -u <target-user> -- env
HOME=<target-home> XDG_RUNTIME_DIR=/run/user/<uid> ...`. Then verify
ownership (`stat -c '%U %n'` on a deployed file) — root-owned files in
a user home break the session. A wrong `$HOME` deploys into the wrong
home — see `TROUBLESHOOTING.md`.

## Change panel / widgets / shortcuts / language

GUI: `python3 ~/.config/niri/scripts/settings.py`
(or launcher entry, or `Mod+Shift+S`). GTK3 interface styled from the same Matugen palette as the bar, with a live
layout preview. Three tabs: General
(language, workspaces, position, sizes, clock date), Dock and widgets
(left/center/right groups, add/remove/reorder, built-in widgets + custom
shortcut widgets), Custom shortcuts (label/key/command/icon, validated:
non-empty label+command, key `[A-Za-z0-9_+-]+`, unique).

Headless equivalents:

```sh
python3 ~/.config/niri/scripts/settings.py --setup --language ru --workspaces 2
python3 ~/.config/niri/scripts/settings.py --refresh-style  # widget scale only
```

`apply()` writes `settings.json`, renders all `TARGETS`, backs up to
`~/.local/state/sweet-dots/settings-backups/<ts>/`, reloads niri config,
calls the Waybar supervisor for reload and crash recovery, and reloads swaync
config+css. No separate Waybar user unit is required.

## Change wallpaper / theme

`Mod+Shift+W` or `python3 ~/.config/niri/scripts/wallpaper.py`.
Picks from `$HOME/.local/share/niri/wallpapers/` (png/jpg/webp/avif),
runs Matugen (dark `scheme-content`, rollback on failure), applies the
wallpaper and `current.jpg` symlink, regenerates a transparent fastfetch
portrait, refreshes widget scale, reloads
niri + swaync + waybar. See `skills/wallpaper-theming/SKILL.md`.
`wallpaper.py --apply-current` is for startup (no panel reload); use
`--reapply-current` to regenerate the current wallpaper palette and reload
the running panel without opening the picker. The live installer does this
after rendering settings when `NIRI_SOCKET` is set.

## Validate (run before finishing any change)

```sh
git diff --check
python3 -m py_compile <touched scripts>.py
niri validate   # or: niri msg action load-config-file
```

Live reloads: `python3 ~/.config/niri/scripts/panel.py --reload`, `swaync-client --reload-config`,
`swaync-client --reload-css`, `swaync-client --toggle-panel` (smoke test).

## Add wallpapers from local sources

`prepare-wallpapers.sh` / `prepare-fastfetch-logo.py` build the optional
local pack from user-supplied image directories (env-overridable path).
Sources and outputs stay on the machine — never commit them
(generated outputs stay outside git; bundled images are user-approved).

## Restore a missing panel / inspect a crash

Inside the target user's Niri session:

```sh
python3 ~/.config/niri/scripts/panel.py --reload
tail -n 80 ~/.local/state/sweet-dots/waybar.log
```

The supervisor starts Waybar if missing and recovers
exits. Processes bound to another `WAYLAND_DISPLAY`/`NIRI_SOCKET` are
leftovers from a previous TTY login holding `$XDG_RUNTIME_DIR` sockets and
the supervisor lock — they are terminated before startup so the new session
never hangs on a black screen without a panel; same-session duplicates are
reaped after a short grace instead of being waited on forever. Three rapid failures stop recovery; fix the error in the log and run
it again. `--reload` signals only the current session's Waybar. It removes only the current user's duplicate `nm-applet` and
Blueman presentation processes inside Niri, leaving the network/BlueZ
services and the rest of the tray available. Autostart overrides exclude
these two applets from Niri on subsequent logins.

## Custom shell

`quickshell` is optional and is never installed automatically. To use the
new bar, desktop player/metrics, tray and notification center:

```sh
sudo pacman -S --needed quickshell
```

Niri autostart runs `shell-start.sh`: it starts `qs -c sweet-dots` if installed;
on launch failure or if missing it falls back to the existing Waybar, SwayNC
and GTK desktop widgets. Log out/in after installing the package. The shell
reads the existing `settings.json` and `theme.json` and updates on changes,
without changing wallpaper/shortcut preferences. `Mod+N` and the clock toggle
its notification history via `qs -c sweet-dots ipc call notifications toggle`.
Popups (notifications, controls, media) open over windows with `exclusionMode: Ignore`;
they animate in/out unless Settings → Appearance → Interface animations is off. Icons come
from `~/.local/share/sweet-dots/icons.json`. Settings → Display lists the monitor's modes from
`niri msg outputs` and an interface scale (80–200%); Auto leaves Niri's defaults untouched.
The settings window previews the real bar (top strip) and the desktop widgets (Appearance tab)
with the same geometry as `Theme.qml`, drawn by `settings_preview.py`. Notification images that
are deleted temp files (Satty) fall back to the app icon instead of an empty box.
Under `GSETTINGS_BACKEND=keyfile` GTK apps and Firefox take their UI font from the keyfile, not from
`gtk-3.0/settings.ini` (without it they get the schema default `Adwaita Sans 11`, which makes the
Firefox interface look larger than under KDE). Settings → Appearance pins `font-name`,
`document-font-name` and `text-scaling-factor` there, keeping other keys apps stored.
Secret Service (desktop apps, Firefox, `gh`): exactly one owner of `org.freedesktop.secrets`. With a KWallet
(`~/.local/share/kwalletd/kdewallet.kwl`) and `ksecretd` present, Settings → General → Password store
(Auto) masks the user-level `gnome-keyring-daemon.{socket,service}`, installs a D-Bus override for
`ksecretd`, and `secrets-start.sh` feeds PAM's login hash to the waiting `ksecretd` (Plasma does that
through autostart, Niri does not). Result: the Niri and KDE sessions read the same wallet. Choose
GNOME Keyring to undo it; takes effect at the next login.
Files (`Mod+E`) open Dolphin; the session sets `QT_QPA_PLATFORMTHEME=kde` and `XDG_MENU_PREFIX=plasma-`, so KDE/Qt apps
use Breeze with a color scheme generated from the wallpaper (`niri.template.colors`
→ `~/.config/sweet-dots/kde/kdeglobals`, put first in the session's `XDG_CONFIG_DIRS` with immutable `[$i]` groups, which
beat the user's `~/.config/kdeglobals`). It is Niri-only: the KDE session never sees that directory and keeps its own
wallpaper and colors. Takes effect for newly started apps after the next login.
Do not start SwayNC alongside the custom notification server. If debugging
the shell, run `qs -c sweet-dots` from a terminal after stopping SwayNC; a
running Niri session is otherwise kept on the known-good fallback.

Bluetooth/audio left-clicks open one unified GTK layer-shell control center
(volume + brightness sliders with a live percentage and a mute pill, output
selector, Bluetooth expander with a one-minute scan), grouped into rounded
cards. The Niri focus stream, a transparent click-catcher and Escape all
close it. The fallback Waybar clock runs `toggle-notifications.sh`, which closes
the controls and player first, then toggles SwayNC (calendar + MPRIS player + notifications).
Panel restart reaps defunct Waybar so the clock click never sticks.
`show_desktop_player` in settings decides whether the media card also lives
on the wallpaper next to the CPU/MEM/NET/DISK grid. All overlay gaps
follow the panel height and position.
Desktop cards and SwayNC notification panels use wider layouts; disk rates
count whole block devices (not their partitions) and smooth the sparkline.
The shared player prefers high-resolution artwork, cropped into its cover
frame. A seekable timeline needs `mpris:length` from the player; browsers
that do not expose duration show elapsed time and a pulsing playback indicator
instead of a misleading, permanently empty progress bar.

## Screenshot and recording

`Print` / `Shift+Print`: grim freezes the full screen straight into satty
fullscreen (Niri forces it borderless via an `open-fullscreen` window rule).
Crop and annotate in place (arrows, text, shapes, blur); Enter saves to the
timestamped XDG pictures `Screenshots` dir, copies to the clipboard and
exits, Escape cancels instantly.
`Mod+R` toggles gpu-screen-recorder region capture at 60 FPS with system
audio + microphone (`slurp -d` geometry in native `WxH+X+Y`; a bare click
records the full screen); run again to stop via SIGINT. `Mod+Shift+R` opens
the capture-tools menu (region/screen shots, audio/silent region/screen
recordings). The Waybar recording indicator (RTMIN+8) appears only while
recording and stops it on click.

## Repository checks and review

```sh
python3 -m unittest discover -s tests -v
```

Tests use temporary homes. Verify GUI and layer-shell interactions in Niri
before declaring the PR fixed; publish only when requested, and confirm
live behavior before merge.
See `docs/PR-REVIEW.md` for the manual review sequence.
