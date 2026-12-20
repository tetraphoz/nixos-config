{
  config,
  lib,
  pkgs,
  ...
}:

let
  desktopSettings = pkgs.writeShellApplication {
    name = "desktop-settings";
    runtimeInputs = with pkgs; [
      systemd
      util-linux
      libnotify
      rofi
      redshift
      hyprsunset
      brightnessctl
      caffeine
    ];
    runtimeEnv.MANUAL_HYPR_CONFIG = pkgs.writeTextDir "hypr/hyprsunset.conf" ''
      # No scheduled profiles while a manual temperature is selected.
    '';
    text = builtins.readFile ../dotfiles/desktop-settings;
  };

  caffeine = pkgs.writeShellApplication {
    name = "caffeine";
    runtimeInputs = [
      pkgs.systemd
      pkgs.util-linux
      pkgs.libnotify
    ];
    text = ''
      active() { systemctl --user is-active --quiet caffeine.service; }

      case "''${1:-toggle}" in
        run-if-off)
          shift
          (($# > 0)) || exit 2
          if active; then exit 0; fi
          exec "$@"
          ;;
        status)
          if active; then echo on; else echo off; fi
          exit 0
          ;;
        waybar)
          if active; then
            echo '{"text":"☕ ON","class":"on","tooltip":"Caffeine on: automatic locking and suspend blocked. Click to disable."}'
          else
            echo '{"text":"☕ OFF","class":"off","tooltip":"Caffeine off: normal locking and suspend. Click to enable."}'
          fi
          exit 0
          ;;
        on|off|toggle) ;;
        *) echo "Usage: caffeine [toggle|on|off|status|waybar|run-if-off COMMAND...]" >&2; exit 2 ;;
      esac

      # Serialize clicks/shortcuts. The service, not a persistent flag, owns state.
      exec 9>"''${XDG_RUNTIME_DIR:?}/caffeine.lock"
      flock 9
      action="''${1:-toggle}"
      if [[ $action == toggle ]]; then
        if active; then action=off; else action=on; fi
      fi
      if [[ $action == on ]]; then
        if ! systemctl --user start caffeine.service; then
          notify-send -u critical Caffeine "Could not acquire sleep inhibitors; Caffeine is off." || true
          exit 1
        fi
        message="On: automatic locking and suspend blocked (including lid closure)."
      else
        systemctl --user stop caffeine.service
        message="Off: normal locking and suspend restored."
      fi
      notify-send Caffeine "$message" || true
    '';
  };

  # systemd-inhibit deliberately unsets NOTIFY_SOCKET for its child. Pass it
  # explicitly so readiness is signalled only after acquiring the logind locks.
  caffeineHold = pkgs.writeShellScript "caffeine-hold" ''
    set -eu
    export NOTIFY_SOCKET="''${1:?Missing notification socket}"
    ${pkgs.systemd}/bin/systemd-notify --ready
    exec ${pkgs.coreutils}/bin/sleep infinity
  '';
  caffeineStart = pkgs.writeShellScript "caffeine-start" ''
    set -eu
    exec ${pkgs.systemd}/bin/systemd-inhibit --what=idle:sleep:handle-lid-switch --who=Caffeine --why=Keep-awake-toggle --mode=block ${caffeineHold} "''${NOTIFY_SOCKET:?Missing notification socket}"
  '';

  sunshineStart = pkgs.writeShellApplication {
    name = "sunshine-start";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      # Import only display-session variables, never the entire shell environment.
      if [[ -z ''${XDG_SESSION_TYPE:-} ]]; then
        if [[ -n ''${WAYLAND_DISPLAY:-} ]]; then
          export XDG_SESSION_TYPE=wayland
        elif [[ -n ''${DISPLAY:-} ]]; then
          export XDG_SESSION_TYPE=x11
        else
          echo "Start Sunshine inside the graphical session." >&2
          exit 1
        fi
      fi
      case "$XDG_SESSION_TYPE" in
        wayland) [[ -n ''${WAYLAND_DISPLAY:-} ]] || exit 1 ;;
        x11) [[ -n ''${DISPLAY:-} ]] || exit 1 ;;
        *) echo "Unsupported Sunshine session: $XDG_SESSION_TYPE" >&2; exit 1 ;;
      esac
      vars=()
      for name in DISPLAY WAYLAND_DISPLAY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE XAUTHORITY; do
        if [[ -v $name ]]; then
          vars+=("$name")
        fi
      done
      systemctl --user import-environment "''${vars[@]}"
      exec systemctl --user start sunshine.service
    '';
  };

  piExtensionsDir = ../dotfiles/pi/extensions;
  piLocalExtensions =
    let
      entries = builtins.readDir piExtensionsDir;
      isExtension =
        name:
        let
          kind = entries.${name};
        in
        if kind == "regular" || kind == "symlink" then
          lib.hasSuffix ".ts" name || lib.hasSuffix ".js" name
        else if kind == "directory" then
          builtins.pathExists (piExtensionsDir + "/${name}/index.ts")
          || builtins.pathExists (piExtensionsDir + "/${name}/index.js")
        else
          false;
    in
    map (name: piExtensionsDir + "/${name}") (builtins.filter isExtension (builtins.attrNames entries));

  piPromptDir = ../dotfiles/pi/prompts;
  piLocalPromptTemplates =
    let
      entries = builtins.readDir piPromptDir;
      isPrompt =
        name:
        let
          kind = entries.${name};
        in
        (kind == "regular" || kind == "symlink") && lib.hasSuffix ".md" name;
    in
    map (name: piPromptDir + "/${name}") (builtins.filter isPrompt (builtins.attrNames entries));

  piSubagentExample = "${pkgs.pi-coding-agent}/lib/node_modules/@earendil-works/pi-coding-agent/examples/extensions/subagent";

  # Keep pi-intercom and its broker runtime reproducible instead of installing
  # the npm package into Pi's mutable package store. Its only runtime dependency
  # is tsx; the broker locates this Nix-provided loader beside the extension.
  piIntercom = pkgs.stdenvNoCC.mkDerivation {
    pname = "pi-intercom";
    version = "0.17.1";

    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/pi-intercom/-/pi-intercom-0.17.1.tgz";
      hash = "sha256-aPYxJ6+XXAo2EFrOsLTwZWQNuPp//lTCFk+Al1hIS58=";
    };

    nativeBuildInputs = [
      pkgs.gnutar
      pkgs.makeWrapper
    ];

    dontUnpack = true;

    installPhase = ''
      packageDir="$out/lib/node_modules/pi-intercom"
      mkdir -p "$packageDir/node_modules" "$out/bin"
      tar -xzf "$src" -C "$packageDir" --strip-components=1
      ln -s ${pkgs.tsx}/lib/tsx "$packageDir/node_modules/tsx"
      makeWrapper ${pkgs.nodejs}/bin/node "$out/bin/pi-intercom" \
        --add-flags "${pkgs.tsx}/lib/tsx/dist/cli.mjs" \
        --add-flags "$packageDir/cli.ts"
    '';

    meta = {
      description = "Local session-to-session communication for Pi";
      homepage = "https://github.com/nicobailon/pi-intercom";
      license = pkgs.lib.licenses.mit;
      platforms = pkgs.lib.platforms.linux;
      mainProgram = "pi-intercom";
    };
  };
