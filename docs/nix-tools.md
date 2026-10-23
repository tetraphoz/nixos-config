# Useful additions from Awesome Nix

Reviewed the actual [Awesome Nix list](https://github.com/nix-community/awesome-nix)
and upstream projects against this flake's pinned packages. The aim is better
inspection and maintenance, not another deployment framework or background
service. No new flake inputs or dependency-pin updates were needed.

## Added

| Tool | Why it fits | Cost / boundary |
| --- | --- | --- |
| [nix-tree](https://github.com/utdemir/nix-tree) | Interactive closure/dependency inspection for the large desktop/audio/VR profile. | On-demand; closure size is not necessarily reclaimable space. |
| [nix-inspect](https://github.com/bluskript/nix-inspect) | Browse merged system/Home Manager configuration attributes. | Complementary discovery, not listed in the fetched Awesome Nix list. Evaluating a large flake can consume CPU/RAM. |
| [nurl](https://github.com/nix-community/nurl) | Generate fetcher expressions/hashes when intentionally maintaining Validity, WiVRn/Monado, or other overrides. | Fetches sources; a correct hash is not an upstream trust or compatibility check. |

These live in `hosts/p52/development.nix`. Their pinned versions are nix-tree
0.8.0, nix-inspect 0.1.2, and nurl 0.4.0. No daemon is enabled by installing
them. CLI smoke checks passed; nix-inspect's worker also displayed a small
fixture expression in an isolated terminal. A full interactive tour of the
host configuration is not a performance benchmark.

Inspect the running system's dependency graph without rebuilding it:

```bash
nix-tree /run/current-system
```

Use `?` for help, `/` for search, `w` for why-depends, and `s` to change sorting.
Avoid treating apparent large dependencies as safe deletion targets; shared
store paths and GC roots matter.

Browse this flake:

```bash
nix-inspect --path /etc/nixos
```

Enter **Root**, then `nixosConfigurations.p52.config` for the merged host;
`homeConfigurations.tetra.config` is the standalone user configuration. The
initial screen contains bookmarks/recents, not necessarily the loaded root.
Use only trusted expressions: Nix evaluation can fetch dependencies or trigger
import-from-derivation. The pinned nix-inspect worker uses its own Nix library
version; it does not replace the system Nix CLI.

`nurl URL REV` produces a fetcher expression for a deliberate upstream revision.
Review the expression and build result; don't automatically update pins from
its output. WiVRn and patched Monado must remain compatible.

## Improved existing nh integration

The NixOS `programs.nh` module now sets `NH_FLAKE=/etc/nixos`, replacing the
bare package declaration. Use **`-H p52`** explicitly because the running
hostname is not the flake output name:

```bash
nh os build -H p52 -- --no-update-lock-file
```

This builds without activation. While imported helpers are still untracked,
use `path:/etc/nixos` explicitly so Git-flake filtering does not omit them:

```bash
nh os build -H p52 path:/etc/nixos -- --no-update-lock-file
```

`switch`, `test`, and `boot` remain explicit live deployment operations;
existing `ns`/`nst` aliases are unchanged. No `nh clean` timer is enabled: the
existing weekly, 30-day NixOS garbage-collection policy remains authoritative.
See [nh 4.4.2](https://github.com/nix-community/nh/blob/v4.4.2/docs/README.md).

## Worth considering later

- **[nix-index-database](https://github.com/nix-community/nix-index-database)
  plus [comma](https://github.com/nix-community/comma):** lightweight binary
  discovery and explicitly running occasional utilities. The binary-only index
  is much smaller than the full file index. Prebuilt indexes follow unstable,
  not this exact release pin—even when their Nixpkgs input follows ours. They
  require another pinned source/input or maintaining a local index. Comma runs
  downloaded code as your user; it is not an application sandbox. Deferred.
- **[nix-search-tv](https://github.com/3timeslazy/nix-search-tv):** fzf-based
  package/option search. Overlaps with nh's search and adds downloaded metadata;
  do not steal `ns`, which already activates the system in this setup.
- **[nix-diff](https://github.com/Gabriella439/nix-diff):** explains derivation
  differences when an overlay unexpectedly rebuilds much of the system.
  Complementary to installed `nvd`, but not needed for every rebuild.
- **[Noogle](https://noogle.dev/):** useful Nix-library API search with no local
  daemon or package installation.

Avoid automatic cleanup, indiscriminate clipboard/history collection, new
power-management daemons, and compositor plugin inputs merely for novelty.
The native Hyprland layouts and existing Wofi/jq tools already support the
new workflow documented in [the Hyprland guide](../dotfiles/hypr/README.md).
