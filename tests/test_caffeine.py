#!/usr/bin/env python3
"""Test a built caffeine helper without changing desktop/systemd state.

Usage: python3 tests/test_caffeine.py /nix/store/...-caffeine/bin/caffeine
Only a temporary copy runs, with systemctl and notify-send replaced by mocks.
"""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class CaffeineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(cls, "source"):
            raise unittest.SkipTest("Run nix flake check to supply the built scripts")
        cls.temp = tempfile.TemporaryDirectory(prefix="caffeine-test-")
        cls.addClassCleanup(cls.temp.cleanup)
        cls.root = Path(cls.temp.name)
        mock = cls.root / "mock"
        mock.write_text(
            f"#!{sys.executable}\n"
            "import json, os, sys\n"
            "from pathlib import Path\n"
            "args = sys.argv[1:]\n"
            "with open(os.environ['MOCK_LOG'], 'a') as out:\n"
            "    out.write(json.dumps(args) + '\\n')\n"
            "state = Path(os.environ['XDG_RUNTIME_DIR']) / 'active'\n"
            "if args[0] == 'notify-send': sys.exit(0)\n"
            "if args[2] == 'is-active': sys.exit(0 if state.exists() else 3)\n"
            "if args[2] == 'start':\n"
            "    if os.environ.get('MOCK_FAIL'): sys.exit(1)\n"
            "    state.touch()\n"
            "elif args[2] == 'stop': state.unlink(missing_ok=True)\n"
            "else: sys.exit(99)\n"
        )
        mock.chmod(0o700)
        text = cls.source.read_text()
        if text.count("systemctl --user") != 3 or text.count("notify-send ") != 2:
            raise RuntimeError("Unexpected helper shape: refusing to run unmocked actions")
        text = text.replace("systemctl --user", f"{mock} systemctl --user")
        text = text.replace("notify-send ", f"{mock} notify-send ")
        cls.script = cls.root / "caffeine"
        cls.script.write_text(text)
        cls.script.chmod(0o700)

    def setUp(self):
        (self.root / "active").unlink(missing_ok=True)
        self.log = self.root / "calls"
        self.log.write_text("")

    def run_script(self, *args, fail=False):
        env = {
            "PATH": os.defpath,
            "HOME": str(self.root),
            "XDG_RUNTIME_DIR": str(self.root),
            "MOCK_LOG": str(self.log),
        }
        if fail:
            env["MOCK_FAIL"] = "1"
        return subprocess.run([str(self.script), *args], env=env, capture_output=True, text=True)

    def test_toggle_and_status(self):
        self.assertEqual(self.run_script("status").stdout.strip(), "off")
        for expected in ("on", "off"):
            self.assertEqual(self.run_script("toggle").returncode, 0)
            self.assertEqual(self.run_script("status").stdout.strip(), expected)

    def test_explicit_on_off_are_idempotent(self):
        for action in ("on", "on", "off", "off"):
            self.assertEqual(self.run_script(action).returncode, 0)
            self.assertEqual(self.run_script("status").stdout.strip(), action)

    def test_idle_command_is_guarded(self):
        command = ("run-if-off", sys.executable, "-c", "print('idle action')")
        self.assertEqual(self.run_script(*command).stdout.strip(), "idle action")
        self.assertEqual(self.run_script("on").returncode, 0)
        result = self.run_script(*command)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertEqual(self.run_script("off").returncode, 0)
        self.assertEqual(self.run_script(*command).stdout.strip(), "idle action")

    def test_waybar_json(self):
        for action in ("off", "on"):
            self.run_script(action)
            data = json.loads(self.run_script("waybar").stdout)
            self.assertEqual(data["class"], action)
            self.assertIn(action.upper(), data["text"])

    def test_failed_start_stays_off(self):
        self.assertNotEqual(self.run_script("on", fail=True).returncode, 0)
        self.assertEqual(self.run_script("status").stdout.strip(), "off")
        self.assertIn("critical", self.log.read_text())

    def test_invalid_arguments_do_not_change_state(self):
        for args in (("invalid",), ("run-if-off",)):
            self.assertEqual(self.run_script(*args).returncode, 2)
        self.assertEqual(self.log.read_text(), "")


if __name__ == "__main__":
    CaffeineTests.source = Path(sys.argv.pop(1)).resolve()
    unittest.main()
