"""Studio entry point. Keep the status path cheap enough for Fastfetch."""

import argparse
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import tempfile

MEDIA = Path("/media")


def clock():
    # Metadata is policy, not the actual negotiated block of every running node.
    try:
        reply = subprocess.run(
            ["pw-metadata", "-n", "settings", "0"],
            capture_output=True,
            text=True,
            timeout=1,
            check=True,
        )
    except (OSError, subprocess.SubprocessError):
        return "PipeWire offline"
    fields = dict(re.findall(r"key:'clock\.([\w-]+)' value:'(\d+)'", reply.stdout))

    def value(key):
        return int(fields.get("force-" + key, 0)) or int(fields.get(key, 0))

    rate, frames = value("rate"), value("quantum")
    if not rate or not frames:
        return "PipeWire · clock unknown"
    policy = (
        "forced"
        if any(int(fields.get(k, 0)) for k in ("force-rate", "force-quantum"))
        else "default"
    )
    return f"{rate / 1000:g} kHz · {frames}f · {frames * 1000 / rate:.2f} ms ({policy})"


def destination(path, name):
    # A custom export path is useful on a laptop with the library disconnected.
    if path is None or Path(path).resolve().is_relative_to(MEDIA):
        if not MEDIA.is_mount():
            raise ValueError("/media is not mounted; use --out NEW_DIRECTORY elsewhere")
    if path is not None:
        folder = Path(path).absolute()
        folder.mkdir(mode=0o700)  # Never reuse an existing directory or symlink.
        return folder
    root = MEDIA / "audio/projects/Ember"
    root.mkdir(parents=True, exist_ok=True)
    return Path(tempfile.mkdtemp(prefix=name + "-", dir=root))


def main():
    parser = argparse.ArgumentParser(
        prog="studio", description="Ember  /  offline sketchbook and sampler"
    )
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("status", help="show PipeWire clock policy (read-only)")
    sketch = sub.add_parser("sketch", help="render an original eight-bar session")
    sketch.add_argument(
        "--key",
        default="D",
        type=str.upper,
        help="minor tonic, C through B using sharps",
    )
    flip = sub.add_parser(
        "flip", help="chop a loop into an SFZ kit with two MIDI patterns"
    )
    flip.add_argument("source", type=Path)
    flip.add_argument("--slices", type=int, choices=[8, 16, 32, 64], default=16)
    for cmd in [sketch, flip]:
        cmd.add_argument(
            "--out", type=Path, help="new folder (default: /media/audio/projects/Ember)"
        )
        cmd.add_argument("--bpm", type=int, default=96, help="60–200, default 96")
        cmd.add_argument(
            "--seed", type=int, help="repeatable variation; random by default"
        )
    args = parser.parse_args()
    if not args.command:
        if os.getenv("WAYLAND_DISPLAY") or os.getenv("DISPLAY"):
            os.execlp("orbit", "orbit", "studio")
        parser.print_help()
        return
    if args.command == "status":
        print(clock())
        return
    os.environ["OPENBLAS_NUM_THREADS"] = "1"
    import groove

    if not 60 <= args.bpm <= 200:
        parser.error("BPM must be between 60 and 200")
    seed = args.seed if args.seed is not None else secrets.randbits(32)
    if not 0 <= seed < 2**32:
        parser.error("seed must be an unsigned 32-bit integer")
    if args.command == "sketch":
        if args.key not in groove.KEYS:
            parser.error("choose a key: " + " ".join(groove.KEYS))
        out = destination(args.out, f"{args.key}m-{args.bpm}-{seed}")
        groove.render(out, args.bpm, args.key, seed)
    else:
        if not args.source.is_file():
            parser.error("choose a local audio file")
        out = destination(args.out, f"Chop-{args.bpm}-{seed}")
        groove.flip(args.source, out, args.slices, args.bpm, seed)
    print(f"Ember   /   {args.bpm} BPM   /   seed {seed}\n{out}")
    if sys.stdout.isatty():
        print(
            "Open Ember.rpp or play Preview.wav."
            if args.command == "sketch"
            else "Load Chop.sfz in sfizz. Try Grid.mid and Flip.mid."
        )


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, RuntimeError) as error:
        sys.exit(f"studio: {error}")
