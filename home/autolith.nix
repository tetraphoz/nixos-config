{ pkgs, lib, ... }:
let
  src = ../dotfiles/autolith;
  model = pkgs.fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-small-q5_1.bin";
    hash = "sha256-roXkqTXXpWe9EC/lWvwWu1lb22GOEbL8dZG8CBIEEbs=";
  };
  # Keep the Lisp modules together: *load-truename* resolves store symlinks.
  modules = pkgs.runCommand "autolith-modules" { } ''
    mkdir -p "$out"
    cp ${src}/*.lisp "$out/"
    substitute ${src}/voice.lisp "$out/voice.lisp" \
      --replace-fail '@timeout@' '${pkgs.coreutils}/bin/timeout' \
      --replace-fail '@recorder@' '${pkgs.pipewire}/bin/pw-record' \
      --replace-fail '@ffmpeg@' '${pkgs.ffmpeg-headless}/bin/ffmpeg' \
      --replace-fail '@whisper@' '${pkgs.whisper-cpp}/bin/whisper-cli' \
      --replace-fail '@model@' '${model}'
  '';
  dictate = pkgs.writeShellScriptBin "autolith-dictate" ''
    exec ${pkgs.sbcl}/bin/sbcl --script ${modules}/dictate-cli.lisp "$@"
  '';
in
{
  home.packages = [ dictate ];
  home.sessionVariables = {
    AUTOLITH_TELEMETRY = "off";
    AUTOLITH_PREFER_CODEX_CONTEXT_WINDOW = "off";
  };
  xdg.configFile = lib.genAttrs [ "autolith/init.lisp" "autolith/tui.lisp" ] (name: {
    source = "${modules}/${baseNameOf name}";
  });
}
