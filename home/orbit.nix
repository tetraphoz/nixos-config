{ pkgs, lib, ... }:

let
  tools = ../dotfiles/orbit;
  python = pkgs.python3.withPackages (
    ps: with ps; [
      numpy
      soundfile
      mido
      pillow
    ]
  );
  config = ../dotfiles/fastfetch/config.jsonc;
  studio = pkgs.writeShellApplication {
    name = "studio";
    runtimeInputs = [ pkgs.pipewire ];
    text = ''
      exec ${python}/bin/python3 -B ${tools}/studio.py "$@"
    '';
  };
  fetch = pkgs.writeShellApplication {
    name = "fetch";
    runtimeInputs = [ studio ];
    text = ''
      # Don't wrap the cassette across rows in a split terminal.
      opts=()
      columns=0
      if [[ -t 1 ]]; then
        columns=$(${pkgs.ncurses}/bin/tput cols 2>/dev/null) || columns=80
      fi
      if (( columns < 80 )); then
        opts+=(--logo none --key-width 0)
      fi
      exec ${lib.getExe pkgs.fastfetch} -c ${config} "''${opts[@]}" "$@"
    '';
  };
  orbit = pkgs.writeShellApplication {
    name = "orbit";
    runtimeInputs = with pkgs; [
      fetch
      studio
      rofi
      libnotify
      exiftool
      pipewire.jack
    ];
    text = ''
      export ORBIT_FONTS=${pkgs.ibm-plex}/share/fonts/opentype
      export ORBIT_ARDOUR=${lib.getExe pkgs.ardour}
      exec ${python}/bin/python3 -B ${tools}/orbit.py "$@"
    '';
  };
in
{
  home.packages = with pkgs; [
    orbit
    studio
    fetch
    fastfetch
    xournalpp
    drawio
    scrcpy
  ];

  xdg.configFile."fastfetch/config.jsonc".source = config;
  xdg.desktopEntries.orbit = {
    name = "Orbit";
    comment = "Projects, study, photo rolls, media and studio";
    icon = "applications-other";
    exec = lib.getExe orbit;
    categories = [ "Utility" ];
  };
}
