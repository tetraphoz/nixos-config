"""Exercise the menu with a mock-only PATH, never a live display or user bus."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "dotfiles/desktop-settings"
MENU = SCRIPT.parent / "hypr/which-key.json"
MOCK = r'''
name=${0##*/}
printf '%s %s\n' "$name" "$*" >> "$HOME/log"
case $name in
  systemd-escape) printf 'night-light@%s.service\n' "$2" ;;
  systemctl)
    case $2 in
      show) echo Automatic ;;
      stop) exit "${STOP_RESULT:-0}" ;;
    esac ;;
  brightnessctl) echo 'panel,backlight,50,50%,100' ;;
  caffeine) echo off ;;
  wlr-which-key)
    jq . "$1" > "$HOME/overlay"
    exit "${OVERLAY_RESULT:-0}" ;;
  rofi)
    while [[ $# -gt 0 && $1 != -p ]]; do shift; done
    case $2 in
      Desktop) prefix=$GROUP ;;
      Settings) prefix=$FIRST ;;
      Kelvin) echo "$INPUT"; exit ;;
      *) prefix=$SECOND ;;
    esac
    index=0
    while IFS= read -r row; do
      printf '%s\n' "$row" >> "$HOME/menu"
      if [[ $prefix && $row == "$prefix"* ]]; then
        if [[ $KEYS ]]; then
          [[ " $* " == *" -kb-custom-$((index + 1)) $prefix "* ]] || exit 99
          exit $((index + 10))
        fi
        echo "$index"; exit 0
      fi
      ((index++))
    done
    exit 1 ;;
esac
'''


class DesktopSettings(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.bash = shutil.which("bash")
        mock = self.root / "mock"
        mock.write_text(f"#!{self.bash}\n{MOCK}")
        mock.chmod(0o700)
        for command in ("systemctl", "systemd-escape", "systemd-run", "flock", "notify-send",
                        "redshift", "hyprsunset", "brightnessctl", "rofi", "caffeine",
                        "arandr", "nwg-displays", "emacsclient", "wpctl", "swayosd-client"):
            (self.root / command).symlink_to(mock)

    def launch(self, *args, wayland=False, **options):
        env = dict(HOME=str(self.root), PATH=str(self.root), DISPLAY=":1",
                   XDG_RUNTIME_DIR=str(self.root), XDG_SESSION_TYPE="x11",
                   MANUAL_HYPR_CONFIG="/empty-profiles", **options)
        if wayland:
            env.update(XDG_SESSION_TYPE="wayland", WAYLAND_DISPLAY="wayland-1",
                       HYPRLAND_INSTANCE_SIGNATURE="test")
        result = subprocess.run([self.bash, SCRIPT, *args], env=env, capture_output=True, text=True)
        self.log = (self.root / "log").read_text()
        return result

    def test_cancel(self):
        self.assertEqual(self.launch().returncode, 0)
        menu = (self.root / "menu").read_text()
        for text in ("Automatic", "50%", "Caffeine   ·   off"):
            self.assertIn(text, menu)
        self.assertNotIn("stop", self.log)
        self.assertNotIn("systemd-run", self.log)

    def install_overlay(self):
        config = self.root / ".config/wlr-which-key"
        config.mkdir(parents=True)
        shutil.copyfile(MENU, config / "config.yaml")
        (self.root / "wlr-which-key").symlink_to(self.root / "mock")
        for command in ("jq", "mktemp", "rm"):
            (self.root / command).symlink_to(shutil.which(command))

    def test_native_controls(self):
        self.install_overlay()
        cache = self.root / ".cache/wal"
        cache.mkdir(parents=True)
        (cache / "colors.json").write_text(json.dumps({
            "special": {"background": "#112233", "foreground": "#abcdef"}}))
        result = self.launch("--keys", wayland=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--initial-keys c", self.log)
        self.assertNotIn("rofi ", self.log)
        self.assertFalse(list(self.root.glob("desktop-keys.*.yaml")))
        overlay = json.loads((self.root / "overlay").read_text())
        self.assertEqual(overlay["background"], "#112233f5")
        controls = next(item for item in overlay["menu"] if item["key"] == "c")
        items = {item["key"]: item for item in controls["submenu"]}
        for key, status in (("p", "50%"), ("i", "off"), ("n", "Automatic")):
            self.assertIn(status, items[key]["desc"])
        for key in ("h", "l"):
            self.assertTrue(items[key]["keep_open"])
        light = {entry["key"]: entry["cmd"] for entry in items["n"]["submenu"]}
        self.assertEqual(light["w"], "desktop-settings night-light 4800")
        self.assertEqual(light["k"], "desktop-settings night-light custom")

    def test_native_failure_falls_back_to_rofi(self):
        self.install_overlay()
        self.assertEqual(self.launch("--leader", wayland=True, OVERLAY_RESULT="1").returncode, 0)
        self.assertIn("wlr-which-key ", self.log)
        self.assertIn("rofi ", self.log)
        self.assertFalse(list(self.root.glob("desktop-keys.*.yaml")))

    def test_explicit_rofi_and_x11_bypass_native_overlay(self):
        self.install_overlay()
        self.assertEqual(self.launch("--rofi-leader", wayland=True).returncode, 0)
        self.assertEqual(self.launch("--leader").returncode, 0)
        self.assertNotIn("wlr-which-key ", self.log)
        self.assertEqual(self.log.count("rofi -dmenu"), 2)

    def test_leader_to_controls(self):
        for wayland in (False, True):
            with self.subTest(wayland=wayland):
                result = self.launch("--leader", wayland=wayland, KEYS="1", GROUP="c",
                                     FIRST="n", SECOND="w")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("--temperature 4800" if wayland else "-t 4800:4800", self.log)
                self.assertIn("Super+X → c → n", self.log)

    def test_controls_shortcut(self):
        self.assertEqual(self.launch("--keys", KEYS="1", FIRST="n", SECOND="a").returncode, 0)
        self.assertIn("--description=Automatic", self.log)
        self.assertNotIn("-p Desktop", self.log)

    def test_leader_apps(self):
        self.assertEqual(self.launch("--leader", KEYS="1", GROUP="a", SECOND="e").returncode, 0)
        self.assertIn("emacsclient -ca", self.log)
        self.assertNotIn("systemctl", self.log)

    def test_leader_cancel_inside_controls(self):
        self.assertEqual(self.launch("--leader", KEYS="1", GROUP="c", FIRST="n").returncode, 0)
        self.assertNotIn("stop", self.log)
        self.assertNotIn("systemd-run", self.log)

    def test_desktop_specific_choices(self):
        self.assertEqual(self.launch("--leader").returncode, 0)
        self.assertNotIn("Proyectos", (self.root / "menu").read_text())
        self.assertEqual(self.launch("--leader", wayland=True).returncode, 0)
        self.assertIn("Proyectos", (self.root / "menu").read_text())

    def test_redshift_preset_replaces_only_this_display(self):
        self.assertEqual(self.launch(FIRST="Night", SECOND="4000").returncode, 0)
        self.assertLess(self.log.index("stop night-light@redshift::1.service"),
                        self.log.index("systemd-run"))
        self.assertIn("-t 4000:4000", self.log)

    def test_custom_hyprsunset_ignores_xwayland_and_schedule(self):
        result = self.launch(wayland=True, FIRST="Night", SECOND="Custom", INPUT="4200")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--setenv=XDG_CONFIG_HOME=/empty-profiles", self.log)
        self.assertIn("/hyprsunset --temperature 4200", self.log)
        self.assertNotIn("redshift", self.log)

    def test_hyprsunset_automatic_restores_profiles(self):
        self.assertEqual(self.launch("night-light", "auto", wayland=True).returncode, 0)
        self.assertIn("/hyprsunset\n", self.log)
        self.assertNotIn("XDG_CONFIG_HOME", self.log)

    def test_invalid_temperature_never_stops_filter(self):
        for value in ("1999", "6501", "1+2000", "$(false)"):
            self.assertNotEqual(self.launch("night-light", value).returncode, 0)
        self.assertNotIn("stop", self.log)

    def test_failed_stop_does_not_start_another_filter(self):
        self.assertNotEqual(self.launch("night-light", "off", STOP_RESULT="1").returncode, 0)
        self.assertNotIn("systemd-run", self.log)

    def test_brightness_uses_backlight_class(self):
        self.assertEqual(self.launch(FIRST="Panel", SECOND="70%").returncode, 0)
        self.assertIn("brightnessctl -c backlight set 70%", self.log)

    def test_last_digit_selects_full_brightness(self):
        self.assertEqual(self.launch("--keys", KEYS="1", FIRST="p", SECOND="0").returncode, 0)
        self.assertIn("brightnessctl -c backlight set 100%", self.log)


if __name__ == "__main__":
    if len(sys.argv) > 1 and not sys.argv[1].startswith("-"):
        SCRIPT = Path(sys.argv.pop(1))
        MENU = Path(sys.argv.pop(1))
    unittest.main()
