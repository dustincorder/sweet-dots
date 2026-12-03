# sweet-dots — agent notes

Niri desktop dotfiles. Installs by copying `dotfiles/` over `$HOME`
(`install.sh` only expands `@HOME@`), then renders user choices through
the settings GUI. Read this file first; do not re-explore the tree.

## Map (all paths relative to repo root)

- `install.sh` — portable-`sh` pipe/standalone bootstrap (fresh main in a temp copy,
  terminal prompts; no Bash dependency in the installer itself) + missing-package reporter
  (copyable pacman/AUR commands only, never installs them) + GitHub update check +
  overwrite consent + backup + `--setup` render; preserves panel preferences, seeds bundled
  wallpapers and portrait sprites. Only does `@HOME@` substitution. Never add other placeholders here.
- `dotfiles/.config/niri/config.kdl.tmpl` — entry point, includes
  `common.kdl`, adds polkit agent + hypridle + `Mod+L` lock.
- `dotfiles/.config/niri/common.kdl.tmpl` — env, input (us,ru layouts),
  `@WORKSPACE_*@` slots, blur, autostart (awww, wallpaper apply,
  `shell-start.sh`, cliphist RAM watcher with login wipe).
- `dotfiles/.config/quickshell/sweet-dots/` — modular Quickshell desktop:
  `Theme.qml` + `ChromeBox.qml` (skin tokens: corner style, animation timings, concentric bar
  geometry, bevel/gradient chrome ready for classic OS styling), `Icon.qml` (own stroke icons,
  tinted per palette), `BarChip.qml` + `BarGroup.qml` (every bar module is the same chip; cpu+mem
  and network+bluetooth+audio join into segmented capsules), `CardHeader.qml`, `PlayerCard.qml`,
  `DesktopWidgets.qml`, `ControlCenter.qml` (+ `LevelSlider`/`RoundBtn`/`TileToggle`),
  `NotificationCard.qml`, `PopupPanel.qml` (animated overlay: `exclusionMode: Ignore`, so popups
  never push windows or double-offset below the bar) and `shell.qml` (Niri IPC + calendar/notifications).
  Icons are one source of truth: `dotfiles/.local/share/sweet-dots/icons.json` (SVG bodies,
  `currentColor`, single quotes), used by QML (`Theme.iconUri`) and GTK (`desktop_ui.icon`).
  Never use Nerd Font/Material glyphs for UI chrome. `settings_preview.py` redraws the bar and
  desktop widgets in Cairo with Theme.qml's geometry: change both together.
  Reads existing settings/theme JSON; `shell-data.py` streams hardware metrics.
  `shell-start.sh` falls back to Waybar/SwayNC/GTK widgets if `qs` is missing
  or exits. Never start both notification servers simultaneously.
  Settings (GUI tabs General / Appearance / Display / Dock / Shortcuts) add `animations`,
  `corner_style`, `widget_width`, `toast_seconds`, `desktop_metrics`, and `display_output`/
  `display_mode`/`display_scale`, `secret_service` (one Secret Service owner: KWallet shared with KDE, or gnome-keyring; masks the other's
  user units, see `secrets-start.sh`), `ui_font`/`text_scale` (patched into the GSettings keyfile so GTK/Firefox
  use the same font as under KDE); the latter render an `output` block into `common.kdl`
  (`@OUTPUT_BLOCKS@`, empty when everything is Auto) and apply through `load-config-file`.
- `dotfiles/.config/niri/niri.template.colors.tmpl` — Matugen → KDE color scheme for Qt/KDE apps in Niri only
  (rendered to `~/.config/sweet-dots/kde/kdeglobals`, reached via the session's `XDG_CONFIG_DIRS`, groups are `[$i]`
  immutable; `KDE_COLOR_SCHEME_PATH` does nothing; never write the shared `~/.config/kdeglobals`).
- `dotfiles/.config/niri/bindings.kdl.tmpl` — all keybindings,
  `@WORKSPACE_BINDS@` + `@CUSTOM_BINDS@` slots.
- `dotfiles/.config/niri/visuals*.kdl.tmpl` — layout, focus ring,
  window rules, animations. `visuals.template.kdl.tmpl` uses
  matugen `{{colors...}}`; `visuals.kdl.tmpl` is its last rendered output.
  Same pattern for waybar `style*.css.tmpl`, rofi `niri*.rasi.tmpl`,
  kitty `*template.conf.tmpl`, alacritty `matugen-colors.template.toml.tmpl`.
