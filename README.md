# niri-bar

A [quickshell](https://quickshell.org) status bar for [niri](https://github.com/YaLTeR/niri)
+ notification daemon
+ application launcher 
+ clipboard history picker. 

![the bar](screenshot.png)

**This is a personal config, published for me.** It has no settings
file and no abstraction layer between the QML and one particular machine. It
expects niri, PipeWire, mpd, Kitty, zsh and a handful of CLI tools, and it was
written against quickshell 0.3.2 on Arch. Reading it and lifting the parts you
want is the intended use. Running it as-is will mean editing font names and
the palette source.

Tested on: quickshell 0.3.2, qml-niri 0.2.0, niri 26.04, Arch Linux.

## Requirements

Run time:

| Need | For |
| --- | --- |
| quickshell >= 0.3.2 | everything, and the `qs` IPC client |
| qml-niri | `import Niri` in `shell.qml`, workspace events and window titles |
| qt6-declarative, qt6-5compat | QML runtime, `Qt5Compat.GraphicalEffects` (Shimmer) |
| JetBrainsMono Nerd Font, IosevkaTermSlab Nerd Font | bar and launcher text, icons |
| kitty | the floating terminal the wifi/audio/updates footers open in |
| zsh | those footers run `zsh -i` so they pick up the shell theme |
| cliphist + wl-clipboard | clipboard picker |
| playerctl | now playing, media controls (MPRIS) |
| mpd + mpc | synced `.lrc` lyrics in the music popup |
| cava | the two visualisers |
| pipewire + wireplumber (`wpctl`) | volume, mute, sink picker |
| NetworkManager (`nmcli`, `nmtui`), `iw` | wifi name and live signal, network UI |
| bluetuith | bluetooth from the audio popup |
| checkupdates (pacman-contrib), yay | update count and the update popup |
| `/sys/class/backlight` (read by `sysstats.sh`) | backlight widget |

Build time only: `qt6-shadertools`, for `qsb`. Qt 6 cannot compile GLSL at run
time, so `shaders/cloud.frag` is shipped pre-baked as `cloud.frag.qsb`.

## Install

1. Clone or copy this directory to `~/.config/quickshell/niri-bar`.
2. Start it at login, in niri's `config.kdl`:

   ```kdl
   spawn-at-startup "quickshell" "-c" "niri-bar"
   ```

3. Bind what you want. `qs ipc` addresses the running instance:

   ```kdl
   Mod+B { spawn "qs" "-c" "niri-bar" "ipc" "call" "bar" "toggle"; }
   Mod+D { spawn "qs" "-c" "niri-bar" "ipc" "call" "launcher" "toggle"; }
   Mod+Shift+V { spawn "qs" "-c" "niri-bar" "ipc" "call" "launcher" "clipboard"; }
   Mod+Shift+D { spawn "qs" "-c" "niri-bar" "ipc" "call" "launcher" "cycleScene"; }
   ```

   `cycleScene` switches the launcher banner between clouds and rain; the
   choice is remembered in `~/.local/state/qs-launcher-scene`.

   `Mod+B` collapses every bar to 0 height and hands the strip back to the
   tiling layout; the choice persists in `~/.local/state/qs-bar-hidden`, and
   `qs -c niri-bar ipc call bar reveal` always brings it back. Hiding also
   dismisses any open hover popup.

4. Make sure nothing else owns `org.freedesktop.Notifications`. The daemon
   registers that name at startup, so dunst (or mako) has to be stopped.

If quickshell is already running, edits reload on save; watch the log with
`qs log -c niri-bar`.

## Palette

`BarColors` reads `scripts/bar-colors.json` and every module binds to it, so
one file recolours the whole bar. That file is generated externally: a
wallpaper script writes it on every wallpaper change and also writes
`scripts/cava-bar.color` for the visualisers.

Those scripts are not in this repo, and the shipped JSON is just the palette of
whatever wallpaper was set last. If you do not have a generator, edit
`scripts/bar-colors.json` by hand; the keys are `background`, `surface`,
`text`, `subtext`, `accent` and friends, and the `BarColors` defaults are
Catppuccin Mocha so the bar still starts with no file at all.

## Layout

```
shell.qml                  one ShellRoot: singletons, per-screen windows, IPC routing
modules/bar/               every widget, popup and window
modules/bar/qmldir         9 singleton registrations
modules/bar/shaders/       cloud.frag (+ the baked .qsb that Qt actually loads)
scripts/sysstats.sh        one poll: cpu, mem, swap, temp, backlight
scripts/cava-bar.conf      cava config, raw output for the bar
scripts/bake-cloud.sh      re-bake the shader and restart quickshell
```

Each window is a `Variants` block over `Quickshell.screens`, because a nested
`PanelWindow` never maps on niri. Only one `IpcHandler` may own a target, so
`shell.qml` holds the single `launcher` handler and routes each call to the
instance whose screen holds the focused workspace. The `bar` handler sits
there too and drives the shared `BarState` singleton directly.

## License

MIT, see [LICENSE](LICENSE).
