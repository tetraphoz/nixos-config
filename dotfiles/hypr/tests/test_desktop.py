#!/usr/bin/env python3
"""Desktop helper tests: every hyprctl/Wofi call is mocked; no live session needed."""

import itertools
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


HYPR = Path(__file__).resolve().parents[1]


def monitor(name="dev", workspace_id=-1337, special=None):
    return [{"focused": True, "activeWorkspace": {"id": workspace_id, "name": name},
             "specialWorkspace": special or {"id": 0, "name": ""}}]


def binding(mask=64, key="F1", submap="", dispatcher="exec", arg="hypr-keybinds", **extra):
    return dict(modmask=mask, key=key, submap=submap, dispatcher=dispatcher, arg=arg,
                keycode=0, description="", **extra)


def config_binds():
    """Read this legacy config, preserving submaps and universal/repeat flags."""
    submap = "default"
    result = []
    for line in (HYPR / "hyprland.conf").read_text().splitlines():
        if line.startswith("submap = "):
            submap = line.split("=", 1)[1].strip()
            if submap == "reset":
                submap = "default"
        match = re.match(r"bind([a-z]*)\s*=\s*(.*)", line)
        if not match:
            continue
        flags, value = match.groups()
        parts = [part.strip() for part in value.split(",", 3)]
        modifiers, key, dispatcher = parts[:3]
        arg = parts[3] if len(parts) > 3 else ""
        modifiers = tuple(sorted(modifiers.replace("$mainMod", "SUPER").upper().split()))
        result.append((submap, modifiers, key.lower(), dispatcher, arg, flags))
    return result


MOCK = r'''
import json, os, pathlib, sys
state_path = pathlib.Path(os.environ["MOCK_STATE"])
state = json.loads(state_path.read_text())
args = sys.argv[1:]
command = pathlib.Path(sys.argv[0]).name
with open(os.environ["MOCK_LOG"], "a") as out:
    out.write(json.dumps([command, *args]) + "\n")
if command == "wofi":
    with open(os.environ["MOCK_MENUS"], "a") as out:
        out.write(json.dumps({"args": args, "input": sys.stdin.read()}) + "\n")
    print(state.get("selection", "master"), end="")
    sys.exit(state.get("wofi_exit", 0))
if args in (["workspaces", "-j"], ["activewindow", "-j"]):
    reply = state[args[0]]
    code = 0
elif args[:1] == ["dispatch"]:
    reply = "ok"
    code = 0
elif args == ["monitors", "-j"]:
    replies = state["monitors"]
    index = state.get("monitor_index", 0)
    reply = replies[min(index, len(replies) - 1)]
    state["monitor_index"] = index + 1
    state_path.write_text(json.dumps(state))
    code = state.get("monitors_exit", 0)
elif args == ["binds", "-j"]:
    reply = state["binds"]
    code = state.get("binds_exit", 0)
elif len(args) == 3 and args[:2] == ["keyword", "workspace"]:
    reply = state.get("reply", "ok")
    code = state.get("keyword_exit", 0)
else:
    sys.exit(90)
print(reply if isinstance(reply, str) else json.dumps(reply))
sys.exit(code)
'''


