{
  config,
  lib,
  pkgs,
  ...
}:

let
  sunshineSession = pkgs.writeShellApplication {
    name = "sunshine-session";
    text = ''
      # Never let automatic backend probing revisit the crashing wlr path.
      case "''${XDG_SESSION_TYPE:-}" in
        wayland)
          if [[ -z ''${WAYLAND_DISPLAY:-} ]]; then
            echo "Sunshine needs the current Wayland session environment." >&2
            exit 1
          fi
          capture=portal
          ;;
        x11)
          if [[ -z ''${DISPLAY:-} ]]; then
            echo "Sunshine needs the current X11 display environment." >&2
            exit 1
          fi
          unset WAYLAND_DISPLAY
          capture=x11
          ;;
        *)
          echo "Start Sunshine using sunshine-start inside the graphical session." >&2
          exit 1
          ;;
      esac
      # CLI overrides preserve the existing mutable config, apps and pairing.
      # Prefer NVENC explicitly. Upstream can still fall back after a failed
      # encoder probe; verify the selected encoder during the supervised test.
      exec ${lib.getExe config.services.sunshine.package} "capture=$capture" encoder=nvenc system_tray=disabled
    '';
  };
in
{
  # Firmware updates
  services.fwupd.enable = true;

  # On-demand Wi-Fi positioning for Waybar weather. Lookup requests disclose
  # nearby access points to beaconDB; do not contribute GPS/network measurements.
  services.geoclue2 = {
    enable = true;
    enableDemoAgent = true;
    enableWifi = true;
    enableNmea = false;
    enable3G = false;
    enableCDMA = false;
    enableModemGPS = false;
    geoProviderUrl = "https://api.beacondb.net/v1/geolocate";
    submitData = false;
    appConfig = {
      "io.github.tetra.WaybarWeather" = {
        isAllowed = true;
        isSystem = false;
        users = [ "1000" ]; # tetra's existing UID
      };
      # Enabling weather must not also pre-authorize the module's browsers.
      firefox.isAllowed = lib.mkForce false;
      epiphany.isAllowed = lib.mkForce false;
    };
  };

  # Printing
  services.printing.enable = true;
  services.avahi.nssmdns4 = true;

  services.sunshine = {
    enable = true;
    # Sunshine ports are allowed only on tailscale0 in networking.nix.
    openFirewall = false;

    # Capture can begin during encoder probing, before a client connects.
    autoStart = false;
    # Portal/X11 capture does not need KMS privileges; avoid a capability
    # wrapper's secure-loader environment when locating NVIDIA libraries.
    capSysAdmin = false;
  };

  systemd.user.services.sunshine = {
    environment.LD_LIBRARY_PATH = "/run/opengl-driver/lib";
    serviceConfig = {
      ExecStart = lib.mkForce (lib.getExe sunshineSession);
      Restart = lib.mkForce "no";
      UMask = "0077";
    };
  };

  # The package also ships a second unit using the same ports and state.
  # Managed desktop launchers use sunshine.service instead.
  systemd.user.services."app-dev.lizardbyte.app.Sunshine".enable = false;

  # The 06cb:009a reader needs python-validity + open-fprintd, not libfprint.
  services.fprintd = {
    # Keep the stock clients/PAM module, but not its daemon.
    enable = false;
    package = pkgs.fprintd;
  };

  services.dbus.packages = [
    pkgs.open-fprintd-p52
    pkgs.python-validity
  ];

  services.udev.packages = [ pkgs.python-validity ];

  environment.systemPackages = with pkgs; [
    # fprintd supplies fprintd-enroll/list/verify and pam_fprintd.so.
    fprintd
    open-fprintd-p52
    python-validity
    innoextract

    syncthing
    thinkfan
  ];

  # Replace upstream units that hardcode /usr paths.
  systemd.services.open-fprintd = {
    description = "Open FPrint Daemon";
    after = [ "dbus.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "dbus";
      BusName = "net.reactivated.Fprint";
      ExecStart = "${pkgs.open-fprintd-p52}/lib/open-fprintd/open-fprintd --debug";
    };
  };

  systemd.services.python3-validity = {
    description = "python-validity fingerprint sensor DBus service";
    after = [ "open-fprintd.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.python-validity}/lib/python-validity/dbus-service --debug";
      Restart = "on-failure";
      RestartSec = 2;
    };
  };

  # Reinitialize the sensor across suspend/resume.
  systemd.services.open-fprintd-suspend = {
    description = "Reset fingerprint backend before suspend";
    before = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "suspend-then-hibernate.target"
    ];
    wantedBy = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "suspend-then-hibernate.target"
    ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.open-fprintd-p52}/lib/open-fprintd/suspend.py";
    };
  };

  systemd.services.open-fprintd-resume = {
    description = "Restart fingerprint backend after resume";
    after = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "suspend-then-hibernate.target"
    ];
    wantedBy = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "suspend-then-hibernate.target"
    ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.open-fprintd-p52}/lib/open-fprintd/resume.py";
    };
  };

  # Enable the PAM module independently of services.fprintd.enable: the
  # module talks to open-fprintd through the same fprintd DBus API.
  security.pam.services = {
    login.fprintAuth = true;
    # An unenrolled or missing reader must not block graphical login.
    ly = {
      fprintAuth = false;
      unixAuth = true;
    };
    sudo.fprintAuth = true;
    "polkit-1".fprintAuth = true;
  };

  # Use stable hwmon names; thinkpad_acpi controls both P52 fans together.
  boot.kernelModules = [ "thinkpad_acpi" ];

  services.thinkfan = {
    enable = true;

    sensors = [
      # Include every core so a hot core, rather than an average temperature,
      # can increase the fan level.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "coretemp";
        indices = [
          1
          2
          3
          4
          5
          6
          7
        ];
      }

      # The P52 hwmon driver exposes CPU as temp1 and the Quadro GPU as temp2.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "thinkpad";
        indices = [
          1
          2
        ];
      }
    ];

    fans = [
      {
        type = "tpacpi";
        query = "/proc/acpi/ibm/fan";
      }
    ];

    # The EC's full-speed mode is separate from levels 0–7.
    levels = [
      [
        0
        0
        55
      ]
      [
        1
        48
        60
      ]
      [
        2
        50
        61
      ]
      [
        3
        52
        63
      ]
      [
        6
        56
        65
      ]
      [
        7
        60
        85
      ]
      [
        "level full-speed"
        80
        32767
      ]
    ];
  };

  # File synchronization
  services.syncthing = {
    enable = true;

    # Permit Syncthing's discovery and peer traffic through the host firewall.
    openDefaultPorts = true;

    user = "tetra";

    # Keep synchronized data on the dedicated media filesystem.
    dataDir = "/media/syncthing/";

    configDir = "/home/tetra/.config/syncthing";
  };

  # Do not start Syncthing on the root filesystem if /media is not mounted.
  systemd.services.syncthing.unitConfig.RequiresMountsFor = [
    "/media/syncthing"
    "/home/tetra"
  ];

  # Files
  services.udisks2.enable = true;
  services.gvfs.enable = true;
  services.tumbler.enable = true;

  security.polkit.enable = true;

  services.locate.enable = true;

}
