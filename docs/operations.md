# Operating this system

Run commands from the repository root (`/etc/nixos` on the configured host).

## Validate and apply changes

```sh
nix fmt
nix flake check
nix build .#nixosConfigurations.p52.config.system.build.toplevel --dry-run
sudo nixos-rebuild test --flake .#p52
sudo nixos-rebuild switch --flake .#p52
```

`test` activates the configuration for the current boot without making it the
new boot default. After confirming it works, use `switch` to make it the
current system generation. The `ns` and `nst` Zsh aliases run the switch and
test commands respectively.

Home Manager is integrated with this NixOS flake, so `nixos-rebuild` applies
the system and user configurations together; no separate Home Manager command
is needed. The flake also exposes a standalone `tetra` output for independent
deployments:

```sh
nix run github:nix-community/home-manager/release-26.05 -- switch --flake .#tetra
```

Both configurations include the XMonad and Hyprland modules. NixOS controls
which sessions Ly offers by enabling their system modules; XMonad and Hyprland
are enabled on this host.

## Desktop sessions

XMonad is the default Ly session. Select **Hyprland** in Ly for the optional
Wayland desktop and the WiVRn/WayVR path. Its user
configuration is managed alongside the XMonad config by Home Manager. Use
`nwg-displays` to arrange physical monitors and select modes; it saves settings
to `~/.config/hypr/monitors.conf`. Hyprland has a generic preferred-mode
fallback, and workspace rules are not tied to connector names, so the same
session works on the laptop panel alone, with the dock/projector, or with
runtime headless outputs. Hyprland workspace IDs remain globally unique, but
project workspaces have readable names. `Super+N` opens a searchable picker
across outputs to switch projects or create one; `Super+Ctrl+N` moves the active
window to the selected project. Waybar shows named workspaces on each output.
`Super+Left/Right` cycles workspaces on the focused output, while
`Super+Shift+Left/Right` moves the active window between local workspaces.
`Super+W` / `Super+Shift+W`
cycles output focus; Super+Ctrl+W moves the active window to the next output, with
spatial `Super+Alt+Arrow` alternatives. Waybar is positioned at the bottom
and runs as a user service ordered after PipeWire PulseAudio; systemd restarts
it after a crash and stops it with the Hyprland session. Home Manager imports
the display environment before starting graphical services such as Emacs. Hyprland uses Dwindle tiling, so new tiled windows split the
workspace; `Super+Space` changes the focused split orientation (now preserved),
and `Super+H/L` resizes the focused tiled window. `Super+Ctrl+Space` opens a
per-workspace native layout picker; `Super+R` enters repeatable H/J/K/L or arrow
resize mode (Escape/Return exits). `Super+Escape` resets any submap.
`Super+comma/period` focuses left/right windows without changing workspace
navigation. `Super+Ctrl+G` toggles a native tab group, `Super+Ctrl+brackets`
cycles tabs, and `Super+Alt+G` locks the group. `Super+F1` searches the loaded
shortcuts without executing them. See the [Hyprland guide](../dotfiles/hypr/README.md)
for insertion/removal shortcuts and runtime-layout limitations. The Hyprland profile mirrors the main XMonad
shortcuts: `Super+Q` reloads Hyprland, `Super+Shift+Q` restarts Waybar, and
`Super+Shift+C` closes a window.
`Super+Backspace` toggles the terminal scratchpad, `Super+Shift+Y` toggles the
ncmpcpp scratchpad, and `Super+Tab` opens Pyprland's expose overview.
`Super+Alt+C` picks a color
with hyprpicker; Print saves a region screenshot and Ctrl+Print copies OCR text.
Hyprsunset applies its configured warm-color profile after 20:30 local time
and restores neutral color at 07:30. Hardware volume, mic-mute, and brightness
keys use SwayOSD to show their changes. Graphical authentication prompts use
the shared Polkit agent in either session.

### Quest 3 virtual outputs

Breezy Desktop is designed for KDE Plasma/GNOME and supported XR glasses; its
maintainer has said Quest 3 is not currently supported. The Quest setup uses
WiVRn with WayVR instead. WayVR captures desktop screens for VR but does not
create Hyprland outputs. Create headless outputs before starting/restarting
WayVR, then select the desired screens in the portal:

