{ pkgs, ... }:

{
  environment.pathsToLink = [ "/share/soundfonts" ];
  environment.systemPackages = with pkgs; [

    # DAWs
    ardour
    reaper

    # Drum machines
    hydrogen

    # Guitar
    guitarix

    # Synths
    surge-xt
    yoshimi
    zynaddsubfx
    cardinal
    bespokesynth
    vital
    dexed
    helm
    odin2
    synthv1
    samplv1
    drumkv1
    geonkick
    setbfree

    # Samplers
    sfizz
    decent-sampler
    pluginval

    # Free sample libraries
    soundfont-fluid
    soundfont-generaluser-gs
    soundfont-ydp-grand

    # Effects / Plugins
    calf
    lsp-plugins
    zam-plugins
    x42-plugins
    distrho-ports
    airwindows-lv2
    swh_lv2
    mda_lv2
    dragonfly-reverb
    guitarix-vst
    neural-amp-modeler-lv2

    # Windows VST compatibility
    yabridge
    yabridgectl
    wineWow64Packages.stable

    # Routing / JACK / PipeWire
    crosspipe
    qpwgraph
    patchage
    carla

    # Analysis / Editing
    audacity
    sonic-visualiser

    # Experimental / DSP
    puredata
    supercollider
    csound
  ];

  # Keep user-installed projects, samples, presets and plug-ins separate from
  # the Nix-managed system plug-ins.  The media filesystem is mounted before
  # this service runs, so these paths are available to Ardour, Reaper and
  # yabridge after boot.
  systemd.services.audio-library-setup = {
    description = "Create the audio production library layout";
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      RequiresMountsFor = [ "/media" ];
      ConditionPathIsMountPoint = "/media";
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # The library is user-writable. Never follow its links as root.
      User = "tetra";
      Group = "users";
      WorkingDirectory = "/media";
      UMask = "0002";
      ProtectSystem = "strict";
      ReadWritePaths = [ "/media" ];
      ProtectHome = true;
    };
    script = ''
      mkdir -p \
        audio \
        audio/projects \
        audio/projects/ardour \
        audio/projects/reaper \
        audio/recordings \
        audio/renders \
        audio/stems \
        audio/midi \
        audio/samples \
        audio/samples/drums \
        audio/samples/field-recordings \
        audio/samples/instruments \
        audio/samples/loops \
        audio/samples/one-shots \
        audio/samples/sfz \
        audio/samples/soundfonts \
        audio/presets \
        audio/presets/cardinal \
        audio/presets/dexed \
        audio/presets/surge-xt \
        audio/presets/vital \
        audio/impulse-responses \
        audio/vst \
        audio/vst3 \
        audio/clap \
        audio/lv2 \
        audio/ladspa \
        audio/dssi \
        audio/vst-windows

      # Use stable generation paths so package updates don't need to replace
      # links on the media drive. Never take over an existing user bank.
      link_if_absent() {
        if [[ ! -e "$2" && ! -L "$2" ]]; then
          ln -sT -- "$1" "$2"
        fi
      }
      link_soundfont() {
        local font=$1 package=$2
        local dest="audio/samples/soundfonts/$font"
        local source="/run/current-system/sw/share/soundfonts/$font"
        # Migrate only links made by the old setup, including broken ones.
        case "$(readlink -- "$dest" || true)" in
          /nix/store/*-"$package"-*/share/soundfonts/"$font") ln -sfT -- "$source" "$dest" ;;
          *) link_if_absent "$source" "$dest" ;;
        esac
      }
      link_soundfont FluidR3_GM2-2.sf2 Fluid
      link_soundfont GeneralUser-GS.sf2 soundfont-generaluser-gs
      link_soundfont YDP-GrandPiano.sf2 ydp-grand

            if [[ ! -e audio/README.md && ! -L audio/README.md ]]; then
              cat > audio/README.md <<'EOF'
      # Audio library

      - `projects/` — Ardour and Reaper sessions
      - `recordings/` — raw takes and field recordings
      - `samples/` — drums, loops, one-shots, instruments and soundfonts
      - `presets/` — synth and effect presets
      - `renders/` and `stems/` — exported audio
      - `impulse-responses/` — cabinet, room and convolution responses
      - `vst-windows/` — Windows VST2/VST3 plug-ins for yabridge
      - `vst/`, `vst3/`, `clap/`, `lv2/` — user-installed Linux plug-ins

      Nix-managed plug-ins are available through `/run/current-system/sw/lib` and
      are included in the VST/LV2/CLAP environment paths.

      For Windows plug-ins:

          yabridgectl add /media/audio/vst-windows
          yabridgectl sync
      EOF
            fi
    '';
  };
}
