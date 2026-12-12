#!/usr/bin/env python3
"""Test built Sunshine launchers without running Sunshine or systemd.

Usage: python3 tests/test_sunshine_launchers.py SESSION_SCRIPT START_SCRIPT
Build the NixOS/Home Manager outputs first; pass their generated script paths.
Only temporary copies run, with all external actions replaced by mocks.
"""

import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


class SunshineLaunchers(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(cls, "session_source"):
            raise unittest.SkipTest("Run nix flake check to supply the built scripts")
        cls.temp = tempfile.TemporaryDirectory(prefix="sunshine-launcher-test-")
        cls.addClassCleanup(cls.temp.cleanup)
        cls.root = Path(cls.temp.name)
        cls.log = cls.root / "calls.jsonl"
        mock = cls.root / "mock-action"
        mock.write_text(
            f"#!{sys.executable}\n"
            "import json, os, sys\n"
            "with open(os.environ['MOCK_LOG'], 'a') as out:\n"
            "    out.write(json.dumps({'args': sys.argv[1:], 'session': "
            "os.environ.get('XDG_SESSION_TYPE'), 'wayland': "
            "os.environ.get('WAYLAND_DISPLAY')}) + '\\n')\n"
            "if 'import-environment' in sys.argv and os.environ.get('MOCK_IMPORT_FAIL'):\n"
            "    sys.exit(42)\n"
        )
        mock.chmod(0o700)

        # Refuse unknown script shapes rather than risk calling a real service.
        session_text, count = re.subn(
            r"/nix/store/[^/]+/bin/sunshine(?= )",
            str(mock),
            cls.session_source.read_text(),
        )
        if count != 1:
            raise RuntimeError("Expected exactly one Sunshine executable to mock")
        start_text = cls.start_source.read_text()
        if start_text.count("systemctl --user") != 2:
            raise RuntimeError("Expected exactly two systemctl calls to mock")
        start_text = start_text.replace("systemctl --user", f"{mock} --user")
        cls.session = cls.root / "session"
        cls.start = cls.root / "start"
        for path, text in ((cls.session, session_text), (cls.start, start_text)):
            path.write_text(text)
            path.chmod(0o700)

    def run_script(self, path, **variables):
        self.log.write_text("")
        # Do not inherit credentials, display sockets or session bus variables.
        env = {
            "PATH": os.defpath,
            "HOME": str(self.root),
            "MOCK_LOG": str(self.log),
            **variables,
        }
        result = subprocess.run([str(path)], env=env, capture_output=True, text=True)
        calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        return result, calls

    def test_wayland_uses_portal(self):
        result, calls = self.run_script(
            self.session, XDG_SESSION_TYPE="wayland", WAYLAND_DISPLAY="test-wayland"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[0]["args"], ["capture=portal", "encoder=nvenc", "system_tray=disabled"])

    def test_x11_discards_stale_wayland_display(self):
        result, calls = self.run_script(
            self.session, XDG_SESSION_TYPE="x11", DISPLAY=":99", WAYLAND_DISPLAY="stale"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[0]["args"], ["capture=x11", "encoder=nvenc", "system_tray=disabled"])
        self.assertIsNone(calls[0]["wayland"])

    def test_service_rejects_missing_or_invalid_session(self):
        for variables in ({}, {"XDG_SESSION_TYPE": "tty"}, {"XDG_SESSION_TYPE": "wayland"}, {"XDG_SESSION_TYPE": "x11"}):
            with self.subTest(variables=variables):
                result, calls = self.run_script(self.session, **variables)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(calls, [])

    def test_launcher_imports_only_allowlisted_variables(self):
        result, calls = self.run_script(
            self.start,
            XDG_SESSION_TYPE="wayland",
            WAYLAND_DISPLAY="test-wayland",
            DISPLAY=":99",
            XDG_CURRENT_DESKTOP="Hyprland",
            HYPRLAND_INSTANCE_SIGNATURE="test-instance",
            XAUTHORITY="/fake/display-auth",
            UNRELATED_TEST_VARIABLE="must-not-be-imported",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[0]["args"], [
            "--user", "import-environment", "DISPLAY", "WAYLAND_DISPLAY",
            "XDG_SESSION_TYPE", "XDG_CURRENT_DESKTOP", "HYPRLAND_INSTANCE_SIGNATURE", "XAUTHORITY",
        ])
        self.assertEqual(calls[1]["args"], ["--user", "start", "sunshine.service"])
        self.assertEqual(len(calls), 2)

    def test_launcher_infers_missing_session_type(self):
        for display, session in (({"DISPLAY": ":99"}, "x11"), ({"WAYLAND_DISPLAY": "test-wayland"}, "wayland")):
            with self.subTest(session=session):
                result, calls = self.run_script(self.start, **display)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(calls[0]["session"], session)
                self.assertIn("XDG_SESSION_TYPE", calls[0]["args"])
                self.assertEqual(calls[1]["args"], ["--user", "start", "sunshine.service"])

    def test_launcher_rejects_non_graphical_or_incomplete_environment(self):
        for variables in ({}, {"XDG_SESSION_TYPE": "tty", "DISPLAY": ":99"}, {"XDG_SESSION_TYPE": "wayland", "DISPLAY": ":99"}, {"XDG_SESSION_TYPE": "x11", "WAYLAND_DISPLAY": "stale"}):
            with self.subTest(variables=variables):
                result, calls = self.run_script(self.start, **variables)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(calls, [])

    def test_failed_import_never_starts_service(self):
        result, calls = self.run_script(
            self.start, XDG_SESSION_TYPE="x11", DISPLAY=":99", MOCK_IMPORT_FAIL="1"
        )
        self.assertEqual(result.returncode, 42)
        self.assertEqual(len(calls), 1)
        self.assertIn("import-environment", calls[0]["args"])


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    SunshineLaunchers.session_source = Path(sys.argv.pop(1))
    SunshineLaunchers.start_source = Path(sys.argv.pop(1))
    unittest.main()
