# Configuration map

## Flake and outputs

`flake.nix` pins Nixpkgs and Home Manager to the `26.05` release branches and
adds the `pi.nix` input. It defines:

- `nixosConfigurations.p52` — the NixOS system for the ThinkPad P52.
- `homeConfigurations.tetra` — a standalone Home Manager output. The normal
  setup uses Home Manager as a NixOS module, so a system rebuild applies both
  the OS and user configuration together.
- `formatter.x86_64-linux` — `nixfmt`, used by `nix fmt`.

The flake overlays contain three machine/workflow-specific package adjustments:

- `python-validity` and `open-fprintd-p52` provide the Validity fingerprint
  sensor backend and fix NixOS-incompatible service paths.
- WiVRn is built from the `26.9` upstream release with its matching patched
  Monado source, rather than the WiVRn version selected by pinned Nixpkgs.
- REAPER uses the upstream `7.80` Linux x86_64 archive instead of the version
  packaged by pinned Nixpkgs.

These overrides have fixed source revisions and hashes. Revisit them when
updating Nixpkgs or when the fixes/releases are available upstream. The REAPER
override is specific to this flake's `x86_64-linux` system.

## Module map

`hosts/p52/configuration.nix` is the host entry point. It imports the generated
hardware file and the feature modules below.

| File | Responsibility |
| --- | --- |
| `hardware-configuration.nix` | LUKS, Btrfs/ext4 filesystems, EFI, and swap generated for this machine. |
| `desktop.nix` | X11, XMonad (the default Ly session), Ly login manager, autorandr, Thunar, fonts, OBS, and desktop support. |
| `hyprland.nix` | Enables the optional Hyprland Wayland session and Xwayland; the user session configuration is managed from Home Manager. |
| `nvidia.nix` | Quadro P2000 driver and Intel/NVIDIA PRIME configuration, including reverse PRIME for the HDMI output. |
| `power.nix` | Intel microcode, zram, TLP (performance on AC), turbostat diagnostics, Btrfs scrubbing, and Snapper root snapshots. |
| `development.nix` | System-wide developer tools, Nix workflow/lint/inspection tools, nh defaults, Hetzner/OpenTofu and SOPS/age tooling, plus direnv. |
| `emacs.nix` | Doom Emacs dependencies, language servers, formatters, and language tooling. |
| `networking.nix` | NetworkManager, systemd-resolved, Tailscale, firewall rules, SSH, Bluetooth, and network diagnostics. |
| `services.nix` | Printing, firmware updates, Sunshine, Validity fingerprint services, Syncthing, and ThinkPad fan control. |
| `containers.nix` | Docker, Podman tools, libvirt, QEMU, and virt-manager. |
| `audio.nix` | PipeWire, JACK/PulseAudio/ALSA compatibility, realtime limits, and audio controls. |
| `music-production.nix` | DAWs, instruments, plug-ins, Windows plug-in support, and the `/media/audio` directory layout. |
| `games.nix` | Steam, GameMode, MangoHud, Proton utilities, and Prism Launcher. |
| `vr.nix` | WiVRn with an explicit 8-bit HEVC/NVENC baseline, Steam OpenXR runtime integration, and WayVR. |

Home Manager is split into shared settings in `home/tetra.nix` and session
modules in `home/xmonad.nix` and `home/hyprland.nix`. The integrated and
standalone `tetra` configurations import both session modules, so both sets of
configs and packages are active at once. NixOS controls which sessions are
available to Ly through its system modules; XMonad and Hyprland are enabled on
this host. Pi's local resources are maintained under `dotfiles/pi/`; Home
Manager also installs the pinned `pi-intercom` extension, its bundled skill,
and CLI. Pi sessions use its automatically managed local broker for 1:1
coordination.

The Hyprland profile installs Waybar, Wofi, `nwg-displays`, and Wayland
utilities, and includes `dotfiles/hypr/hyprland.conf`, which uses the Dwindle
tiling layout by default so new tiled windows split available workspace space.
`Super+Ctrl+Space` selects native Dwindle/Master/Scrolling for just the current
workspace at runtime. `Super+R` enters repeatable resize mode, `Super+F1`
searches loaded keybindings, and Super-based group shortcuts provide native
tabs without stealing Emacs's Ctrl bindings. Split orientation is preserved.
Waybar's
configuration is in `dotfiles/waybar/config`; its bar is at the bottom of the
screen. Pyprland provides IPC-based scratchpads and an expose overview;
hyprsunset applies its local-time color-temperature schedule, and hyprpicker
copies selected colors to the clipboard. Hyprland sources the mutable `~/.config/hypr/monitors.conf`
created and updated by `nwg-displays`; a generic preferred-mode fallback
supports additional physical or headless outputs. Workspace IDs remain global,
but named project workspaces are searchable across outputs with `Super+N`;
cycling and Waybar remain scoped to the focused/current output.
`hypr-virtual-output`
creates and removes runtime headless outputs for the Quest 3/WayVR path. Breezy
Desktop was researched but is not used: its desktop integration targets KDE
Plasma/GNOME and supported XR glasses, and its maintainer has said Quest 3 is
not currently supported. SwayOSD displays feedback for Hyprland's hardware
volume, mic mute, and brightness bindings. Both sessions launch the shared Polkit authentication agent. Home Manager's
Hyprland integration starts the graphical-session target after importing the
display environment; Waybar is tied to the Hyprland session. XMonad remains the
default login session. Application configurations are under `dotfiles/`.

