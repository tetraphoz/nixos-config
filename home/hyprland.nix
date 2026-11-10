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
      color = rgba(150816ff)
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
      outer_color = rgba(ff8a3dff)
      inner_color = rgba(211522ff)
      font_color = rgba(ffe7c2ff)
      fade_on_empty = false
      placeholder_text = <i>Enter password</i>
      check_color = rgba(70c090ff)
      fail_color = rgba(e85d1aff)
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
    @import url("/home/tetra/.cache/wal/colors-waybar.css");

    * {
      border: none;
      border-radius: 0;
      font-family: "IBM Plex Sans", "Font Awesome 7 Free";
      font-size: 13px;
      min-height: 0;
    }

    window#waybar {
      background-color: alpha(@background, 0.94);
      color: @foreground;
      border-top: 1px solid alpha(@color2, 0.75);
    }

    tooltip {
      background-color: @background;
      color: @foreground;
      border: 1px solid @color2;
      border-radius: 10px;
    }

    #workspaces {
      margin: 4px 6px;
      padding: 2px;
      background-color: alpha(@background, 0.72);
      border-radius: 10px;
    }

    #workspaces button {
      min-width: 24px;
      padding: 0 9px;
      color: alpha(@foreground, 0.72);
      border-radius: 8px;
      transition: background-color 160ms ease, color 160ms ease;
    }

    #workspaces button:hover {
      background-color: alpha(@color2, 0.24);
      box-shadow: none;
    }

    #workspaces button.active {
      color: @foreground;
      background-color: alpha(@color2, 0.38);
      border-bottom: 2px solid @color2;
    }

    #window {
      margin-left: 8px;
      color: alpha(@foreground, 0.82);
    }

    #clock,
    #mpris,
    #backlight,
    #cpu,
    #memory,
    #temperature,
    #network,
    #pulseaudio,
    #battery,
    #custom-caffeine,
    #custom-weather,
    #tray {
      margin: 5px 3px;
      padding: 0 10px;
      background-color: alpha(@background, 0.72);
      border-radius: 9px;
    }

    #clock {
      padding: 0 14px;
      color: @foreground;
      background-color: alpha(@color2, 0.22);
      font-weight: 600;
    }

    #mpris {
      color: @foreground;
      background-color: alpha(@color5, 0.18);
    }

    #temperature.critical,
    #battery.critical {
      color: @color1;
      background-color: alpha(@color1, 0.18);
    }

    #custom-weather.stale,
    #custom-weather.unavailable {
      color: alpha(@foreground, 0.58);
    }

    #custom-caffeine.on {
      color: @color3;
      background-color: alpha(@color3, 0.22);
    }

    #battery.warning {
      color: @color3;
    }

    #pulseaudio.muted {
      color: alpha(@foreground, 0.58);
    }

    #tray {
      padding: 0 8px;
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
