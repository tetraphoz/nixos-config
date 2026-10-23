{ config, pkgs, ... }:

let
  stateDir = "${config.xdg.stateHome}/sunshine-steam90";
  tailnetIP = "100.71.166.0";
  virtualOutput = pkgs.writeShellApplication {
    name = "hypr-virtual-output";
    runtimeInputs = with pkgs; [
      coreutils
      hyprland
      jq
      systemd
    ];
    text = builtins.readFile ../dotfiles/hypr/virtual-output;
  };
  helper = pkgs.writeShellApplication {
    name = "hypr-steam90";
    runtimeInputs = with pkgs; [
      coreutils
      hyprland
      jq
      systemd
      virtualOutput
    ];
    text = builtins.readFile ../dotfiles/hypr/steam90;
  };
  apps = pkgs.writeText "sunshine-steam90-apps.json" (
    builtins.toJSON {
      env = { };
      apps = [
        {
          name = "Steam Big Picture - 1080p 90 Hz";
          image-path = "steam.png";
          prep-cmd = [
            {
              do = "${helper}/bin/hypr-steam90 check";
              undo = "";
            }
          ];
          detached = [ "${helper}/bin/hypr-steam90 launch" ];
          output = "${stateDir}/steam-launch.log";
        }
      ];
    }
  );
  sunshineConfig = pkgs.writeText "sunshine-steam90.conf" ''
    sunshine_name = P52 Steam 90 Hz
    port = 48189
    address_family = ipv4
    bind_address = ${tailnetIP}
    upnp = disabled
    origin_web_ui_allowed = wan
    csrf_allowed_origins = https://${tailnetIP}:48190
    capture = wlr
    output_name = VR-STEAM-90
    encoder = nvenc
    nvenc_preset = 1
    hevc_mode = 1
    av1_mode = 1
    system_tray = disabled
    file_apps = ${apps}
    file_state = ${stateDir}/state.json
    credentials_file = ${stateDir}/web-credentials.json
    pkey = ${stateDir}/credentials/cakey.pem
    cert = ${stateDir}/credentials/cacert.pem
    log_path = ${stateDir}/sunshine.log
  '';
in
{
  home.packages = [ helper ];

  # Opt-in: no WantedBy. Starting it creates an extra output; stopping it leaves
  # windows/output intact. Remove it explicitly with hypr-virtual-output.
  systemd.user.services.sunshine-steam90 = {
    Unit = {
      Description = "P52 Steam 90 Hz (experimental virtual display)";
      After = [ "hyprland-session.target" ];
      PartOf = [ "hyprland-session.target" ];
    };
    Service = {
      Type = "simple";
      UMask = "0077";
      StateDirectory = "sunshine-steam90";
      StateDirectoryMode = "0700";
      WorkingDirectory = stateDir;
      Environment = [
        # FFmpeg's dynamically loaded NVENC/CUDA libraries need the driver path.
        "LD_LIBRARY_PATH=/run/opengl-driver/lib"
        "PATH=/run/current-system/sw/bin:${config.home.profileDirectory}/bin"
      ];
      ExecStartPre = "${helper}/bin/hypr-steam90 prepare";
      ExecStart = "${pkgs.sunshine}/bin/sunshine ${sunshineConfig}";
      # Do not repeatedly trigger the known compositor capture failure.
      Restart = "no";
    };
  };
}