`home/sunshine-steam90.nix` adds an opt-in Sunshine instance for a runtime
1080p/90 Hz virtual monitor, with separate pairing state and Tailscale-only
ports. `hypr-steam90 start/stop/status` manages it without changing physical
monitor modes. Steam uses a separate transient service so stopping the host
does not terminate a running game. See the [operations guide](operations.md#p52-steam-90-hz-experimental)
for setup and the unresolved capture-crash caveat. The flake's
`checks.x86_64-linux.sunshine-helpers` runs lint and mocked regression tests;
it does not start a compositor or verify real streaming.

## Terminal tools

`home/tetra.nix` manages btop, Yazi, fzf, and zoxide through Home Manager's
program modules for both outputs. btop alone uses `cudaSupport = true` so
Nixpkgs adds the active NVIDIA driver directory to its library search path;
this does not enable CUDA globally or grant extra privileges. Its settings
remain writable and are not replaced by Home Manager.

Yazi provides the Zsh `y` wrapper to retain the selected directory on exit;
its existing openers and previews remain unchanged. fzf uses `fd` to include
dotfiles while respecting ignore files and excluding `.git`, with a bounded
`bat` preview for the Ctrl+T file picker. Waybar's CPU/memory indicators open
btop, and its network indicator opens NetworkManager's connection editor.

The Emacs user service checks for an already responding default server before
starting and rate-limits failed starts; this prevents a competing fallback
daemon from causing an unlimited Doom startup loop. Existing editors are never
terminated by the guard. See [the thermal investigation](performance-tuning.md)
for the observed CPU load, unchanged AC performance policy, and tuning limits.
See [Nix tools](nix-tools.md) for the Awesome Nix shortlist and new tooling.
The flake's `desktop-helpers` check validates layout/help helpers with mocked
IPC and checks keybinding collisions; it does not reload the desktop.

## Hardware and storage notes

The generated hardware configuration mounts an encrypted Btrfs device as
separate subvolumes for `/`, `/home`, and `/nix`; `/.snapshots` is a separate
Btrfs subvolume. `/boot` is EFI and `/media` is a separate ext4 filesystem.
Avoid editing `hardware-configuration.nix` by hand unless you intend to own
those machine-specific changes; NixOS may regenerate it.

Snapper is configured for `/` only. Its snapshots do not back up the separate
`/home` or `/media` filesystems. Syncthing synchronizes data but is not a
backup. In particular, music and audio-production data under `/media` need an
independent backup plan.

Several services depend on `/media` being mounted:

- Syncthing stores its data under `/media/syncthing`.
- MPD reads `/media/music`; its user service skips startup if `/media` is not mounted.
- The audio-library setup service creates project, sample, plug-in, and preset
  directories under `/media/audio`.

The setup exposes user plug-ins from `/media/audio` alongside Nix-managed
plug-ins. Home Manager sets the corresponding VST, VST3, CLAP, LV2, LADSPA,
and DSSI search paths.

## DNS

`systemd-resolved` manages per-link DNS from NetworkManager and Tailscale.
Enabling it also selects NetworkManager's resolved backend and disables
openresolv. This avoids making all DNS depend on Tailscale remembering DHCP
resolvers across AP changes, while retaining MagicDNS. No public DNS provider
is forced; ordinary DNS comes from the connected network.

## Access and security behavior

- SSH listens on TCP port `2222`; password and keyboard-interactive
  authentication are disabled. Ensure an authorized public key is installed
  before relying on remote SSH access.
- TCP port `45013` is allowed through the host firewall for SimpleX.
- Sunshine's streaming ports are allowed on `tailscale0`, not generally on
  LAN/public interfaces. Tailscale must be authenticated after initial setup.
- Ly uses password authentication so an unenrolled/unavailable fingerprint
  reader cannot prevent the first graphical login. Fingerprint authentication
  remains enabled for TTY login, sudo, and polkit. The backend is a custom
  Validity stack rather than the stock `libfprint` driver.
- Membership in the `docker` group grants root-equivalent access to the host.
