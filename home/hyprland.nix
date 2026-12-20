{ config, pkgs, ... }:

let
  waybarWeather = pkgs.writeShellApplication {
    name = "waybar-weather";
    runtimeInputs = [ (pkgs.python3.withPackages (ps: [ ps.dbus-python ])) ];
    text = ''
      exec python3 ${../dotfiles/waybar/weather.py} "$@"
    '';
  };
in
{
  imports = [ ./sunshine-steam90.nix ];

  home.packages = with pkgs; [
    waybarWeather
    waybar
    wofi
    wlr-which-key
    nwg-displays
    wl-clipboard
    grim
    slurp
    brightnessctl
    pavucontrol
    tesseract
    hyprlock
    hypridle
    hyprpaper
    hyprsunset
    hyprpicker
    pyprland
    swayosd
    jq
    font-awesome
    playerctl
    pywal16
  ];

  xdg.desktopEntries."io.github.tetra.WaybarWeather" = {
    name = "Waybar Weather";
    exec = "${waybarWeather}/bin/waybar-weather";
    noDisplay = true;
    terminal = false;
  };

  systemd.user.services.waybar = {
    Unit = {
      Description = "Waybar status bar for Hyprland";
      PartOf = [ "hyprland-session.target" ];
      Wants = [ "pipewire-pulse.service" ];
      After = [ "pipewire-pulse.service" ];
    };
    Service = {
      ExecStart = "${pkgs.waybar}/bin/waybar";
      Restart = "on-failure";
      RestartSec = "2s";
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };

  wayland.windowManager.hyprland = {
    enable = true;
    package = null; # Installed by NixOS.
    portalPackage = null;
    configType = "hyprlang";
    extraConfig = builtins.readFile ../dotfiles/hypr/hyprland.conf;
  };
  xdg.configFile."pypr/config.toml".source = ../dotfiles/hypr/pyprland.toml;
  xdg.configFile."hypr/hyprsunset.conf".source = ../dotfiles/hypr/hyprsunset.conf;
  xdg.configFile."wofi".source = ../dotfiles/wofi;
  # JSON is valid YAML and lets the launcher add session status with jq.
  xdg.configFile."wlr-which-key/config.yaml".source = ../dotfiles/hypr/which-key.json;
  xdg.configFile."hypr/hyprpaper.conf".text = ''
    # The wallpaper helper uses hyprctl to change outputs through Hyprpaper's IPC socket.
    ipc = on
    splash = false
  '';

  xdg.configFile."hypr/hypridle.conf".text = ''
    general {
      lock_cmd = pidof hyprlock || hyprlock
      before_sleep_cmd = loginctl lock-session
      after_sleep_cmd = hyprctl dispatch dpms on
      ignore_dbus_inhibit = false
    }

    # Lock after five minutes of inactivity; power off displays three minutes later.
    listener {
      timeout = 300
      on-timeout = caffeine run-if-off loginctl lock-session
    }

    listener {
      timeout = 480
      on-timeout = caffeine run-if-off hyprctl dispatch dpms off
      on-resume = hyprctl dispatch dpms on
    }
  '';

  xdg.configFile."hypr/hyprlock.conf".text = ''
    background {
      monitor =
      color = rgba(1b131eff)
    }

    label {
      monitor =
      text = $TIME
      color = rgba(ffe7c2ff)
      font_size = 68
      font_family = IBM Plex Sans
      position = 0, 75
      halign = center
      valign = center
    }

    label {
      monitor =
      text = cmd[update:60000] date +"%A, %d %B"
      color = rgba(c7aebfff)
      font_size = 16
      font_family = IBM Plex Sans
      position = 0, 12
      halign = center
      valign = center
    }

    input-field {
      monitor =
      size = 300, 58
      outline_thickness = 2
      dots_size = 0.22
      dots_spacing = 0.35
      dots_center = true
      outer_color = rgba(ffad76ff)
      inner_color = rgba(211522ff)
      font_color = rgba(ffe7c2ff)
      fade_on_empty = false
      placeholder_text = <i>Enter password</i>
      check_color = rgba(70c090ff)
      fail_color = rgba(ff786bff)
      fail_text = <i>Authentication failed</i>
      rounding = 12
      position = 0, -36
      halign = center
      valign = center
    }
  '';
  # Bundle both files so Home Manager installs Waybar's config and stylesheet
  # through one directory link instead of linking files into a store-backed directory.
  xdg.configFile."waybar".source = pkgs.runCommand "tetra-waybar-config" { } ''
    mkdir -p "$out"
    cp ${../dotfiles/waybar/config} "$out/config"
    cat > "$out/style.css" <<'EOF'
    @import url("${config.home.homeDirectory}/.cache/wal/colors-waybar.css");

    /* Keep the wallpaper tint, but use stable colors for focus and alerts. */
    @define-color base mix(#1b131e, @background, 0.55);
    @define-color surface mix(@base, @color6, 0.18);
    @define-color text mix(#fff1df, @foreground, 0.35);
    @define-color quiet mix(@base, @text, 0.73);
    @define-color ember #ffad76;
    @define-color ink #241522;

    * {
      border: none;
      border-radius: 0;
      font-family: "IBM Plex Sans", "Font Awesome 7 Free", "Font Awesome 7 Brands";
      font-size: 13px;
      min-height: 0;
    }

    window#waybar {
      background: @base;
      color: @text;
      border-top: 1px solid mix(@base, @color6, 0.4);
    }

    tooltip {
      background: @base;
      border: 1px solid @color6;
      border-radius: 10px;
    }

    tooltip label {
      color: @text;
      padding: 5px;
    }

    #workspaces {
      margin: 5px 6px;
    }

    #workspaces button {
      background: transparent;
      box-shadow: none;
      text-shadow: none;
      min-width: 16px;
      margin: 0 1px;
      padding: 0 9px;
      color: @quiet;
      border-radius: 7px;
      transition: background-color 120ms ease, color 120ms ease;
    }

    #workspaces button:hover, #workspaces button.visible {
      background-color: @surface;
      color: @text;
    }

    #workspaces button.active, #submap {
      background-color: @ember;
      color: @ink;
      font-weight: bold;
    }

    #window {
      margin: 0 8px;
      color: @quiet;
    }

    #clock, #custom-weather, #hardware, #controls, #custom-caffeine,
    #mpris, #tray, #submap {
      margin: 5px 3px;
      padding: 0 9px;
      border-radius: 7px;
    }

    #clock {
      background-color: @ember;
      color: @ink;
      font-weight: 500;
      font-size: 14px;
      padding: 0 12px;
    }

    #custom-weather, #mpris {
      color: @text;
      font-weight: 500;
    }

    #hardware, #controls {
      background-color: @surface;
      padding: 0 2px;
    }

    #backlight, #cpu, #memory, #temperature, #network, #pulseaudio, #battery {
      padding: 0 7px;
      border-radius: 6px;
      font-feature-settings: "tnum";
    }

    #cpu:hover, #memory:hover, #network:hover, #pulseaudio:hover,
    #custom-caffeine:hover, #custom-weather:hover, #mpris:hover {
      background-color: alpha(@text, 0.12);
    }

    #battery.charging, #battery.plugged {
      color: #a5dbc0;
    }

    #custom-caffeine.on, #battery.warning:not(.charging) {
      color: #ffca86;
      background-color: #4a2e25;
    }

    #workspaces button.urgent, #network.disconnected,
    #temperature.critical, #battery.critical:not(.charging) {
      background-color: #ff786b;
      color: @ink;
      font-weight: bold;
    }

    #custom-caffeine.off, #mpris.paused, #pulseaudio.muted,
    #custom-weather.stale, #custom-weather.unavailable {
      color: @quiet;
    }

    #tray {
      padding: 0 6px;
    }
    EOF
  '';

  home.file.".local/bin/hypr-restart-waybar" = {
    source = ../dotfiles/hypr/restart-waybar;
    executable = true;
  };

  home.file.".local/bin/hypr-window-picker" = {
    source = ../dotfiles/hypr/window-picker;
    executable = true;
  };

  home.file.".local/bin/hypr-screenshot" = {
    source = ../dotfiles/hypr/screenshot;
    executable = true;
  };

  # Both helpers use hyprctl (installed by NixOS), jq, and Wofi (above).
  home.file.".local/bin/hypr-layout" = {
    source = ../dotfiles/hypr/layout;
    executable = true;
  };

  home.file.".local/bin/hypr-keybinds" = {
    source = ../dotfiles/hypr/keybinds;
    executable = true;
  };

  home.file.".local/bin/hypr-workspace" = {
    source = ../dotfiles/hypr/workspace;
    executable = true;
  };

  home.file.".local/bin/hypr-virtual-output" = {
    source = ../dotfiles/hypr/virtual-output;
    executable = true;
  };

  home.file.".local/bin/hypr-toggle-border" = {
    source = ../dotfiles/hypr/toggle-border;
    executable = true;
  };

  home.file.".local/bin/hypr-random-wallpaper" = {
    source = ../dotfiles/hypr/random-wallpaper;
    executable = true;
  };

  # nwg-displays manages this mutable include outside the Nix store. Seed it
  # without connector-specific rules; the main config supplies safe defaults.
  home.activation.initializeHyprlandMonitors = config.lib.dag.entryAfter [ "writeBoundary" ] ''
    HYPR_MONITORS="$HOME/.config/hypr/monitors.conf"
    if [[ ! -v DRY_RUN && ! -e "$HYPR_MONITORS" ]]; then
      mkdir -p "$(dirname "$HYPR_MONITORS")"
      printf '%s\n' '# Physical monitor preferences managed by nwg-displays.' \
        > "$HYPR_MONITORS"
    fi
  '';
}
