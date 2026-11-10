{ pkgs, ... }:

{
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;

    alsa = {
      enable = true;
      support32Bit = true;
    };

    pulse.enable = true;
    jack.enable = true;

    wireplumber.enable = true;

    # Prefer 96 kHz for the Scarlett and high-rate playback. Lower-rate sources
    # are resampled; this is not a quality upgrade for 44.1/48 kHz recordings.
    # 128 / 96000 = 1.33 ms per graph block, not round-trip latency.
    extraConfig.pipewire."10-audio-clock" = {
      "context.properties" = {
        "default.clock.rate" = 96000;
        "default.clock.allowed-rates" = [ 96000 ];
        "default.clock.quantum" = 128;
        "default.clock.min-quantum" = 32;
        "default.clock.max-quantum" = 2048;
      };
    };

    # JACK clients otherwise may request a larger default graph quantum.
    # Individual DAWs or PIPEWIRE_LATENCY can still override this request.
    extraConfig.jack."10-recording-latency" = {
      "jack.properties"."node.latency" = "128/96000";
    };
  };

  # Realtime scheduling for audio work
  security.pam.loginLimits = [
    {
      domain = "@audio";
      type = "-";
      item = "memlock";
      value = "unlimited";
    }
    {
      domain = "@audio";
      type = "-";
      item = "rtprio";
      value = "95";
    }
    {
      domain = "@audio";
      type = "-";
      item = "nice";
      value = "-20";
    }
  ];

  environment.systemPackages = with pkgs; [
    pavucontrol
    pipewire.jack # Provides pw-jack for applications that need explicit PipeWire-JACK loading.
    qjackctl
    crosspipe
    easyeffects
    mpc
  ];
}
