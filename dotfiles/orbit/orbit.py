"""Orbit: local, on-demand pickers shared by XMonad and Hyprland."""

import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from studio import MEDIA, clock

HOME = Path.home()
SKIP = {
    "node_modules",
    "target",
    "build",
    "dist",
    "__pycache__",
    "venv",
    "vendor",
    "sync",
    "backups",
}
DESKS = {
    "code": ("Projects", "emacs"),
    "study": ("Campus", "xournalpp"),
    "shelf": ("Bookshelf", "calibre"),
    "rolls": ("Photo rolls", "darktable"),
    "cinema": ("Screening room", "mpv"),
    "studio": ("Tape studio", "ardour"),
    "play": ("Games & Quest", "steam"),
    "fetch": ("System card", "kitty"),
}


def pick(prompt, labels, *, icons=None, message=None):
    if not labels:
        raise ValueError(f"{prompt}: no matching items. Is /media mounted?")
    args = [
        "rofi",
        "-dmenu",
        "-i",
        "-no-custom",
        "-no-sidebar-mode",
        "-no-markup-rows",
        "-matching",
        "fuzzy",
        "-format",
        "i",
        "-p",
        prompt,
    ]
    if message:
        args += ["-mesg", message]
    if icons:
        args += [
            "-show-icons",
            "-theme-str",
            """
          listview { columns: 2; lines: 4; spacing: 6px; }
          element { padding: 17px 16px; }
          element-icon { size: 34px; }
        """,
        ]
    else:
        args += ["-no-show-icons"]
    # Row text is never parsed as a command or as a path. Rofi returns an index
    # into this snapshot, even when two files have identical display names.
    rows = []
    for index, label in enumerate(labels):
        row = "".join(c if c.isprintable() else " " for c in label)
        if icons:
            row += "\0icon\x1f" + icons[index]
        rows.append(row)
    reply = subprocess.run(
        args, input="\n".join(rows) + "\n", text=True, stdout=subprocess.PIPE
    )
    if reply.returncode == 1:
        raise SystemExit(0)
    result = reply.stdout.strip()
    if reply.returncode or not result.isdecimal() or int(result) >= len(rows):
        raise ValueError("Invalid picker reply")
    return int(result)


def launch(*argv):
    os.execvp(argv[0], argv)


def actions(title, options, message=None):
    i = pick(title, list(options), message=message)
    launch(*list(options.values())[i])


def walk(roots):
    mounted = MEDIA.is_mount()
    for root in roots:
        if root.is_relative_to(MEDIA) and not mounted:
            continue
        if root.is_symlink() or not root.is_dir():
            continue
        for directory, dirs, files in os.walk(root):
            path = Path(directory)
            repo = ".git" in dirs or ".git" in files
            dirs[:] = sorted(
                d
                for d in dirs
                if not d.startswith(".")
                and d not in SKIP
                and not (path / d).is_symlink()
            )
            yield path, repo, files


def files(roots, extensions):
    return [
        path / name
        for path, _, names in walk(roots)
        for name in sorted(names)
        if not name.startswith(".")
        and Path(name).suffix.lower() in extensions
        and not (path / name).is_symlink()
        and (path / name).is_file()
    ]


def choose_path(title, paths):
    labels = [
        f'{p.name}    ·    {str(p.parent).replace(str(HOME), "~", 1)}' for p in paths
    ]
    path = paths[pick(title, labels)]
    if (
        path.is_symlink()
        or not path.exists()
        or (path.is_relative_to(MEDIA) and not MEDIA.is_mount())
    ):
        raise ValueError("Selection no longer available")
    return str(path)


def code():
    roots = [
        HOME / "gh",
        HOME / "ss",
        HOME / "AndroidStudioProjects",
        MEDIA / "dev",
        MEDIA / "work",
        MEDIA / "uni",
    ]
    paths = [Path("/etc/nixos")]
    paths += [path for path, repo, _ in walk(roots) if repo]
    project = choose_path("Projects", paths)
    actions(
        "Open project",
        {
            "Doom Emacs   /   Dired": ["emacsclient", "-c", "-a", "", project],
            "Kitty   /   shell": ["kitty", "--directory", project],
            "Yazi   /   files": ["kitty", "-e", "yazi", project],
            "Thunar   /   files": ["thunar", project],
        },
    )


def read(study):
    types = {".pdf": "zathura", ".epub": "ebook-viewer", ".djvu": "zathura"}
    if study:
        roots = [MEDIA / "uni", MEDIA / "work", HOME / "Documents"]
        types.update(
            {
                ".xopp": "xournalpp",
                ".drawio": "drawio",
                ".org": "emacsclient",
                ".tex": "emacsclient",
                ".typ": "emacsclient",
            }
        )
    else:
        roots = [MEDIA / name for name in ("books", "estante", "spirulais", "insight")]
    path = choose_path("Campus" if study else "Bookshelf", files(roots, types))
    viewer = types[Path(path).suffix.lower()]
    if viewer == "emacsclient":
        launch(viewer, "-c", "-a", "", path)
    launch(viewer, path)


