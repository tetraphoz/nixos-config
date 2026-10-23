# Hyprland session

This is the optional Wayland session for the P52. XMonad/Xmobar remains the
Ly default; the shared Home Manager profile installs both environments. The
Hyprland setup is focused on the same keyboard-driven workflow, with native
Wayland support for WiVRn/WayVR. It uses Hyprland's Dwindle layout so new
tiled windows split the available workspace instead of following a
master/stack layout by default. Per-workspace runtime layout selection is
available without changing that default (see below). `Super+Return` launches Kitty with
`-o remember_window_size=no` so it does not restore a cached maximized state.
Kitty's `--start-as=normal` alone does not disable that restoration. This
launch override leaves the shared Kitty configuration used by XMonad unchanged.

## Configuration map

| File | Purpose |
| --- | --- |
| `hyprland.conf` | Main compositor settings, startup commands, window behavior, and keybindings. |
| `pyprland.toml` | IPC-based dropdown terminal/music scratchpads and the expose overview. |
| `hyprsunset.conf` | Evening color-temperature schedule. |
| `random-wallpaper` | Select a wallpaper from `/media/img/wallpapers`, set it through Hyprpaper IPC, and refresh the shared Pywal palette. |
| `screenshot` | Region screenshots and OCR-to-clipboard. |
| `workspace` | Search, create, and move to project-named workspaces with Wofi. |
| `layout` | Pick a runtime native layout for the captured regular workspace only. |
| `keybinds` | Read-only Wofi search of Hyprland's live bindings, including all submaps. |
| `tests/test_desktop.py` | Mocked helper regressions and config binding-collision checks. |
| `virtual-output` | Lists, creates, configures, and removes runtime headless outputs for XR screens (hyprlang and Lua safe mode). |
| `steam90` | Starts/stops/inspects the separate 90 Hz Sunshine host; validates its display and launches Steam in an independent service. |
| `window-picker` | Wofi window selector; `bring` moves the selection to the current workspace. |
| `toggle-border` | Toggle the compositor border width. |

Home Manager includes `hyprland.conf` with its session integration, imports
the display environment, and starts `hyprland-session.target`. It also manages
packages and Hyprpaper/Hypridle/Hyprlock configs in `home/hyprland.nix`, and
links the Pyprland and Hyprsunset configs from this directory. Waybar's config is in `dotfiles/waybar/`; the
shared palette is generated at `~/.cache/wal/` by Pywal.

## Components

- **Waybar** is the bottom status bar. Its modules include workspaces, active
  window, clock, MPRIS, brightness, CPU/memory/temperature, network, audio,
  battery, and tray. A systemd user service starts it after PipeWire PulseAudio
  and restarts it after crashes. It stops when the Hyprland session ends.
- **Wofi** is the Hyprland app launcher. Its `../wofi` config matches Rofi's
  font, dimensions, spacing, and pywal-selected colors; both follow the same
  wallpaper-generated palette.
- **Pyprland** uses Hyprland IPC (not a version-coupled native plugin ABI) for
  the dropdown `kitty` terminal and `ncmpcpp` window, plus the expose overview.
  Its daemon is started with the session; its config lives at
  `~/.config/pypr/config.toml`.
- **Hyprpaper** changes wallpapers. `hypr-random-wallpaper` also regenerates
  Pywal colors so Kitty, Rofi, Dunst, and Waybar share the current palette.
- **Hypridle/Hyprlock** lock after five minutes idle and turn off displays
  after eight minutes. Display wake resumes DPMS.
- **Hyprsunset** switches to 4800 K at 20:30 local time and returns to neutral
  at 07:30. These are fixed local-time profiles, not astronomical sunset times.
- **SwayOSD** provides feedback for hardware volume, mic-mute, and brightness
  keys. **Hyprpicker** copies a selected color to the clipboard.
- **Polkit** uses the shared Home Manager launcher `~/.local/bin/polkit-agent`;
  XMonad and Hyprland both start the same agent.

