# NixOS configuration docs

This directory documents the flake and the `p52` host. The configuration is
personal and hardware-specific; use the host modules as the source of truth
when details here drift.

## Guides

- [Configuration map](configuration.md) — flake outputs, module responsibilities,
  packages, and hardware-specific overrides.
- [Operating the system](operations.md) — validate, test, rebuild, update,
  roll back, and troubleshoot the main services.
- [Nix tools](nix-tools.md) — Awesome Nix findings, closure/config inspection,
  fetcher maintenance, and nh defaults.
- [Thermals and minimal VR](performance-tuning.md) — measured fan diagnosis,
  Emacs restart-loop safeguards, throttled/undervolting constraints, and a
  conservative Quest 3 trial plan.

The repository's [README.org](../README.org) has a shorter project overview and
dotfiles notes.
