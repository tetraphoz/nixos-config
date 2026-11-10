{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # Version control
    git
    git-lfs
    gh
    lazygit
    delta

    # Shell utilities
    ripgrep
    fd
    fzf
    bat
    eza
    tree
    jq
    yq
    zoxide
    yazi
    plocate
    ncdu
    dust
    duf
    procs
    ouch
    hyperfine
    watchexec
    xh
    just

    # Build tools
    gcc
    clang
    llvm
    gnumake
    cmake
    ninja
    pkg-config
    libtool

    # Languages
    rustup
    rust-analyzer

    python3
    uv
    basedpyright
    typescript

    php
    phpPackages.composer

    go
    gopls
    nil
    gnuplot
    pre-commit

    # Nix workflow and linting
    nix-output-monitor
    nix-tree
    nix-inspect
    nurl
    nvd
    nix-index
    statix
    deadnix

    # Hetzner/NixOS infrastructure administration
    opentofu
    hcloud
    nixos-anywhere
    sops
    age

    jdk17
    kotlin
    # Temporarily disabled: upstream download from edgedl.me.gvt1.com times out.
    # android-studio
    android-tools

    # AI
    aider-chat

    # Databases
    sqlite
    postgresql

    # Networking
    curl
    wget
    openssh
    nmap

    # Documentation
    man-pages
    man-pages-posix
    pandoc

    # Language servers
    ccls
  ];

  programs = {
    nh = {
      enable = true;
      flake = "/etc/nixos";
      # Keep the existing NixOS GC policy; no competing nh cleanup timer.
      clean.enable = false;
    };
    direnv = {
      enable = true;
      nix-direnv.enable = true;
    };
  };

}
