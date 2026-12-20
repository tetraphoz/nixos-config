{
  description = "tetraphz";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    autolith.url = "github:lambda-symbolics/autolith/v0.77.1";
    pi.url = "github:lukasl-dev/pi.nix";
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      autolith,
      pi,
      ...
    }:
    let
      system = "x86_64-linux";
      homeModules = [
        { home.file.".local/bin/autolith".source = "${autolith.packages.${system}.default}/bin/autolith"; }
        ./home/autolith.nix
        pi.homeModules.default
        ./home/tetra.nix
        ./home/xmonad.nix
        ./home/hyprland.nix
      ];
      overlays = [
        pi.overlays.default

        # REAPER update and the P52's Validity fingerprint stack.
        (final: prev: {
          # Use the upstream Linux x86_64 release until the pinned nixpkgs
          # branch catches up. Update the version, URL, and archive hash together.
          reaper = prev.reaper.overrideAttrs (_: {
            version = "7.80";
            src = final.fetchurl {
              url = "https://www.reaper.fm/files/7.x/reaper780_linux_x86_64.tar.xz";
              hash = "sha256-lfngCTNZdBQw/hUraVU4+wihBt8FIzPs7CBWI5yNXGc=";
            };
          });

          # D-Bus activation must use the store path, not /usr/lib.
          open-fprintd-p52 = prev.open-fprintd.overrideAttrs (old: {
            postInstall = (old.postInstall or "") + ''
              substituteInPlace $out/share/dbus-1/system-services/net.reactivated.Fprint.service \
                --replace-fail /usr/lib/open-fprintd $out/lib/open-fprintd
            '';
          });

          python-validity = final.python3Packages.buildPythonPackage rec {
            pname = "python-validity";
            version = "0.15";
            format = "setuptools";

            src = final.fetchFromGitHub {
              owner = "uunicorn";
              repo = "python-validity";
              rev = version;
              hash = "sha256-RflX7e6nd11pSg8mh3mjZiVGNUSdox/SKXHR4W+PhMs=";
            };

            nativeBuildInputs = with final; [
              gobject-introspection
              makeWrapper
              wrapGAppsNoGuiHook
            ];

            propagatedBuildInputs = with final.python3Packages; [
              cryptography
              dbus-python
              pygobject3
              pyusb
              pyyaml
            ];

            postInstall = ''
              install -D -m 0644 etc/python-validity/dbus-service.yaml \
                $out/etc/python-validity/dbus-service.yaml
              install -D -m 0644 dbus_service/io.github.uunicorn.Fprint.conf \
                $out/share/dbus-1/system.d/io.github.uunicorn.Fprint.conf
              install -D -m 0644 debian/python3-validity.service \
                $out/lib/systemd/system/python3-validity.service
              install -D -m 0644 debian/python3-validity.udev \
                $out/lib/udev/rules.d/40-python3-validity.rules
              substituteInPlace $out/lib/udev/rules.d/40-python3-validity.rules \
                --replace-fail /bin/systemctl ${final.systemd}/bin/systemctl
              install -D -m 0644 LICENSE $out/share/licenses/python-validity/LICENSE
              install -D -m 0644 README.md $out/share/doc/python-validity/README.md
            '';

            dontWrapGApps = true;
            makeWrapperArgs = [ "\${gappsWrapperArgs[@]}" ];

            # Upstream installs the D-Bus entry point as data, so wrap it explicitly.
            postFixup = ''
              wrapPythonProgramsIn "$out/lib/python-validity" "$out ''${pythonPath[*]}"
            '';

            meta = {
              description = "Validity fingerprint sensor DBus driver";
              homepage = "https://github.com/uunicorn/python-validity";
              license = final.lib.licenses.mit;
              platforms = final.lib.platforms.linux;
            };
          };
        })

        # Keep WiVRn and its bundled Monado sources aligned with release 26.9
        # until the pinned nixpkgs branch provides a compatible package.
        (
          final: prev:
          let
            wivrnSrc = final.fetchFromGitHub {
              owner = "WiVRn";
              repo = "WiVRn";
              rev = "v26.9";
              hash = "sha256-/kXgbku/4EeYY5YTwtY71csgxOP8bRACLqOvKXolg5g=";
            };
            monadoSrc = final.fetchFromGitLab {
              domain = "gitlab.freedesktop.org";
              owner = "monado";
              repo = "monado";
              rev = "f037264d23e2472a444a157370647fcd601ed81b";
              hash = "sha256-exHbecudAy57szL7kut7/fBYCoekEs3riZzhMtFWS/c=";
            };
            monado = final.applyPatches {
              src = monadoSrc;
              postPatch = ''
                ${wivrnSrc}/patches/apply.sh ${wivrnSrc}/patches/monado/*
              '';
            };
          in
          {
            wivrn = prev.wivrn.overrideAttrs (old: {
              version = "26.9";
              src = wivrnSrc;
              inherit monado;

              # Keep the nixpkgs build flags, but point the release metadata and
              # vendored Monado path at the matching 26.9 sources.
              cmakeFlags = map (
                flag: builtins.replaceStrings [ "v26.6.2" (toString old.monado) ] [ "v26.9" (toString monado) ] flag
              ) old.cmakeFlags;
            });
          }
        )
      ];
      pkgs = import nixpkgs {
        inherit system overlays;
        config.allowUnfree = true;
      };
    in
    {
      formatter.${system} = pkgs.nixfmt;

      # Desktop commands are mocked: safe to run in a headless Nix sandbox.
      checks.${system} = {
        orbit =
          let
            python = pkgs.python3.withPackages (
              ps: with ps; [
                numpy
                soundfile
                mido
                pillow
              ]
            );
          in
          pkgs.runCommand "orbit-tests" { } ''
            export PYTHONPATH=${./dotfiles/orbit}
            export ORBIT_FONTS=${pkgs.ibm-plex}/share/fonts/opentype
            export OPENBLAS_NUM_THREADS=1
            ${python}/bin/python3 -B ${./tests/test_orbit.py}
            touch "$out"
          '';

        session-helpers =
          let
            host = self.nixosConfigurations.p52.config;
            home = self.homeConfigurations.tetra.config;
            caffeine = pkgs.lib.findSingle (
              p: p.name or "" == "caffeine"
            ) (throw "missing caffeine") (throw "duplicate caffeine") home.home.packages;
            caffeineStart = pkgs.lib.head home.systemd.user.services.caffeine.Service.ExecStart;
            sunshineSession = host.systemd.user.services.sunshine.serviceConfig.ExecStart;
            sunshineStart = home.xdg.desktopEntries."dev.lizardbyte.app.Sunshine".exec;
          in
          pkgs.runCommand "session-helper-tests" { nativeBuildInputs = [ pkgs.python3 ]; } ''
            python3 ${./tests/test_caffeine.py} ${pkgs.lib.getExe caffeine}
            python3 ${./tests/test_caffeine_readiness.py} ${caffeineStart}
            python3 ${./tests/test_sunshine_launchers.py} ${sunshineSession} ${sunshineStart}

            mkdir -p tests dotfiles/waybar
            cp ${./tests/test_waybar_weather.py} tests/test_waybar_weather.py
            cp ${./dotfiles/waybar/weather.py} dotfiles/waybar/weather.py
            python3 tests/test_waybar_weather.py
            touch "$out"
          '';

        sunshine-helpers =
          pkgs.runCommand "sunshine-helper-tests"
            {
              nativeBuildInputs = with pkgs; [
                bash
                jq
                python3
                shellcheck
              ];
            }
            ''
              shellcheck ${./dotfiles/hypr/steam90} ${./dotfiles/hypr/virtual-output}
              bash -n ${./dotfiles/hypr/steam90}
              bash -n ${./dotfiles/hypr/virtual-output}
              python3 ${./dotfiles/hypr}/tests/test_steam90.py
              touch "$out"
            '';

        desktop-helpers =
          pkgs.runCommand "desktop-helper-tests"
            {
              nativeBuildInputs = with pkgs; [
                bash
                jq
                python3
                shellcheck
              ];
            }
            ''
              shellcheck ${./dotfiles/hypr/layout} ${./dotfiles/hypr/keybinds}
              bash -n ${./dotfiles/hypr/layout}
              bash -n ${./dotfiles/hypr/keybinds}
              shellcheck ${./dotfiles/desktop-settings}
              cp ${./dotfiles/hypr/which-key.json} menu.yaml
              # Traverse submenus and quit before connecting to a compositor.
              ${pkgs.wlr-which-key}/bin/wlr-which-key "$PWD/menu.yaml" --initial-keys 'c n BackSpace p Escape'
              python3 ${./tests/test_desktop_settings.py} ${./dotfiles/desktop-settings} "$PWD/menu.yaml"
              python3 ${./dotfiles/hypr}/tests/test_desktop.py
              touch "$out"
            '';
      };

      nixosConfigurations.p52 = nixpkgs.lib.nixosSystem {
        inherit system;

        modules = [
          ./hosts/p52/configuration.nix

          home-manager.nixosModules.home-manager

          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "hm-backup";
              users.tetra.imports = homeModules;
            };
          }

          {
            nixpkgs.overlays = overlays;
          }
        ];
      };

      # Keep both window-manager setups active in the standalone output too.
      homeConfigurations.tetra = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = homeModules;
      };
    };
}