class Helpers(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for command in ("hyprctl", "wofi"):
            path = self.root / command
            path.write_text(f"#!{sys.executable}\n" + MOCK)
            path.chmod(0o755)
        self.state = {"monitors": [monitor()], "binds": [binding()]}
        self.env = dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}",
                        HYPRLAND_INSTANCE_SIGNATURE="mock-only",
                        MOCK_STATE=str(self.root / "state"),
                        MOCK_LOG=str(self.root / "log"),
                        MOCK_MENUS=str(self.root / "menus"))

    def run_helper(self, helper="layout", *args):
        (self.root / "state").write_text(json.dumps(self.state))
        for file in ("log", "menus"):
            (self.root / file).write_text("")
        result = subprocess.run(["bash", str(HYPR / helper), *args], env=self.env,
                                text=True, capture_output=True, timeout=10)
        self.calls = [json.loads(line) for line in (self.root / "log").read_text().splitlines()]
        self.menus = [json.loads(line) for line in (self.root / "menus").read_text().splitlines()]
        self.writes = [call for call in self.calls if call[0] == "hyprctl" and call[1] != "monitors"
                       and call[1] != "binds"]
        return result

    def test_workspace_move_requires_original_window(self):
        for window in ({}, {"address": "0x0"}, {"address": "0xa,other"}):
            with self.subTest(window=window):
                self.state["activewindow"] = window
                self.assertNotEqual(self.run_helper("workspace", "move").returncode, 0)
                self.assertEqual(self.calls, [["hyprctl", "activewindow", "-j"]])

    def test_workspace_move_rejects_extra_selector(self):
        self.state.update(activewindow={"address": "0xabc"},
                          workspaces=[dict(id=-1337, name="dev,other", monitor="DP-1", windows=1)],
                          selection="dev,other  [DP-1, 1 windows]")
        self.assertNotEqual(self.run_helper("workspace", "move").returncode, 0)
        self.assertFalse(any(call[:2] == ["hyprctl", "dispatch"] for call in self.calls))

    def test_scoped_layouts(self):
        for name, workspace_id, target in [("dev", -1337, "name:dev"),
                                            ("_VR.project-2", -1400, "name:_VR.project-2"),
                                            ("renamed", 7, "name:renamed"), ("3", 3, "3")]:
            for layout in ("dwindle", "master", "scrolling"):
                with self.subTest(name=name, layout=layout):
                    self.state.update(monitors=[monitor(name, workspace_id)], selection=layout)
                    result = self.run_helper()
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(self.writes, [["hyprctl", "keyword", "workspace",
                                                   f"{target}, layout:{layout}"]])
                    self.assertEqual(self.calls[0], ["hyprctl", "monitors", "-j"])
                    self.assertEqual(self.calls[1][0], "wofi")
                    self.assertEqual(self.calls[2], ["hyprctl", "monitors", "-j"])
                    self.assertIn(name, self.menus[0]["args"][1])
                    self.assertEqual(self.menus[0]["input"], "dwindle\nmaster\nscrolling\n")

    def test_cancel(self):
        for selection, code in [("", 0), ("", 1), ("master", 1)]:
            with self.subTest(selection=selection, code=code):
                self.state.update(selection=selection, wofi_exit=code)
                self.assertEqual(self.run_helper().returncode, 0)
                self.assertEqual(self.writes, [])
                self.assertEqual(len(self.calls), 2)

    def test_invalid_layout_and_injection(self):
        marker = self.root / "executed"
        for value in ("monocle", "master, monitor:DP-5", "master\nscrolling",
                      f"$(touch {marker})", "master; exit 0"):
            with self.subTest(value=value):
                self.state["selection"] = value
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertEqual(self.writes, [])
                self.assertFalse(marker.exists())

    def test_invalid_workspace_and_injection(self):
        for name, workspace_id in [("special:music", -1337), ("special:music", -2),
                                    ("dev", -2), ("dev", 0), ("dev", -1),
                                    ("1", 2), ("1", "1"), ("dev", 1.5),
                                    ("x, monitor:DP-5", -1337), ("$(false)", -1337),
                                    ("x\nkeyword general:layout master", -1337),
                                    ("x\ny", -1337), ("x\n", -1337), ("", 1), ("dev", None)]:
            with self.subTest(name=name, workspace_id=workspace_id):
                self.state["monitors"] = [monitor(name, workspace_id)]
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertEqual(self.writes, [])
                self.assertEqual(self.menus, [])

    def test_special_overlay(self):
        for special in ({"id": -99, "name": "special:terminal"},
                        {"id": 0, "name": "special:terminal"}, {"id": -2, "name": ""}):
            with self.subTest(special=special):
                self.state["monitors"] = [monitor(special=special)]
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertEqual(self.menus, [])
                self.assertEqual(self.writes, [])

    def test_changed_workspace_or_overlay_after_picker(self):
        for changed in (monitor("other", -1338), monitor("dev", -1338),
                        monitor("renamed", -1337), [], "bad json",
                        monitor(special={"id": -2, "name": "special:music"})):
            with self.subTest(changed=changed):
                self.state["monitors"] = [monitor(), changed]
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertEqual(len(self.menus), 1)
                self.assertEqual(self.writes, [])

    def test_malformed_monitors(self):
        for reply in ("broken", "", {}, [], None, [None], monitor() * 2,
                      [{"focused": True}], [{"focused": False}],
                      json.dumps(monitor()) + "\n" + json.dumps(monitor())):
            with self.subTest(reply=reply):
                self.state["monitors"] = [reply]
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertEqual(self.menus, [])
                self.assertEqual(self.writes, [])

    def test_ipc_failures(self):
        for setting in ({"monitors_exit": 1}, {"keyword_exit": 1},
                        {"reply": "error: unknown layout"},
                        {"reply": "keyword can't work with non-legacy parsers"},
                        {"reply": ""}):
            with self.subTest(setting=setting):
                self.state = {"monitors": [monitor()], **setting}
                self.assertNotEqual(self.run_helper().returncode, 0)
                self.assertTrue(all(call[1:3] == ["keyword", "workspace"] for call in self.writes))

    def test_missing_session_and_arguments(self):
        for helper in ("layout", "keybinds"):
            self.assertNotEqual(self.run_helper(helper, "unexpected").returncode, 0)
            self.assertEqual(self.calls, [])
            self.env["HYPRLAND_INSTANCE_SIGNATURE"] = ""
            self.assertNotEqual(self.run_helper(helper).returncode, 0)
            self.assertEqual(self.calls, [])
            self.env["HYPRLAND_INSTANCE_SIGNATURE"] = "mock-only"

    def test_help_only_all_submaps_modifiers_and_plain_text(self):
        marker = self.root / "executed"
        self.state["selection"] = f"$(touch {marker})"
        self.state["binds"] = [
            binding(), binding(0, "H", "resize", "resizeactive", "-50 0"),
            binding(255, "X", "music", "exec", "<b>test</b>\nnext\tline"),
            binding(256, "Y"), binding(68, "G"),
            binding(64, "Escape", dispatcher="submap", arg="reset", submap_universal="true"),
            binding(0, ""),
        ]
        self.state["binds"][-1]["keycode"] = 42
        self.state["binds"][0]["description"] = "Search help"
        result = self.run_helper("keybinds")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertFalse(marker.exists())
        self.assertEqual(self.writes, [])
        self.assertEqual(self.calls[0], ["hyprctl", "binds", "-j"])
        self.assertEqual(len(self.calls), 2)
        menu = self.menus[0]
        self.assertIn("--define=allow_markup=false", menu["args"])
        self.assertIn("--define=allow_images=false", menu["args"])
        for text in ("[default] Super+F1", "Search help", "[resize] H", "[music] Shift+Caps+Ctrl+Alt+Mod2+Mod3+Super+Mod5+X",
                     "<b>test</b> next line", "Mask:256+Y", "Ctrl+Super+G", "[all submaps] Super+Escape", "code:42"):
            self.assertIn(text, menu["input"])
        self.assertEqual(len(menu["input"].splitlines()), len(self.state["binds"]))

    def test_help_cancel(self):
        self.state["wofi_exit"] = 1
        self.assertEqual(self.run_helper("keybinds").returncode, 0)
        self.assertEqual(self.writes, [])

    def test_malformed_binds(self):
        for reply in ("broken", {}, None, [None], [{}], [binding(-1)],
                      [binding(1.5)], [binding("64")], [binding(key=None)],
                      [binding(dispatcher=None)], "[]\n[]"):
            with self.subTest(reply=reply):
                self.state["binds"] = reply
                self.assertNotEqual(self.run_helper("keybinds").returncode, 0)
                self.assertEqual(self.menus, [])
                self.assertEqual(self.writes, [])
        self.state.update(binds=[binding()], binds_exit=1)
        self.assertNotEqual(self.run_helper("keybinds").returncode, 0)
        self.assertEqual(self.menus, [])

    def test_help_generated_from_config(self):
        masks = {"SHIFT": 1, "CTRL": 4, "ALT": 8, "SUPER": 64}
        self.state["binds"] = [binding(sum(masks[m] for m in mods), key,
                                       "" if submap == "default" else submap, dispatcher, arg,
                                       submap_universal="true" if "u" in flags else "false")
                               for submap, mods, key, dispatcher, arg, flags in config_binds()]
        result = self.run_helper("keybinds")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.menus[0]["input"].splitlines()), len(config_binds()))
        for text in ("[resize] h — resizeactive -50 0", "[music] y — exec mpc toggle",
                     "hypr-layout", "hypr-keybinds", "togglegroup", "changegroupactive"):
            self.assertIn(text, self.menus[0]["input"])
        self.assertEqual(self.writes, [])