- `dotfiles/.config/niri/scripts/settings.py.tmpl` — THE renderer + GTK GUI.
  Reads templates from `$HOME/.local/share/sweet-dots/templates/`
  (populated by `install.sh`, note the renamed files), writes deployed
  configs + `$HOME/.config/sweet-dots/settings.json`. See
  `docs/TEMPLATING.md`. Never hand-edit its outputs; change the template
  or `settings.py`, then re-render.
- `dotfiles/.config/niri/scripts/` — `wallpaper.py` (rofi picker + matugen
  + fastfetch portrait + reload; `--reapply-current` reloads the live panel,
  unlike startup `--apply-current`), `i18n.py` + `clock.py` + `media-status.py`
  (waybar JSON providers), `capture.sh` (grim fullscreen freeze into satty
  in-place annotate), `record-toggle.sh` (gpu-screen-recorder 60 FPS
  toggle), `clipboard-menu.sh`
  (cliphist + rofi), `toggle-notifications.sh` (swaync panel),
  `prepare-wallpapers.sh` / `prepare-fastfetch-logo.py` (optional local
  pack builders: wallpapers need user-supplied sources; portraits use bundled
  sprites by default — never commit generated outputs).
- `dotfiles/.config/niri/scripts/{desktop_ui,settings_gui,applets}.py.tmpl` —
  shared GTK3 styling, settings editor and the unified control-center
  overlay (volume + brightness sliders with live percentage and mute,
  audio output selector, Bluetooth toggle with device expander + timed scan,
  mic mute; grouped into cards; opened from any Bluetooth/volume panel button;
  closes via Niri focus stream + click-catcher + Escape).
  `player_common.py.tmpl` — shared media card (center-cropped high-resolution
  cover art, smooth title ticker, interpolated seekable timeline when MPRIS
  supplies a duration, pulsing live indicator otherwise, round accent
  controls); used by `media-overlay.py.tmpl` (panel player popup) and,
  when `show_desktop_player` is on, by `desktop-widgets.py.tmpl` (bottom-layer
  player + CPU/MEM/NET/DISK grid; disk counts whole drives only and smooths rates).
  Overlay and desktop cards are glass: surface mixed with the wallpaper accent,
  accent-tinted borders, 22px radius, blur via niri `layer-rule`s in `visuals*.kdl.tmpl`;
  the bar tints itself with `primary` through `style.template.css.tmpl`. Icons everywhere
  are Material Design Icons from Nerd Font (no emoji/Unicode symbols).
  `theme.json.tmpl` is Matugen's palette source; its output is
  `$HOME/.config/sweet-dots/theme.json`.
- `dotfiles/.config/niri/scripts/panel.py.tmpl` — one supervised Waybar per user,
  bounded crash recovery and `$XDG_STATE_HOME/sweet-dots/waybar.log`.
  Reaps stale Waybar/supervisor processes from dead TTY sessions (foreign
  `WAYLAND_DISPLAY`/`NIRI_SOCKET`) before taking the runtime lock.
  Stops duplicate presentation applets in Niri only; autostart overrides under
  `dotfiles/.config/autostart/` exclude Niri without disabling other desktops.
- `dotfiles/.config/niri/scripts/workspace-status.py.tmpl` — Niri IPC
  workspace state for the panel pill.
- `tests/test_desktop.py` — isolated renderer, reload, capture and theme regression checks.
- `dotfiles/.config/waybar/niri/` — panel config template + styles.
- `dotfiles/.config/niri/swaync/` — calendar + notifications + media.
- `dotfiles/.config/matugen/config.toml.tmpl` — wallpaper → palette wiring.
- `dotfiles/.config/{kitty,alacritty,fastfetch,wlogout}/` — terminal colors,
  portrait logo, power menu (`layout.tmpl` localized by settings,
  `style.css.tmpl` rendered from the matugen palette + screen width;
  monochrome icons). `hyprlock.template.conf.tmpl` (matugen →
  `hyprlock.conf`; time + input-field only) / `hypridle.conf.tmpl` —
  lock + 30-min idle lock, no suspend.