## Monitors and persistence

The main config sources `~/.config/hypr/monitors.conf`, which is mutable user
state managed by `nwg-displays`. Explicit mode/position choices belong there;
the main config also supplies a generic preferred-mode/automatic-placement
fallback for any output not listed, including headless XR outputs. This lets
the laptop run with only `eDP-1`, dock to a projector or `DP-3`, or add several
virtual outputs without workspace rules tied to specific connector names.

Hyprland workspace IDs are global and unique. Project workspaces use readable
names instead of requiring you to remember those IDs. `Super+N` opens a
searchable Wofi picker listing workspaces across all outputs; choose an existing
project or create one. `Super+Ctrl+N` uses the picker too, moving the active
window to the chosen project. New names must start with a letter or underscore
and may contain letters, digits, dots, underscores, and hyphens. Waybar shows
workspace names on its own output.
`Super+1` through `Super+9`, and `Super+0` for the tenth, select the corresponding
existing workspace on the focused output. These are local ordinals, not fixed
workspace IDs or names, so their targets can shift as workspaces come and go.
Three-finger horizontal touchpad swipes also cycle workspaces on the focused
output. `Super+Left/Right` does the same with the keyboard, and
`Super+Shift+Left/Right` moves the active window between its local workspaces.
Empty inactive workspaces are not pinned forever, keeping the list tidy after
projects are closed. Use `Super+W` / `Super+Shift+W` to cycle output focus,
`Super+Ctrl+W` to move the active window to the next output, or `Super+Alt` plus
a direction for spatial focus/move actions. These bindings work with any
number and arrangement of physical or headless outputs.

## Quest 3, WiVRn, WayVR, and virtual outputs

