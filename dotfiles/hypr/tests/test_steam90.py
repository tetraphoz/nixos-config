"""Non-destructive helper tests: all desktop and systemd commands are mocked."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

HELPER = Path(__file__).resolve().parents[1] / "steam90"
MONITOR = dict(name="VR-STEAM-90", width=1920, height=1080, refreshRate=90, scale=1)


class HelperFixture:
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.state = self.root / "monitors.json"
        self.log = self.root / "commands.log"
        self.env = {
            "PATH": f"{self.root}:{os.environ['PATH']}",
            "HOME": str(self.root),
            "HYPRLAND_INSTANCE_SIGNATURE": "test-session",
            "WAYLAND_DISPLAY": "test-wayland",
            "DISPLAY": ":42",
            "STATE": str(self.state),
            "LOG": str(self.log),
            "SUNSHINE_CLIENT_WIDTH": "1920",
            "SUNSHINE_CLIENT_HEIGHT": "1080",
            "SUNSHINE_CLIENT_FPS": "90",
        }
        self.command("hyprctl", '''
if [ "$1" = monitors ]; then cat "$STATE"
else printf '%s\\n' "$*" >> "$LOG"; echo ok; fi
''')
        self.command("hypr-virtual-output", f"""
printf '%s\\n' "$*" >> "$LOG"
printf '%s\\n' '{json.dumps([MONITOR])}' > "$STATE"
""")
        self.command("steam", 'printf "steam %s\\n" "$*" >> "$LOG"')
        self.command("systemd-run", 'printf "systemd-run %s\\n" "$*" >> "$LOG"')
        self.command("systemctl", '''
printf 'systemctl %s\\n' "$*" >> "$LOG"
if [ "${2:-}" = show ]; then echo "${SERVICE_STATE:-inactive}"; fi
''')
        self.state.write_text(json.dumps([MONITOR]))

    def command(self, name, text):
        path = self.root / name
        # /usr/bin/env is not available inside a Nix build sandbox.
        path.write_text(f"#!{shutil.which('bash')}\nset -eu\n{text}\n")
        path.chmod(0o755)

    def run_script(self, script, *args, ok=True, input=""):
        result = subprocess.run(["bash", str(script), *args], env=self.env,
                                input=input, capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, ok, result.stderr)
        return result

    def commands(self):
        return self.log.read_text().splitlines() if self.log.exists() else []


class Steam90Tests(HelperFixture, unittest.TestCase):
    def run_helper(self, action, ok=True):
        return self.run_script(HELPER, action, ok=ok)

    def test_prepare_existing_is_non_mutating(self):
        self.run_helper("prepare")
        self.assertEqual(self.commands(), [])

    def test_prepare_missing_creates_only_virtual_output(self):
        self.state.write_text("[]")
        self.run_helper("prepare")
        self.assertEqual(self.commands(), ["add VR-STEAM-90 1920x1080@90 1"])

    def test_wrong_existing_mode_is_not_changed(self):
        self.state.write_text(json.dumps([dict(MONITOR, refreshRate=60)]))
        self.run_helper("prepare", ok=False)
        self.assertEqual(self.commands(), [])

    def test_missing_session_is_rejected(self):
        self.env.pop("HYPRLAND_INSTANCE_SIGNATURE")
        self.run_helper("prepare", ok=False)
        self.run_helper("start", ok=False)
        self.assertEqual(self.commands(), [])

    def test_invalid_monitor_response_is_rejected(self):
        for response in ("{}", "not JSON"):
            with self.subTest(response=response):
                self.state.write_text(response)
                self.run_helper("prepare", ok=False)
                self.run_helper("start", ok=False)
                self.assertEqual(self.commands(), [])

    def test_missing_output_does_not_capture_physical_screen(self):
        self.state.write_text(json.dumps([dict(MONITOR, name="eDP-1")]))
        self.run_helper("check", ok=False)
        self.assertEqual(self.commands(), [])

    def test_client_mode(self):
        self.run_helper("check")
        self.env["SUNSHINE_CLIENT_FPS"] = "60"
        self.run_helper("check", ok=False)
        self.env["SUNSHINE_CLIENT_FPS"] = "90"
        self.env["SUNSHINE_CLIENT_WIDTH"] = "2560"
        self.run_helper("check", ok=False)

    def test_start_imports_only_display_environment(self):
        self.env["EXAMPLE_API_KEY"] = "not-a-real-secret"
        self.state.write_text("[]")
        self.run_helper("start")
        self.assertEqual(self.commands(), [
            "systemctl --user import-environment HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY DISPLAY",
            "systemctl --user start sunshine-steam90.service",
        ])

    def test_start_does_not_proceed_after_import_failure(self):
        self.command("systemctl", 'echo "$*" >> "$LOG"; exit 1')
        self.run_helper("start", ok=False)
        self.assertEqual(len(self.commands()), 1)
        self.assertIn("import-environment", self.commands()[0])

    def test_stop_and_status_work_outside_graphical_session(self):
        self.env.pop("HYPRLAND_INSTANCE_SIGNATURE")
        self.env.pop("WAYLAND_DISPLAY")
        self.run_helper("stop")
        self.run_helper("status")
        self.assertEqual(self.commands(), [
            "systemctl --user stop sunshine-steam90.service",
            "systemctl --user --no-pager status sunshine-steam90.service",
        ])

    def test_launch_uses_virtual_workspace_and_separate_unit(self):
        self.run_helper("launch")
        commands = self.commands()
        self.assertEqual(commands[:3], [
            "dispatch focusmonitor VR-STEAM-90",
            "dispatch workspace name:steam90",
            "dispatch moveworkspacetomonitor name:steam90 VR-STEAM-90",
        ])
        self.assertEqual(len(commands), 4)
        self.assertTrue(commands[3].startswith("systemd-run --user --collect"))
        self.assertIn("--property=ExitType=cgroup", commands[3])
        self.assertIn("--setenv=WAYLAND_DISPLAY=test-wayland", commands[3])
        self.assertIn("--setenv=DISPLAY=:42", commands[3])
        self.assertTrue(commands[3].endswith(f"{self.root}/steam steam://open/bigpicture"))

    def test_dispatch_error_string_prevents_launch(self):
        self.command("hyprctl", '''
if [ "$1" = monitors ]; then cat "$STATE"
else echo "Invalid dispatcher"; fi
''')
        self.run_helper("launch", ok=False)
        self.assertEqual(self.commands(), [])

    def test_invalid_action_does_nothing(self):
        self.run_helper("remove", ok=False)
        self.assertEqual(self.commands(), [])


class VirtualOutputTests(HelperFixture, unittest.TestCase):
    def setUp(self):
        super().setUp()
        self.state.write_text("[]")
        self.command("hyprctl", '''
case "$1" in
  monitors) cat "$STATE" ;;
  workspaces) printf '%s\\n' "${WORKSPACES:-[]}" ;;
  output)
    printf '%s\\n' "$*" >> "$LOG"
    if [ "$2" = create ]; then
      printf '%s\\n' '[{"name":"VR-STEAM-90","width":1920,"height":1080,"refreshRate":60,"scale":2}]' > "$STATE"
      echo "${CREATE_REPLY:-ok}"
    else echo "${DESTROY_REPLY:-ok}"; fi ;;
  keyword) printf '%s\\n' "$KEYWORD_REPLY" ;;
  eval)
    printf '%s\\n' "$*" >> "$LOG"
    printf '%s\\n' '[{"name":"VR-STEAM-90","width":1920,"height":1080,"refreshRate":90,"scale":1}]' > "$STATE"
    echo ok ;;
esac
''')

    def add_virtual(self, reply, ok):
        self.env["KEYWORD_REPLY"] = reply
        return self.run_script(HELPER.parent / "virtual-output", "add", "VR-STEAM-90",
                               "1920x1080@90", "1", ok=ok)

    def remove_virtual(self, ok, input=""):
        return self.run_script(HELPER.parent / "virtual-output", "remove", "VR-STEAM-90",
                               ok=ok, input=input)

    def test_lua_fallback(self):
        self.add_virtual("keyword can't work with non-legacy parsers. Use eval.", True)
        self.assertTrue(any(c.startswith("eval hl.monitor(") for c in self.commands()))
        self.assertNotIn("output destroy VR-STEAM-90", self.commands())

    def test_error_string_causes_cleanup(self):
        self.add_virtual("invalid mode", False)
        self.assertIn("output destroy VR-STEAM-90", self.commands())

    def test_success_reply_without_mode_change_causes_cleanup(self):
        self.add_virtual("ok", False)
        self.assertIn("output destroy VR-STEAM-90", self.commands())

    def test_creation_error_does_not_attempt_configuration_or_cleanup(self):
        self.env["CREATE_REPLY"] = "Backend unavailable"
        self.add_virtual("ok", False)
        self.assertEqual(self.commands(), ["output create headless VR-STEAM-90"])

    def test_failed_monitor_query_does_not_create_output(self):
        self.command("hyprctl", "exit 1")
        self.add_virtual("ok", False)
        self.assertEqual(self.commands(), [])

    def test_invalid_monitor_response_does_not_create_output(self):
        self.state.write_text("not JSON")
        self.add_virtual("ok", False)
        self.assertEqual(self.commands(), [])

    def test_existing_output_is_not_changed(self):
        self.state.write_text(json.dumps([MONITOR]))
        self.add_virtual("ok", False)
        self.assertEqual(self.commands(), [])

    def test_zero_refresh_rate_is_rejected(self):
        self.run_script(HELPER.parent / "virtual-output", "add", "VR-STEAM-90",
                        "1920x1080@0", "1", ok=False)
        self.assertEqual(self.commands(), [])

    def test_active_or_transitioning_service_blocks_removal(self):
        for state in ("active", "activating", "deactivating", "reloading", "unknown"):
            with self.subTest(state=state):
                self.env["SERVICE_STATE"] = state
                self.remove_virtual(ok=False)
                self.assertNotIn("output destroy VR-STEAM-90", self.commands())

    def test_unknown_service_status_blocks_removal(self):
        self.command("systemctl", "exit 1")
        self.remove_virtual(ok=False)
        self.assertEqual(self.commands(), [])

    def test_inactive_service_allows_removal(self):
        self.remove_virtual(ok=True)
        self.assertIn("output destroy VR-STEAM-90", self.commands())

    def test_failed_service_allows_removal(self):
        self.env["SERVICE_STATE"] = "failed"
        self.remove_virtual(ok=True)
        self.assertIn("output destroy VR-STEAM-90", self.commands())

    def test_removal_error_string_is_failure(self):
        self.env["DESTROY_REPLY"] = "Output not found"
        self.remove_virtual(ok=False)

    def test_occupied_output_needs_confirmation(self):
        self.env["WORKSPACES"] = json.dumps([
            dict(name="steam90", monitor="VR-STEAM-90", windows=1)
        ])
        self.remove_virtual(ok=False, input="no\n")
        self.assertNotIn("output destroy VR-STEAM-90", self.commands())
        self.remove_virtual(ok=True, input="remove\n")
        self.assertIn("output destroy VR-STEAM-90", self.commands())

    def test_physical_output_cannot_be_removed(self):
        self.run_script(HELPER.parent / "virtual-output", "remove", "eDP-1", ok=False)
        self.assertEqual(self.commands(), [])


if __name__ == "__main__":
    unittest.main()