- `dotfiles/.config/xdg-desktop-portal/portals.conf` — desktop Settings
  answers come from the GNOME backend (reads the dark gsettings theme);
  everything else stays on KDE. Without this the portal reports
  `prefer-light` from the KDE `SweetPool` scheme and Firefox/Qt apps go
  light despite the dark GTK theme.
- `dotfiles/.zshrc`, `dotfiles/.oh-my-zsh/custom/themes/` — prompt.
- `wallpapers/` — bundled Sweet Pool set (`*.jpg`) + `assets/fastfetch-logos/`
  character sprites for the fastfetch portrait. Generated thumbnails
  (`*-thumb.png`), `current.jpg` symlinks and portraits stay on the machine
  under `$HOME/.local/share/niri/wallpapers/`.

## Rules

1. **No local details in the repo.** No usernames, `$HOME` expansions,
   hostnames, absolute source-media paths, resolutions, tokens, or remote
   usernames. Use `$HOME`, `@HOME@`, `~` placeholders. Generated artifacts
   (thumbnails, portraits, backups, `current.jpg` symlinks) stay outside git.
   Bundled `wallpapers/*.jpg` + `assets/fastfetch-logos/*.png` are the
   explicit exception (user-approved).
2. **Two template layers — don't mix them.** `@VAR@` = expanded by
   `settings.py` at render time. `{{colors...}}` = expanded by matugen at
   wallpaper time. Details: `docs/TEMPLATING.md`.
3. **Generated files are outputs.** `style.css` (not `style.template.css`),
   `visuals.kdl` (not `visuals.template.kdl`), `niri.rasi`, `niri.conf`,
   `matugen-colors.*` — regenerate, don't hand-tweak. Exception: quick
   live check, then port the fix back to the template.
4. **Keep `{ru,en}` pairs together.** Every user-visible string exists in
   `settings.py` `TEXT`, `i18n.py` `TEXT`/`WALLPAPERS`, and rofi/wlogout/
   fastfetch `@UI_@`/`@FF_@` slots. Adding a string in one language only
   is a bug.
5. **Validate before finishing:** `niri validate` (or
   `niri msg action load-config-file`), `python3 -m py_compile` on touched
   scripts, `git diff --check`. Waybar/SwayNC reload commands are in
   `docs/WORKFLOWS.md`.
6. **Update the map when behavior changes.** If you add a template,
   placeholder, widget, script, or workflow, update `AGENTS.md`,
   the relevant `docs/*.md`, and `skills/*.md` in the SAME change.
   Stale docs are treated as a defect.
7. **If launched as root, scope down.** Every user-level command
   (`install.sh`, `settings.py`, `systemctl --user`, `gh`, matugen,
   session checks) runs via `runuser -u <target-user> -- env
   HOME=<target-home> ...` with the target user's `XDG_RUNTIME_DIR`.
   Verify ownership afterwards. Never write root-owned files into a
   user home, never hardcode the actual user/home — placeholders only
   (rule 1).

## Skills

`skills/*/SKILL.md` — trigger-indexed how-tos. Check the index below
before improvising:

- `skills/apply-settings/` — change panel/widgets/shortcuts/language.
- `skills/wallpaper-theming/` — picker, matugen, fastfetch portrait.
- `skills/capture-clipboard/` — screenshots, recording, clipboard history.

## Panel order + shortcuts

Default panel: exactly the configured 2/3/4 named workspace buttons left,
rendered as `group/workspaces` with custom modules (released Waybar support). Clock centered
with the recording indicator next to it (click → notification center),
then tray + keyboard layout, network + Bluetooth
+ volume as one joined pill, then power on the right. Bluetooth/volume clicks open one unified GTK layer-shell control center;
right-clicks open native editors (audio: mute; middle-click: mixer). Clipboard is keyboard-only
(`Mod+V`, no panel button); settings open on `Mod+Shift+S`.

## First steps for a task

1. Read the matching `docs/*.md` + skill (15 lines each, not the tree).
2. Edit templates / `settings.py`, never deployed outputs.
3. Render + validate (see `docs/WORKFLOWS.md`), check `git diff --check`.
4. Update `AGENTS.md`/`docs`/`skills` if behavior changed.