```sh
hypr-virtual-output list
hypr-virtual-output add VR-1 1920x1080@60 1
hypr-virtual-output add VR-2 2560x1440@60 1
hypr-virtual-output remove VR-2
```

The helper manages only runtime `VR-*` headless outputs; it does not persist
them or alter the real monitor layout. Removing an output with open workspace
windows migrates those windows to remaining outputs; the helper warns and asks
for confirmation. Move important windows first if you need precise placement.
Start with one 1080p output, then test additional outputs and modes for capture
latency, GPU load, and Quest streaming quality. WayVR may need its PipeWire
screen tokens cleared and the software restarted after changing which screens
it captures.

In the X11 session, the idle-lock timer locks after 15 minutes unless a
fullscreen application or audio playback is active. The separate logind lock
on suspend still applies.

## Nix workflow tools

The developer package set includes:

- `nh` for NixOS rebuild and cleanup workflows.
- `nix-output-monitor` (`nom`) for readable build output.
- `nvd` for comparing NixOS generations.
- `statix` and `deadnix` for Nix linting and unused-code checks.
- `nix-index` for searching the package database for commands/files.
- `opentofu` and `hcloud` for Hetzner infrastructure management.
- `sops` and `age` for encrypted secrets.
- `nixos-anywhere` for remote NixOS installation; verify the exact server and
  target disk before using it because installation can repartition or erase it.

`nix fmt` uses the formatter pinned by the flake. `nix flake check` checks the
flake outputs; the dry-run build explicitly evaluates the NixOS system output
and shows what would be built before switching.

## Terminal quality of life

After applying the configuration, open a new Zsh terminal for shell integrations.

- `y` opens Yazi; quit with `q` to change the shell to the selected directory.
  Use `Q` to quit without changing directory, or run `yazi` directly to browse
  without affecting the shell. Existing application openers are preserved.
- `Ctrl+T` inserts a file selected with fzf, with a syntax-highlighted preview
  of the first 200 lines. `Ctrl+/` toggles the preview.
- `Alt+C` selects a directory to enter; `Ctrl+R` retains fuzzy history search.
  File/directory searches include hidden entries, respect ignore files, and
  skip `.git`. Ignored build output is intentionally omitted.
- In Hyprland, click Waybar's CPU or memory indicator to open btop in Kitty;
  click the network indicator to open saved connection settings.

### btop NVIDIA monitoring

