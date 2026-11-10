{
  config,
  lib,
  pkgs,
  ...
}:

let
  presets = ../dotfiles/easyeffects/output;
in
{
  services.easyeffects.enable = true;

  # Do not force a speaker preset on startup: headphones share the Scarlett.
  # EasyEffects keeps the last selection and its writable per-device rules.
  systemd.user.services.easyeffects.Unit = {
    Wants = [
      "pipewire.service"
      "pipewire-pulse.service"
    ];
    After = [
      "pipewire.service"
      "pipewire-pulse.service"
    ];
  };

  # Retain immutable baselines separately, not over the application's writable
  # presets. Existing files (including symlinks) and GUI edits always win.
  xdg.dataFile."easyeffects-baselines/output".source = presets;
  home.activation.seedEasyEffectsPresets =
    lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "linkGeneration" ]
      ''
        preset_dir=${lib.escapeShellArg "${config.xdg.dataHome}/easyeffects/output"}
        for source in ${presets}/*.json; do
          target="$preset_dir/''${source##*/}"
          if [[ ! -e "$target" && ! -L "$target" ]]; then
            run ${pkgs.coreutils}/bin/install -Dm644 "$source" "$target"
          fi
        done
      '';
}
