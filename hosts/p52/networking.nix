{ pkgs, ... }:

{
  # Hostname
  networking.hostName = "tetraphz";

  # Network management
  networking.networkmanager = {
    enable = true;
  };

  # Keep DHCP DNS and Tailscale split DNS synchronized when roaming between APs.
  services.resolved.enable = true;

  # Authenticate once with `sudo tailscale up`; keep auth keys out of Nix.
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  # Manage Thunderbolt authorization for docks and other peripherals.
  services.hardware.bolt.enable = true;

  # Enable wireless firmware
  hardware.enableRedistributableFirmware = true;

  # Enable firewall
  networking.firewall = {
    enable = true;

    # SSH is key-only; Sunshine is restricted to Tailscale below.
    allowedTCPPorts = [
      2222
      45013 # SimpleX
    ];

    # Sunshine's Moonlight/web UI ports must be reachable through the tailnet,
    # but not through LAN or public interfaces.
    interfaces.tailscale0 = {
      allowedTCPPorts = [
        47984
        47989
        47990
        48010
        # Separate P52 Steam 90 Hz host (base port 48189).
        48184
        48189
        48190
        48210
      ];
      allowedUDPPorts = [
        47998
        47999
        48000
        48002
        48010
        48198
        48199
        48200
        48202
        48210
      ];
    };
  };

  # SSH access
  services.openssh = {
    enable = true;
    ports = [ 2222 ];

    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # Bluetooth
  hardware.bluetooth = {
    enable = true;
  };

  services.blueman.enable = true;

  # Networking utilities
  environment.systemPackages = with pkgs; [
    networkmanagerapplet

    iw
    wirelesstools

    ethtool

    tcpdump
    nmap

    curl
    wget

    traceroute
    mtr

    dnsutils
    speedtest-cli
  ];
}