class Bindings(unittest.TestCase):
    def test_no_collisions_including_universal_bindings(self):
        for a, b in itertools.combinations(config_binds(), 2):
            same_scope = a[0] == b[0] or "u" in a[5] or "u" in b[5]
            if same_scope and a[1:3] == b[1:3]:
                # A local and universal reset can intentionally share a chord.
                self.assertEqual(a[3:5], ("submap", "reset"), (a, b))
                self.assertEqual(b[3:5], ("submap", "reset"), (a, b))

    def test_resize_mode_and_universal_recovery(self):
        binds = config_binds()
        resize = [b for b in binds if b[0] == "resize"]
        self.assertEqual({b[2] for b in resize if "e" in b[5]},
                         {"h", "j", "k", "l", "left", "right", "up", "down"})
        for key in ("escape", "return"):
            self.assertTrue(any(b[2:5] == (key, "submap", "reset") for b in resize))
        self.assertIn(("default", ("SUPER",), "escape", "submap", "reset", "u"), binds)

    def test_new_shortcuts(self):
        binds = config_binds()
        for mods, key, dispatcher, arg in (
            (("SUPER",), "f1", "exec", "~/.local/bin/hypr-keybinds"),
            (("SUPER",), "x", "exec", "desktop-settings --leader"),
            (("SUPER",), "c", "exec", "desktop-settings --keys"),
            (("SHIFT", "SUPER"), "f1", "exec", "desktop-settings --rofi-leader"),
            (("CTRL", "SUPER"), "space", "exec", "~/.local/bin/hypr-layout"),
            (("SUPER",), "r", "submap", "resize"),
            (("SUPER",), "comma", "movefocus", "l"),
            (("SUPER",), "period", "movefocus", "r"),
            (("CTRL", "SUPER"), "g", "togglegroup", ""),
            (("ALT", "SUPER"), "g", "lockactivegroup", "toggle"),
            (("CTRL", "SUPER"), "bracketleft", "changegroupactive", "b"),
            (("CTRL", "SUPER"), "bracketright", "changegroupactive", "f"),
        ):
            self.assertIn(("default", mods, key, dispatcher, arg, ""), binds)

    def test_launcher_and_runner(self):
        config = (HYPR / "hyprland.conf").read_text()
        self.assertIn("$menu = rofi -show drun", config)
        binds = config_binds()
        self.assertIn(("default", ("SUPER",), "d", "exec", "$menu", ""), binds)
        self.assertIn(("default", ("SHIFT", "SUPER"), "d", "exec",
                       "rofi -show run", ""), binds)

    def test_monitor_safety_rule_follows_saved_layout(self):
        config = (HYPR / "hyprland.conf").read_text()
        # A saved dock-only profile disables eDP-1. The explicit rule after
        # the include must win; a generic fallback alone cannot re-enable it.
        include = "source = ~/.config/hypr/monitors.conf"
        fallback = "monitor = , preferred, auto, 1"
        panel = "monitor = eDP-1, preferred, auto, 1"
        self.assertLess(config.index(fallback), config.index(include))
        self.assertLess(config.index(include), config.index(panel))
        rules = [line for line in config.splitlines()
                 if line.startswith("monitor = ")]
        self.assertEqual(rules, [fallback, panel])

    def test_default_and_existing_navigation(self):
        config = (HYPR / "hyprland.conf").read_text()
        self.assertIn("layout = dwindle", config)
        self.assertIn("preserve_split = true", config)
        for line in ("bind = $mainMod, left, workspace, m-1",
                     "bind = $mainMod, right, workspace, m+1",
                     "bind = $mainMod, H, resizeactive, -50 0",
                     "bind = $mainMod, L, resizeactive, 50 0",
                     "source = ~/.config/hypr/monitors.conf"):
            self.assertIn(line, config)


if __name__ == "__main__":
    unittest.main()
