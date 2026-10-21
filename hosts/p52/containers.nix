{ pkgs, ... }:

{
  virtualisation.docker.enable = true;

  virtualisation.libvirtd.enable = true;

  # The default NAT network belongs to the system daemon, not qemu:///session.
  environment.variables.LIBVIRT_DEFAULT_URI = "qemu:///system";

  programs.virt-manager.enable = true;

  environment.systemPackages = with pkgs; [
    docker-compose

    podman
    podman-compose

    qemu
  ];

  users.users.tetra.extraGroups = [
    "docker"
    "libvirtd"
  ];
}
