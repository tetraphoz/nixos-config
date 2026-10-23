{
  lib,
  pkgs,
  ...
}:

let
  # WiVRn launches this wrapper for WayVR. NixOS's nvidia-offload is the
  # equivalent of prime-run; gamemoderun then starts WayVR with GameMode active.
  wayvrPrimeGamemode = pkgs.writeShellScriptBin "wayvr-prime-gamemode" ''
    exec /run/current-system/sw/bin/nvidia-offload \
      ${pkgs.gamemode}/bin/gamemoderun \
      ${lib.getExe pkgs.wayvr} "$@"
  '';
in
{
  # WiVRn is the OpenXR runtime/streaming server.  WayVR is launched by
  # WiVRn when a headset connects, so it appears in the headset as the
  # desktop environment/overlay application.
  services.wivrn = {
    enable = true;
    autoStart = true;
    openFirewall = true;

    # Allow the server to use asynchronous reprojection.  The module creates
    # the narrowly-scoped CAP_SYS_NICE wrapper required for this.
    highPriority = true;

    # Steam games run inside pressure-vessel.  Importing the OpenXR runtime
    # makes WiVRn and its xrizer/OpenComposite compatibility layer visible to
    # those games.
    steam = {
      enable = true;
      importOXRRuntimes = true;
    };

    # Build WiVRn with NVENC support; the Quadro P2000 can provide hardware
    # H.264/H.265 encoding without using the CPU for every frame.
    package = pkgs.wivrn.override { cudaSupport = true; };

    config = {
      enable = true;
      json = {
        # The NixOS module converts the package in this list to its absolute
        # executable path in WiVRn's generated JSON configuration.
        application = [ wayvrPrimeGamemode ];
        # Conservative baseline for the 4 GiB mobile P2000. Use WiVRn 26.9's
        # singular encoder schema; resolution/refresh are headset settings.
        # Prefer 8-bit surfaces over the 10-bit mode seen in previous sessions.
        encoder = {
          encoder = "nvenc";
          codec = "h265";
        };
        "bit-depth" = 8;
      };
    };
  };

  # GPU render-node access is needed by WiVRn/WayVR.  `video` is already
  # present in the host user configuration; keep `render` explicit here.
  users.users.tetra.extraGroups = [ "render" ];
}
