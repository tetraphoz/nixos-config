{ pkgs, ... }:

{
  # X11 / XMonad
  services.xserver = {
    enable = true;

    # Ly provides the graphical login and starts the XMonad session.
    displayManager.startx.enable = false;

    xkb = {
      layout = "us";
      variant = "altgr-intl";
    };

    windowManager.xmonad = {
      enable = true;
      enableContribAndExtras = true;
    };
  };

  services.displayManager = {
    defaultSession = "none+xmonad";

    ly = {
      enable = true;

      # Lava-lamp palette: deep plum, crimson, and molten orange in a slow
      # animated color wash.
      # Ly accepts true-color values as 0xSSRRGGBB strings, where the first
      # byte contains terminal styling flags.
      settings = {
        animation = "colormix";
        animation_frame_delay = 120;
        animation_timeout_sec = 0;
        colormix_col1 = "0x00150816";
        colormix_col2 = "0x006E1F1B";
        colormix_col3 = "0x00E85D1A";

        bg = "0x00150816";
        fg = "0x00FFE7C2";
        border_fg = "0x01FF8A3D";
        error_bg = "0x00150816";
        error_fg = "0x01FF6B4A";

        box_title = "  ◈  TETRAPHZ // SYSTEM ACCESS  ◈  ";
        initial_info_text = "  THINKPAD P52  •  SECURE SESSION  ";
        clock = "%a %d %b  %H:%M";
        bigclock = "en";
        bigclock_12hr = false;
        bigclock_seconds = false;

        asterisk = "0x2022";
        text_in_center = true;
        margin_box_h = 3;
        margin_box_v = 1;
        input_len = 32;
        full_color = true;
        hide_version_string = true;
        hide_keyboard_locks = true;
      };
    };
  };

  # Reapply the layout on HDMI hotplug/unplug and resume.  The P52's HDMI
  # connector is exposed by the NVIDIA output provider as HDMI-1-0.  The
  # wildcard fingerprints keep this usable with another HDMI monitor while
  # still selecting the 4K mode for the monitor normally attached here.
  services.autorandr = {
    enable = true;
    defaultTarget = "default";

    profiles = {
      default = {
        fingerprint = {
          "eDP-1" = "*";
        };

        config = {
          "eDP-1" = {
            primary = true;
            position = "0x0";
            mode = "1920x1080";
            rate = "60.03";
          };
        };
      };

      hdmi-4k = {
        fingerprint = {
          "eDP-1" = "*";
          "HDMI-1-0" = "*";
        };

        config = {
          # Keep the laptop panel physically to the left of the main
          # external display.  The external display remains primary.
          "eDP-1" = {
            position = "0x0";
            mode = "1920x1080";
            rate = "60.03";
          };

          "HDMI-1-0" = {
            primary = true;
            position = "1920x0";
            mode = "3840x2160";
            rate = "60.00";
          };
        };
      };
    };
  };

  # Desktop applications, themes and utilities
  # The module wraps Thunar with the correct plug-in search path.
  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-archive-plugin
      thunar-volman
    ];
  };

  environment.systemPackages = with pkgs; [
    # X11
    xinit
    arandr
    brightnessctl
    xclip
    libnotify

    # GTK
    lxappearance
    colloid-gtk-theme

    # Icons
    numix-icon-theme
    numix-icon-theme-circle

    # GTK engines
    gtk-engine-murrine

    # Screenshots and OCR
    maim
    tesseract

    # File manager and previews
    # file-roller is the graphical archive manager used by
    # thunar-archive-plugin (which provides the Thunar context-menu actions).
    file-roller
    polkit_gnome
    vips
    imagemagick
    chafa
    ffmpegthumbnailer
    poppler-utils
    exiftool

    # X11 session utilities
    xsettingsd
    wmname

    # Secrets
    gnupg
    (pkgs.pass.withExtensions (exts: [ exts.pass-otp ]))
  ];

  # GTK application support
  programs.dconf.enable = true;

  # Screen sharing
  programs.obs-studio = {
    enable = true;

    # optional Nvidia hardware acceleration
    package = (
      pkgs.obs-studio.override {
        cudaSupport = true;
      }
    );

    plugins = with pkgs.obs-studio-plugins; [
      wlrobs
      obs-backgroundremoval
      obs-pipewire-audio-capture
      obs-vaapi
      obs-gstreamer
      obs-vkcapture
    ];
  };

  # GTK portals
  xdg.portal = {
    enable = true;

    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
    ];

    config.common.default = "*";
  };

  # GPG / Pass / Security
  programs.gnupg.agent = {
    enable = true;
    pinentryPackage = pkgs.pinentry-gtk2;
    enableSSHSupport = true;

    # Cache both GPG and SSH passphrases for a day, up to one week.
    settings = {
      "default-cache-ttl" = 86400;
      "max-cache-ttl" = 604800;
      "default-cache-ttl-ssh" = 86400;
      "max-cache-ttl-ssh" = 604800;
    };
  };

  programs.slock.enable = true;

  # Fonts
  fonts = {
    packages = with pkgs; [
      ibm-plex
      gohufont
      tamzen
      fira-code
      cozette
    ];

    fontconfig = {
      enable = true;

      defaultFonts = {
        serif = [
          "IBM Plex Serif"
        ];

        sansSerif = [
          "IBM Plex Sans"
        ];

        monospace = [
          "Fira Code"
          "Tamzen"
        ];
      };
    };
  };
}