in
{
  imports = [
    ./audio.nix
    ./orbit.nix
  ];

  home.username = "tetra";
  home.homeDirectory = "/home/tetra";

  # The package's launchers start independent processes (including a KWin
  # variant). Keep one service owner and hide the alternative launchers.
  xdg.desktopEntries =
    lib.genAttrs
      [
        "dev.lizardbyte.app.Sunshine"
        "dev.lizardbyte.app.Sunshine.terminal"
        "dev.lizardbyte.app.Sunshine.kwin"
      ]
      (name: {
        name = "Sunshine";
        comment = "Start the managed Sunshine host (experimental portal capture on Wayland)";
        exec = lib.getExe sunshineStart;
        icon = "sunshine";
        terminal = false;
        categories = [ "Network" ];
        noDisplay = name != "dev.lizardbyte.app.Sunshine";
      })
    // {
      desktop-settings = {
        name = "Desktop Settings";
        comment = "Night light, brightness, Caffeine, displays, sound and connections";
        exec = lib.getExe desktopSettings;
        icon = "preferences-system";
        terminal = false;
        categories = [ "Settings" ];
      };
      renoise = {
        name = "Renoise";
        genericName = "Digital Audio Workstation";
        comment = "Music production and tracker DAW";
        exec = "renoise %U";
        terminal = false;
        categories = [
          "AudioVideo"
          "Audio"
        ];
      };
    };

  home.sessionPath = [
    "${config.home.homeDirectory}/.local/bin"
  ];

  # polkit-gnome installs its agent under libexec rather than bin. Expose a
  # stable per-user command for both XMonad and Hyprland session startup.
  home.file.".local/bin/polkit-agent" = {
    executable = true;
    text = ''
      #!/usr/bin/env bash
      exec ${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1 "$@"
    '';
  };

  home.pointerCursor = {
    gtk.enable = true;
    x11.enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Classic";
    size = 24;
  };

  home.sessionVariables = {
    BROWSER = "librewolf";
    EDITOR = "emacsclient";
    VISUAL = "emacsclient";
    # User plug-ins take precedence; the system profile contains the
    # Nix-managed VST/LV2/CLAP plug-ins from music-production.nix.
    VST_PATH = "/media/audio/vst:/run/current-system/sw/lib/vst";
    VST3_PATH = "/media/audio/vst3:/run/current-system/sw/lib/vst3";
    CLAP_PATH = "/media/audio/clap:/run/current-system/sw/lib/clap";
    LV2_PATH = "/media/audio/lv2:/run/current-system/sw/lib/lv2";
    LADSPA_PATH = "/media/audio/ladspa:/run/current-system/sw/lib/ladspa";
    DSSI_PATH = "/media/audio/dssi:/run/current-system/sw/lib/dssi";
    SOUND_FONT_PATH = "/media/audio/samples/soundfonts";
  };

  # Opt-in only: no WantedBy, so Caffeine is off after reboot.
  systemd.user.services.caffeine = {
    Unit = {
      Description = "Caffeine: inhibit automatic locking and suspend";
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "notify";
      NotifyAccess = "all";
      ExecStart = "${caffeineStart}";
      TimeoutStartSec = 10;
    };
  };

  home.packages = with pkgs; [
    caffeine
    desktopSettings
    sunshineStart

    # Terminal

    kitty
    procps # provides pkill
    tmux
    ripgrep
    fd
    jq
    yq
    piIntercom

    # Shared notifications
    dunst
    adwaita-icon-theme-legacy # Numix inherits these fallback icons.

    # Browsers

    librewolf
    browserpass

    # Files

    # Thunar is installed by programs.thunar in desktop.nix so its archive
    # and volume-management plug-ins are included in the same derivation.
    ranger
    sxiv

    # Editors

    emacs-pgtk
    neovim

    # Audio

    mpd
    ncmpcpp
    mpc
    cava
    spotify
    nicotine-plus
    beets

    # Video

    mpv
    davinci-resolve

    # Graphics

    gimp
    inkscape
    darktable
    rawtherapee
    krita
    blender

    # Documents

    libreoffice
    zathura
    typst
    pandoc

    # Networking

    wireshark
    nmap
    tcpdump
    qbittorrent
    simplex-chat-desktop

    # SDR

    rtl-sdr
    gqrx

    # Security

    keepassxc
    # Existing ~/.local/bin/rofipass takes precedence. On fresh installs use
    # the pinned backend for this session, without cloning code at activation.
    (pkgs.writeShellScriptBin "rofipass" ''
      if [[ ''${XDG_SESSION_TYPE:-} == wayland ]]; then
        exec ${lib.getExe pkgs.rofi-pass-wayland} "$@"
      fi
      exec ${lib.getExe pkgs.rofi-pass} "$@"
    '')

    # Misc

    yt-dlp
    rclone
  ];

  gtk = {
    enable = true;

    theme = {
      name = "Colloid-Dark";
      package = pkgs.colloid-gtk-theme;
    };

    iconTheme = {
      name = "Numix-Circle";
      package = pkgs.numix-icon-theme-circle;
    };

    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = true;
    };

    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = true;
    };
  };

  programs.git = {
    enable = true;

    settings = {
      user.name = "tetraphoz";
      user.email = "tetraphosphorus@gmail.com";
      init.defaultBranch = "main";
      pull.rebase = false;
    };
  };

  programs.zsh = {
    enable = true;

    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    historySubstringSearch.enable = true;

    history = {
      size = 100000;
      save = 100000;
      ignoreDups = true;
      share = true;
      extended = true;
    };

    shellAliases = {
      ns = "sudo nixos-rebuild switch --flake /etc/nixos#p52";
      nst = "sudo nixos-rebuild test --flake /etc/nixos#p52";
      nfu = "cd /etc/nixos && nix flake update";
      ssh = "kitty +kitten ssh";

      ".." = "cd ..";
      ll = "ls -lah";
      g = "git";
      lg = "lazygit";
      j = "just";
      v = "nvim";
    };
  };

  programs.btop = {
    enable = true;
    # GPU collection is already compiled in, but NVIDIA's NVML library needs
    # /run/opengl-driver/lib in RUNPATH. Scope this to btop, not all packages.
    package = pkgs.btop.override { cudaSupport = true; };
    # Leave settings unmanaged so in-app preferences remain writable.
  };

  programs.yazi = {
    enable = true;
    enableZshIntegration = true;
    # Quit with q to keep the selected directory in the calling shell.
    shellWrapperName = "y";
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    # Include dotfiles, but respect ignore files and never descend into .git.
    defaultCommand = "${pkgs.fd}/bin/fd --type f --hidden --exclude .git";
    fileWidgetCommand = config.programs.fzf.defaultCommand;
    changeDirWidgetCommand = "${pkgs.fd}/bin/fd --type d --hidden --exclude .git";
    fileWidgetOptions = [
      "--bind 'ctrl-/:toggle-preview'"
      "--preview '${pkgs.bat}/bin/bat --color=always --style=numbers --line-range=:200 -- {}'"
    ];
  };

  programs.browserpass.enable = true;

  programs.home-manager.enable = true;

  # Pi's Home Manager module wraps the CLI with declarative resource paths and
  # merges these defaults into settings.json at launch.
  programs.pi.coding-agent = {
    enable = true;
    rules = ''
      <pi-intercom>
      Coordinate with other local pi sessions on related codebases. Use `/skill:pi-intercom` for patterns.

      **When:** Same codebase (parallel work), reference codebase (consulting patterns), related repos (shared libraries).
      **Not when:** Unrelated codebases, trivial questions, or when you can proceed independently.
      **Principle:** Prefer `send` for notifications; use `ask` only when blocked waiting for input.
      </pi-intercom>
    '';
    settings = {
      defaultProvider = "openai";
      defaultModel = "gpt-6-luna";
    };
    extensions = piLocalExtensions ++ [ "${piIntercom}/lib/node_modules/pi-intercom/index.ts" ];
    skills = [
      ../dotfiles/pi/skills
      "${piIntercom}/lib/node_modules/pi-intercom/skills"
    ];
    promptTemplates = piLocalPromptTemplates;
  };

  services.emacs = {
    enable = true;
    package = pkgs.emacs-pgtk;

    # PGTK needs the graphical session's display environment for new frames.
    startWithUserSession = "graphical";
  };

  # A fallback daemon started by emacsclient -a '' can already own the socket.
  # Do not repeatedly load Doom just to fail; never stop the existing editor.
  systemd.user.services.emacs = {
    Unit = {
      StartLimitIntervalSec = 600;
      StartLimitBurst = 3;
    };
    Service = {
      RestartSec = 30;
      ExecCondition = pkgs.writeShellScript "emacs-server-available" ''
        if ${pkgs.coreutils}/bin/timeout --kill-after=1s 3s \
          ${config.services.emacs.package}/bin/emacsclient --socket-name=server \
          --alternate-editor=false --eval t >/dev/null 2>&1; then
          echo "An Emacs server is already running; leaving it untouched."
          exit 1
        fi
        exit 0
      '';
    };
  };

  services.mpd = {
    enable = true;

    musicDirectory = "/media/music";

    network = {
      listenAddress = "127.0.0.1";
      port = 6600;
    };

    extraConfig = ''
      audio_output {
        type "pipewire"
        name "PipeWire"
      }

      audio_output {
        type "fifo"
        name "Visualizer"
        path "/tmp/mpd.fifo"
        format "44100:16:2"
      }

      # Allow large library/queue responses without disconnecting clients (KiB).
      max_output_buffer_size "65536"

      auto_update "yes"
      restore_paused "yes"
      replaygain "album"
      filesystem_charset "UTF-8"
    '';
  };

  # User units cannot require PID 1's media.mount; skip MPD if it is absent.
  systemd.user.services.mpd.Unit.ConditionPathIsMountPoint = "/media";

  # Keep the bundled subagent extension in Pi's conventional discovery path,
  # not only on the wrapper CLI. Spawned Pi subprocesses bypass that wrapper,
  # and must discover the extension themselves to delegate recursively.
  home.file.".pi/agent/extensions/subagent".source = piSubagentExample;

  # pi.nix does not currently expose agent definitions as an option; manage
  # them in dotfiles and place them at Pi's conventional discovery location.
  home.file.".pi/agent/agents".source = ../dotfiles/pi/agents;

  home.file.".doom.d".source = ../dotfiles/doom.d;

  xdg.configFile."kitty".source = ../dotfiles/kitty;

  # Thunar's terminal helper expects an executable, not a desktop-file ID.
  xdg.configFile."xfce4/helpers.rc".text = ''
    TerminalEmulator=kitty
  '';

  xdg.configFile."mpv".source = ../dotfiles/mpv;

  xdg.configFile."dunst".source = ../dotfiles/dunst;

  xdg.configFile."ncmpcpp".source = ../dotfiles/ncmpcpp;

  # Keep Yazi's built-in previews; open images/audio in desktop applications.
  xdg.configFile."yazi/yazi.toml".text = ''
    [opener]
    edit = [
      { run = "''${EDITOR:-vi} \"$@\"", block = true, desc = "Edit", for = "unix" },
    ]
    image = [
      { run = "sxiv \"$@\"", orphan = true, desc = "Open image", for = "unix" },
    ]
    play = [
      { run = "mpv --no-terminal --force-window=yes -- \"$@\"", orphan = true, desc = "Play with mpv", for = "unix" },
    ]
    open = [
      { run = "xdg-open \"$1\"", orphan = true, desc = "Open", for = "linux" },
    ]

    [open]
    rules = [
      { mime = "text/*", use = "edit" },
      { mime = "application/json", use = "edit" },
      { mime = "image/*", use = "image" },
      { mime = "video/*", use = "play" },
      { mime = "audio/*", use = "play" },
      { mime = "application/pdf", use = "open" },
      { mime = "*/*", use = "open" },
    ]
  '';

  home.file.".local/bin/renoise" = {
    executable = true;
    text = ''
      #!/usr/bin/env bash
      exec "${config.home.homeDirectory}/Applications/Renoise/renoise" "$@"
    '';
  };

  home.stateVersion = "26.05";
}
