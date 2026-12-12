#!/usr/bin/env python3
"""Test a built caffeine-start script without acquiring real inhibitors.

Usage: python3 tests/test_caffeine_readiness.py /nix/store/...-caffeine-start
The mock inhibitor removes NOTIFY_SOCKET exactly as systemd-inhibit does.
"""

import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


class ReadinessTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not hasattr(cls, "source"):
            raise unittest.SkipTest("Run nix flake check to supply the built scripts")
        cls.temp = tempfile.TemporaryDirectory(prefix="caffeine-readiness-")
        cls.addClassCleanup(cls.temp.cleanup)
        cls.root = Path(cls.temp.name)
        mock = cls.root / "mock"
        mock.write_text(
            f"#!{sys.executable}\n"
            "import json, os, sys\n"
            "args = sys.argv[1:]\n"
            "with open(os.environ['MOCK_LOG'], 'a') as out:\n"
            "    out.write(json.dumps([args[0], os.environ.get('NOTIFY_SOCKET')]) + '\\n')\n"
            "if args[0] == 'inhibit':\n"
            "    assert '--what=idle:sleep:handle-lid-switch' in args\n"
            "    if os.environ.get('FAIL_INHIBIT'): sys.exit(1)\n"
            "    os.environ.pop('NOTIFY_SOCKET', None)\n"
            "    command = next(i for i, arg in enumerate(args[1:], 1) if not arg.startswith('--'))\n"
            "    os.execv(args[command], args[command:])\n"
            "elif args[0] == 'notify':\n"
            "    assert os.environ.get('NOTIFY_SOCKET') == '/mock/notify socket'\n"
            "    if os.environ.get('FAIL_NOTIFY'): sys.exit(1)\n"
        )
        mock.chmod(0o700)
        start = cls.source.read_text()
        hold_source = re.search(r"/nix/store/[^\s]+-caffeine-hold", start)
        if hold_source is None:
            raise RuntimeError("Cannot find caffeine-hold")
        hold = Path(hold_source.group()).read_text()
        for command, action in (("systemd-notify", "notify"), ("sleep", "sleep")):
            hold, count = re.subn(r"/nix/store/[^/]+/bin/" + command, f"{mock} {action}", hold)
            if count != 1:
                raise RuntimeError(f"Expected one {command} call")
        cls.hold = cls.root / "hold"
        cls.hold.write_text(hold)
        cls.hold.chmod(0o700)
        start = start.replace(hold_source.group(), str(cls.hold))
        start, count = re.subn(r"/nix/store/[^/]+/bin/systemd-inhibit", f"{mock} inhibit", start)
        if count != 1:
            raise RuntimeError("Expected one inhibitor call")
        cls.start = cls.root / "start"
        cls.start.write_text(start)
        cls.start.chmod(0o700)

    def run_start(self, **overrides):
        log = self.root / "calls"
        log.write_text("")
        env = {"PATH": os.defpath, "MOCK_LOG": str(log), "NOTIFY_SOCKET": "/mock/notify socket", **overrides}
        result = subprocess.run([str(self.start)], env=env, capture_output=True, text=True)
        calls = [json.loads(line) for line in log.read_text().splitlines()]
        return result, calls

    def test_socket_survives_inhibitor_environment_cleanup(self):
        result, calls = self.run_start()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in calls], ["inhibit", "notify", "sleep"])
        self.assertEqual(calls[1][1], "/mock/notify socket")

    def test_notify_failure_does_not_sleep(self):
        result, calls = self.run_start(FAIL_NOTIFY="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual([call[0] for call in calls], ["inhibit", "notify"])

    def test_inhibitor_failure_does_not_report_ready(self):
        result, calls = self.run_start(FAIL_INHIBIT="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual([call[0] for call in calls], ["inhibit"])


if __name__ == "__main__":
    ReadinessTests.source = Path(sys.argv.pop(1)).resolve()
    unittest.main()