def rolls():
    import proof

    paths = [
        p
        for p, _, names in walk([MEDIA / "pics", HOME / "Pictures"])
        if any(Path(name).suffix.lower() in proof.PICTURES for name in names)
    ]
    folder = Path(choose_path("Photo rolls", paths))
    photos = proof.frames(folder)
    pages = [
        f"Contact sheet    {i + 1:03} – {min(i + proof.PAGE, len(photos)):03}"
        for i in range(0, len(photos), proof.PAGE)
    ]
    index = pick("Light table", pages + ["Open in darktable", "Browse in Thunar"])
    if index == len(pages):
        launch("darktable", str(folder))
    if index > len(pages):
        launch("thunar", str(folder))
    with tempfile.TemporaryDirectory(prefix="orbit-proof-") as tmp:
        output = Path(tmp) / "Contacts.jpg"
        proof.sheet(folder, photos, index + 1, output, Path(os.environ["ORBIT_FONTS"]))
        subprocess.run(["sxiv", "-p", "-s", "f", str(output)], check=True)


def studio():
    tools = {
        "New sketch    /    stems + MIDI + REAPER": [
            "kitty",
            "--hold",
            "-e",
            "studio",
            "sketch",
        ],
        "Chop a loop    /    SFZ + MIDI": "chop",
        "Resume a session": "resume",
        "REAPER    /    JACK": ["pw-jack", "reaper"],
        "Ardour    /    JACK": ["pw-jack", os.environ["ORBIT_ARDOUR"]],
        "Renoise    /    JACK": ["pw-jack", "renoise"],
        "Guitarix    /    JACK": ["pw-jack", "guitarix"],
        "Patchbay    /    qpwgraph": ["qpwgraph"],
        "Graph load & errors    /    pw-top": ["kitty", "-e", "pw-top"],
    }
    index = pick(
        "Tape studio",
        list(tools),
        message=clock() + "   ·   policy, not round-trip latency",
    )
    action = list(tools.values())[index]
    if action == "chop":
        samples = files(
            [
                MEDIA / "audio/samples",
                MEDIA / "audio/renders",
                MEDIA / "audio/projects/Ember",
            ],
            {".wav", ".flac", ".aiff", ".aif"},
        )
        launch("kitty", "--hold", "-e", "studio", "flip", choose_path("Loop", samples))
    elif action == "resume":
        apps = {
            ".rpp": "reaper",
            ".ardour": os.environ["ORBIT_ARDOUR"],
            ".xrns": "renoise",
        }
        path = choose_path(
            "Sessions", files([MEDIA / "audio/projects", HOME / "Documents"], apps)
        )
        launch("pw-jack", apps[Path(path).suffix.lower()], path)
    else:
        launch(*action)


def main():
    parser = argparse.ArgumentParser(
        prog="orbit", description="Orbit  /  P52 workspace launcher"
    )
    parser.add_argument("desk", choices=DESKS, nargs="?")
    desk = parser.parse_args().desk
    if not (os.getenv("DISPLAY") or os.getenv("WAYLAND_DISPLAY")):
        raise ValueError("Start Orbit in XMonad or Hyprland")
    if not desk:
        labels, icons = zip(*DESKS.values())
        desk = list(DESKS)[pick("Orbit", labels, icons=icons)]
    if desk == "code":
        code()
    elif desk in ("shelf", "study"):
        read(desk == "study")
    elif desk == "rolls":
        rolls()
    elif desk == "cinema":
        movies = files(
            [MEDIA / "vids", HOME / "Videos"], {".webm", ".mp4", ".mkv", ".mov", ".avi"}
        )
        launch("mpv", "--", choose_path("Screening room", movies))
    elif desk == "studio":
        studio()
    elif desk == "play":
        actions(
            "Games & Quest",
            {
                "Steam": ["steam"],
                "Prism Launcher": ["prismlauncher"],
                "Moonlight": ["moonlight"],
                "WiVRn dashboard": ["wivrn-dashboard"],
                "Mirror authorized Android device": ["scrcpy", "--no-audio"],
            },
        )
    elif desk == "fetch":
        launch("kitty", "--hold", "-e", "fetch")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        message = f"Orbit: {error}"
        print(message, file=sys.stderr)
        if os.getenv("WAYLAND_DISPLAY") or os.getenv("DISPLAY"):
            subprocess.run(
                [
                    "notify-send",
                    "Orbit",
                    "Could not open this selection. Check the device or app.",
                ]
            )
        sys.exit(1)
