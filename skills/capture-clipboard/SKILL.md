# Skill: capture-clipboard

Triggers: screenshot, screen recording, clipboard history, annotation,
satty, gpu-screen-recorder, cliphist.

## Screenshot (`scripts/capture.sh`)

`grim -` freezes the full screen straight into `satty --fullscreen`
(Niri `open-fullscreen` rule keeps it borderless, `--no-window-decoration`
removes the title bar). Region selection is the initial crop tool;
arrows/text/blur draw directly on the frozen canvas. Enter runs
`save-to-clipboard,save-to-file,exit` into the XDG pictures `Screenshots`
dir, Escape runs `exit` with no output.


## Recording (`scripts/record-toggle.sh [audio|silent] [region|full]`)

Toggle by design: run again to stop. PID + target file in
`$XDG_RUNTIME_DIR/niri-gpu-recorder.pid`, log next to it, output in the
XDG videos `Recordings` dir. Backend is `gpu-screen-recorder` at 60 FPS:
`-w region -region` takes `slurp -d` geometry in native `WxH+X+Y`
(a bare click falls back to `-w screen`), audio mode passes
`-a "default_output|default_input"` for system sound + microphone while
silent mode records video only. The Waybar `custom/recording` indicator appears
only while the PID is alive and stops recording on click. Stop sends
SIGINT, waits for MP4 finalization and validates it with `ffprobe` before notifying success.

## Clipboard (`scripts/clipboard-menu.sh`, `Mod+V`)

Chain: niri-spawned `wl-paste --watch cliphist -db-path $XDG_RUNTIME_DIR/cliphist/db -max-items 50 store`
(RAM, wiped at every login) → `cliphist list` → rofi dmenu (themed `niri.rasi`, explicit accept/cancel keys, wipe row first) →
`cliphist decode | wl-copy`. Image rows get cached PNG thumbnails for
Rofi's icon preview; selecting one copies the original bytes back with
the `image/png` MIME type. Empty history notifies instead of opening an
empty menu. Clipboard is keyboard-only on `Mod+V` (no panel button).

## Test inside the session

All three need the compositor session (Wayland socket, same user,
`xdg-user-dir` of that user). Failures outside the session
(`Aborted`, clipboard unavailable, `DISPLAY` complaints) are
environmental — re-test under Niri before changing code.