Run btop as your normal user. It can now locate the active driver's NVML
library without `sudo`, `nvidia-offload`, or a global `LD_LIBRARY_PATH`.
Press `5` to toggle the first GPU panel (or enable `gpu0` in btop's options);
existing layouts and in-app settings remain writable. A larger terminal may
be needed to display all panels.

If the Quadro is missing, first check driver availability:

```bash
nvidia-smi --query-gpu=name,driver_version,utilization.gpu,memory.used --format=csv
```

Use `type -a btop` to check for an older package earlier in `PATH`. The managed
package uses `cudaSupport = true` specifically to add `/run/opengl-driver/lib`
to btop's RUNPATH; GPU collection was already compiled into the stock package.
This covers NVIDIA monitoring; it does not grant privileged Intel GPU access.

## Inspection and performance investigations

[The Nix tools guide](nix-tools.md) covers the new nix-tree, nix-inspect, nurl,
and default-flake nh integration. Use `nh os build -H p52` for a build-only
workflow; it is not an activation.

[The P52 performance guide](performance-tuning.md) records the fan/CPU findings,
Emacs duplicate-server restart-loop safeguards, and a measured approach to
`throttled`, CPU undervolting, and minimal Quadro/Quest 3 VR. AC remains on
performance. `turbostat` is installed for supervised diagnostics, but no
register-writing tuning service, overclock, or weakened fan protection is enabled.

## Updating inputs

```sh
nix flake update
nix flake check
sudo nixos-rebuild test --flake .#p52
```

Review `flake.lock` changes, especially when updating Nixpkgs: the fingerprint,
WiVRn, and REAPER overrides intentionally track upstream sources and may need
adjustment. Once the test activation is satisfactory, switch as usual. The
`nfu` Zsh alias runs `nix flake update` from `/etc/nixos`.

## Rollback and generations

If a new generation has problems, select an older generation in the boot menu
or switch back from a running system:

```sh
sudo nixos-rebuild switch --rollback
```

The system keeps up to 10 boot entries and runs weekly garbage collection,
removing unreferenced store paths older than 30 days. Do not expect garbage
collection to preserve generations or package paths that are no longer rooted.

## Service checks

### Tailscale, SSH, Sunshine, and SimpleX

```sh
sudo tailscale up
sudo tailscale status
systemctl status sshd tailscaled
```

SSH is key-only on port `2222`. Interactive `ssh` commands in the managed Zsh
shell use `kitty +kitten ssh`, which makes Kitty's `xterm-kitty` terminfo entry
available on the remote account when needed. For SSH commands launched outside
that shell alias, run `kitty +kitten ssh user@host` or install the Kitty
terminfo entry on the remote host. Sunshine is intended to be accessed through
the tailnet; configure its credentials and pair Moonlight clients through its
web UI after Tailscale is connected. Its streaming ports are allowed only on
`tailscale0`. The firewall also allows inbound TCP port `45013` for SimpleX.

### P52 Steam 90 Hz (experimental)

`home/sunshine-steam90.nix` defines an opt-in user service separate from the
normal Sunshine host. Its only app is **Steam Big Picture - 1080p 90 Hz**.
It creates `VR-STEAM-90` at 1920×1080@90, scale 1, using the existing
`hypr-virtual-output` helper. It does not change physical monitor modes.
The helper supports both the normal hyprlang config and Hyprland's Lua safe
mode, and verifies that the requested mode was actually applied.

After applying the NixOS/Home Manager configuration, start it from a terminal
in the current Hyprland session:

```bash
hypr-steam90 start
```

The start command checks the current compositor and imports only the display
session variables into systemd, not arbitrary shell variables or credentials.
`hypr-steam90 status` also works outside a graphical terminal.

- Web UI: `https://100.71.166.0:48190`. Create a new web username/password;
  this instance deliberately does not reuse the original host's credentials.
- Manually add `100.71.166.0:48189` in Moonlight, then pair through the new UI.
  The host name is **P52 Steam 90 Hz**. Custom-port support is required in the
  Moonlight client; automatic discovery may show the same machine twice.
- Select **1920×1080, 90 FPS, H.264, HDR off**, initially around 15–20 Mbps.
  The app rejects other resolutions/frame rates rather than silently
  presenting a lower-rate stream as 90 Hz.
- The launcher focuses a `steam90` workspace on the virtual display before
  opening Big Picture. Already-running Steam windows or games can stay on
  another workspace; move them manually rather than killing an existing game.
  Failed compositor dispatches abort the launch even if IPC returns exit status
  zero. Steam starts in a separate transient systemd service, so stopping
  Sunshine does not kill Steam or its child games. Closing Steam remains a
  separate action; the launcher never kills an existing Steam process.
- Use only one host stream at a time: both instances share the same desktop,
  input devices, audio session, and Steam process. This is not session isolation.

The service binds only the P52's Tailscale IPv4 address and disables UPnP.
`hosts/p52/networking.nix` allows TCP `48184,48189,48190,48210` and UDP
`48198,48199,48200,48202,48210` only on `tailscale0`. Source edits do not
apply firewall rules; a system activation is still required.
If this machine's Tailscale address changes, update the module's bind address
and CSRF origin together.

Configuration and the app catalog are Nix-managed, not editable through the UI.
Private state, separate TLS keys, web credentials, pairing state, and logs live
under `~/.local/state/sunshine-steam90/` with restrictive permissions. NVENC
uses `/run/opengl-driver/lib` to locate NVIDIA's runtime libraries; no root
capture capability is granted to this Wayland-only instance.

**Capture remains experimental:** this host previously crashed in Hyprland's
DMA-BUF screen-sharing path. NVENC initialization and a synthetic 1080p/90
encode passed, but they do not establish stable 90 FPS streaming or game
performance. Save work before the first client test. The service does not
automatically restart after failure, to avoid a compositor crash loop.

To stop it (this leaves Steam and the virtual output in place):

```bash
hypr-steam90 stop
```

Remove the output separately after moving important windows:

```bash
hypr-virtual-output remove VR-STEAM-90
```

The service has no autostart target. Outputs are runtime-only and must be
recreated by starting the service after a new login. The removal helper refuses
to remove `VR-STEAM-90` until its service is stopped (and also refuses if service
state cannot be checked). It still asks before removing an occupied output.
Do not bypass this guard with direct compositor commands during streaming:
Sunshine can fall back to a physical display when an output disappears. The
launch-time check does not protect against arbitrary output removal or a
compositor crash.

`nix flake check --no-update-lock-file` now runs the `sunshine-helpers` check:
ShellCheck, Bash syntax checks, and Python regression tests with all compositor,
Steam, and systemd commands mocked. It runs safely in a headless Nix sandbox.
For a quick direct test without touching the desktop:

```bash
python3 dotfiles/hypr/tests/test_steam90.py && shellcheck dotfiles/hypr/steam90 dotfiles/hypr/virtual-output
```

New imported files must be tracked for ordinary Git-flake evaluation. While
working with untracked new files, use a path flake to include them without
staging or changing dependency pins:

```bash
nix flake check path:/etc/nixos --no-update-lock-file
```

### DNS after Wi-Fi roaming

NetworkManager and Tailscale publish per-link DNS to systemd-resolved.
Migrating from openresolv can restart networking services; apply locally, not
over your only remote connection. After activation, verify that Tailscale uses
resolved and publishes its DNS server and tailnet domain on `tailscale0`.

Check the link resolvers and an actual lookup after changing APs:

```bash
resolvectl status && resolvectl query example.com && getent ahostsv4 example.com
```

`/etc/resolv.conf` should point to `/run/systemd/resolve/stub-resolv.conf`.
Check `tailscale dns status` for MagicDNS configuration, then query a known
peer's full MagicDNS name and short name. Without a tailnet-wide DNS override,
ordinary queries should use Wi-Fi's DHCP DNS, not a Tailscale catch-all `~.`
route. If resolution fails, compare a direct query to the current DHCP resolver with the system lookup
before toggling Wi-Fi. The previous openresolv setup could leave Tailscale
reporting `no upstream resolvers set, returning SERVFAIL` after a network change.

### Fingerprint reader

The P52's `06cb:009a` Validity reader uses `open-fprintd` plus
`python-validity`, not the stock libfprint service. Check the backend and
perform enrollment as the user who will authenticate:

```sh
systemctl status open-fprintd python3-validity
fprintd-enroll
fprintd-list "$USER"
fprintd-verify
```

For backend and device logs:

```sh
journalctl -u open-fprintd -u python3-validity -b
journalctl -k -b | grep -iE 'usb|fprint|validity|synaptics'
```

Ly currently uses password authentication; fingerprint authentication remains
enabled for TTY login, sudo, and polkit. This keeps initial graphical login
available even if the fingerprint reader is not enrolled or its backend is
unavailable. Check the generated Ly auth stack with `grep '^auth ' /etc/pam.d/ly`;
it should include `pam_unix.so` and omit `pam_fprintd.so`. If Ly fingerprint
login is enabled later, retain password (`unixAuth`) authentication as a
fallback.

### Media-dependent services

If Syncthing, MPD, or the audio directory setup fails, first confirm `/media`
is mounted. Syncthing and the audio setup require the system mount. MPD is a
user service and cannot require the system manager's mount unit; it skips
startup when `/media` is unmounted. After restoring the mount, start it with
`systemctl --user start mpd`.

## Backups

Btrfs Snapper snapshots cover the root subvolume only; they are not a backup
for `/home` or the separate ext4 `/media` filesystem. Syncthing is also not a
backup because deletions or unwanted changes can propagate. Keep independent,
preferably off-machine backups of important personal, music, and project data.