[WayVR](https://github.com/wayvr-org/wayvr) is the VR overlay/screen-capture
application; it does not create Hyprland outputs. Hyprland 0.55.4 supports
creating runtime headless outputs.
Use these Home Manager commands while logged into Hyprland:

```sh
hypr-virtual-output list
hypr-virtual-output add VR-1 1920x1080@60 1
hypr-virtual-output add VR-2 2560x1440@60 1
hypr-virtual-output remove VR-2
```

`add` creates a headless output, applies the selected mode/scale, and places it
automatically. It defaults to 1920×1080@60 at scale 1. Output names must start
with `VR-`; this protects physical connector names from accidental removal.
These outputs are runtime-only: recreate the ones needed for a session rather
than autostarting unused displays. Removing an output with occupied workspaces
moves those windows to the remaining outputs; the helper warns and requires
confirmation, but move important windows first if you want to control placement.
Start or restart WayVR after creating them,
then grant screen-capture access to the intended screens in the order requested
by the [WayVR first-start guide](https://github.com/wayvr-org/wayvr#first-start).
If a screen was selected incorrectly, WayVR documents clearing its PipeWire
tokens and restarting the software. Test one virtual output first; more/larger
outputs increase rendering and capture load. The Quest 3/WayVR capture and
re-selection behavior still needs live validation on this host.

The laptop's physical modes remain user-editable in `monitors.conf` (for
example, docked `DP-3` at 2560×1440@60). New physical outputs and runtime
headless outputs use the generic fallback unless explicitly configured.

## Steam over Moonlight at 90 Hz

The opt-in `sunshine-steam90` user service creates `VR-STEAM-90` without
changing physical modes. Its separate pairing, custom ports, client settings,
and capture-crash precautions are documented in
[the operations guide](../../docs/operations.md#p52-steam-90-hz-experimental).
It uses NVIDIA H.264 encoding and requires a 1080p/90 FPS client request.
This is one virtual monitor, not multiple independent Moonlight screens.
Use `hypr-steam90 start`, `hypr-steam90 status`, and `hypr-steam90 stop` after
applying Home Manager. Steam runs outside Sunshine's service group and survives
stopping the streaming host. The removal helper blocks deletion of
`VR-STEAM-90` while that host is active or its state cannot be checked.
The original DP-4/eDP-1 Sunshine host is unchanged. Helper regression tests
run automatically through `nix flake check` with mocked desktop commands.

## Keybindings

`$mainMod` is Super. This table lists the session-specific and most-used
bindings; the config is authoritative.

| Binding                                   | Action                                                                            |
|-------------------------------------------|-----------------------------------------------------------------------------------|
| Super+Return / Super+D                    | Kitty / Wofi app launcher                                                         |
| Super+Q / Super+Shift+Q                   | Reload Hyprland / restart Waybar                                                   |
| Super+Shift+C                             | Close active window                                                               |
| Super+J/K / Super+comma/period            | Focus down/up / left/right                                                        |
| Super+H/L                                 | Resize the focused tiled window                                                   |
| Super+R                                   | Enter repeatable resize mode: H/J/K/L or arrows; Escape/Return exits               |
| Super+Escape                              | Reset any submap (including resize and music)                                     |
| Super+Space                               | Toggle the focused window's Dwindle split orientation (preserved on resize)       |
| Super+Ctrl+Space                          | Pick Dwindle, Master, or Scrolling for this workspace (runtime only)              |
| Super+F1                                  | Search all current keybindings; help only, never runs a selection                  |
| Super+Ctrl+G / Super+Alt+G               | Toggle a native tab group / toggle the focused group's lock                      |
| Super+Ctrl+[ / Super+Ctrl+]               | Previous / next tab in the focused group                                          |
| Super+Ctrl+comma/period                  | Move the active window into an existing group to its left/right                   |
| Super+Ctrl+Shift+G                       | Move the active window out of its group                                           |
| Super+Shift+J/K                           | Swap window down/up                                                               |
| Super+1…9,0                                | Switch to the Nth existing workspace on the focused output                        |
| Three-finger horizontal swipe             | Cycle workspaces on the focused output                                            |
| Super+N / Super+Ctrl+N                    | Pick or create a project workspace / move the active window to one                |
| Super+Left/Right / Super+Shift+Left/Right | Cycle workspaces on this output / move window to previous or next local workspace |
| Super+W / Super+Shift+W                   | Focus next / previous output in Hyprland's output order                           |
| Super+Ctrl+W / Super+Ctrl+Shift+W         | Move active window to next / previous output and follow it                        |
| Super+Alt+Arrow / Super+Alt+Shift+Arrow   | Focus / move window to the output in that direction                               |
| Super+B                                   | Toggle Waybar visibility                                                          |
| Super+A or Super+G                        | Open window picker; Super+Shift+G brings it to this workspace                     |
| Super+Backspace                           | Toggle terminal scratchpad                                                        |
| Super+Shift+Y                             | Toggle ncmpcpp scratchpad                                                         |
| Super+Tab                                 | Toggle Pyprland expose overview                                                   |
| Super+Shift+L                             | Lock screen                                                                       |
| Super+Alt+C                               | Pick a color and copy it                                                          |
| Print / Ctrl+Print                        | Save a selected region / OCR it to the clipboard                                  |
| Super+Shift+U                             | Change wallpaper and Pywal palette                                                |
| XF86Audio* / XF86MonBrightness*           | SwayOSD volume/mute/brightness controls                                           |

`Super+Y` opens the existing media-control submap: press Y to play/pause, P
for previous, or N for next. Escape leaves the submap. `Super+Escape` is the
universal recovery chord. In resize mode, hold an unmodified H/J/K/L or arrow
key to repeat 50-pixel horizontal/vertical size adjustments. Existing
`Super+H/L` resizing and `Super+Left/Right` workspace navigation are unchanged.

Native groups are explicit tab containers, not a separate workspace layout.
Create/dissolve one with **Super+Ctrl+G**, cycle its tabs with
Super+Ctrl+brackets, and lock/unlock it with Super+Alt+G. Plain Ctrl+G and
Ctrl+brackets remain available to Emacs and other applications. An unlocked
focused group accepts new windows; lock it to stop that automatic insertion.
The optional Super+Ctrl+comma/period bindings insert a window into a neighboring
existing group (subject to group locks); Super+Ctrl+Shift+G removes a window.

### Runtime workspace layouts and searchable help

`Super+Ctrl+Space` (`hypr-layout`) offers the native `dwindle`, `master`, and
`scrolling` layouts. It captures the focused regular workspace **before**
opening Wofi, and applies a validated `workspace = <selector>, layout:<name>`
rule only to that workspace. It refuses special workspaces, including a
visible scratchpad over a regular workspace, and cancels with an error if
the selected workspace changes ID/name or a special overlay opens during the
picker. Escape or an empty selection is a no-op. Arbitrary typed layouts and
unsafe workspace names are rejected; existing project-name conventions work.
Errors go to stderr (run `hypr-layout` in a terminal to diagnose them).

This does not switch the global layout, move windows between workspaces, or
change monitor settings. It requires this profile's legacy **hyprlang** parser;
Lua/safe-mode IPC errors are reported, not worked around. The rule is runtime
only: a config reload or session restart removes it. Choose `dwindle` again to
restore the default layout for that workspace. The rule follows the workspace
selector, so recreating that name/number before a reload can reuse the choice.
Changing layouts rearranges windows and need not restore the old split tree
when switching back. `Super+Space` remains Dwindle's `togglesplit`; it is not a
universal layout command. Resize/group behavior depends on the selected native
layout. No native plugins, scrolling-specific navigation, or persistent layout
preferences are added.

`Super+F1` (`hypr-keybinds`) searches `hyprctl binds -j`, including default,
resize, music, and universal bindings. Rows show modifier names, keys,
dispatchers/arguments, and descriptions when present. Wofi markup and images
are disabled; pressing Return **only closes help**, and typed text is never
executed. It reflects the loaded compositor config, not unapplied source edits.

Legacy syntax was checked against the [0.54 workspace rules](https://wiki.hypr.land/0.54.0/Configuring/Workspace-Rules/),
[bindings](https://wiki.hypr.land/0.54.0/Configuring/Binds/), and
[dispatchers](https://wiki.hypr.land/0.54.0/Configuring/Dispatchers/), plus
Hyprland 0.55.4's legacy workspace-rule parser and IPC layout-update path.
Actual graphical behavior still needs live-session validation after activation.

## Validation and troubleshooting

From `/etc/nixos`, these helper checks do not contact a real compositor or
open a launcher (the Python tests replace both `hyprctl` and Wofi):

```sh
bash -n dotfiles/hypr/layout && bash -n dotfiles/hypr/keybinds
shellcheck dotfiles/hypr/layout dotfiles/hypr/keybinds
python3 dotfiles/hypr/tests/test_desktop.py -v
```

They cover malformed IPC, cancellation, special overlays, injection rejection,
workspace scoping, generated help, and binding collisions across submaps.
They require Bash, jq, and Python 3; ShellCheck is used separately for linting.

Additional configuration validation:

```sh
Hyprland --verify-config --config dotfiles/hypr/hyprland.conf
nix run nixpkgs#pyprland -- validate
nix eval --raw .#nixosConfigurations.p52.config.system.build.toplevel.drvPath
```

The Pyprland validator reads `~/.config/pypr/config.toml`; after applying the
Home Manager generation, run it directly. To validate the checked-in TOML
without activating it, copy it under a temporary `$XDG_CONFIG_HOME/pypr/config.toml`
and run `pypr validate` with that environment.

For live-session diagnostics:

```sh
hyprctl configerrors
hyprctl monitors -j | jq
hyprctl workspaces -j | jq
hyprctl clients -j | jq
journalctl --user -b | rg -i 'hypr|pypr|waybar|hyprpaper|hypridle|swayosd'
```

`monitors.conf` is mutable user state and should be checked separately when
monitor detection or scaling is wrong. If Hyprland does not start, choose the
XMonad session from Ly; it remains the default recovery desktop.
