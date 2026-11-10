#!/usr/bin/env python3
"""Offline tests: no location lookup, network request, or desktop action."""

import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import MagicMock, patch
from urllib.parse import parse_qs, urlparse

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location(
    "weather", Path(__file__).resolve().parents[1] / "dotfiles/waybar/weather.py"
)
weather = importlib.util.module_from_spec(spec)
spec.loader.exec_module(weather)

DATA = {
    "current": {
        "temperature_2m": 24.4, "apparent_temperature": 25,
        "relative_humidity_2m": 60, "weather_code": 2, "is_day": 1,
        "wind_speed_10m": 12, "time": "2026-01-01T12:00",
    },
    "daily": {
        "temperature_2m_max": [28], "temperature_2m_min": [18],
        "precipitation_probability_max": [20],
    },
}


class WeatherTests(unittest.TestCase):
    def test_display_and_escape(self):
        widget = weather.render(DATA, "Location <test>")
        self.assertEqual(widget["text"], "⛅ 24°C")
        self.assertIn("Location &lt;test&gt;", widget["tooltip"])
        self.assertIn("18–28°C", widget["tooltip"])
        self.assertIn("Open-Meteo", widget["tooltip"])

    def test_condition_codes(self):
        self.assertEqual(weather.condition(0, False), ("☾", "Clear"))
        for code, description in ((45, "Fog"), (51, "Drizzle"), (63, "Rain"),
                                  (75, "Snow"), (99, "Thunderstorm"), (3, "Overcast")):
            self.assertEqual(weather.condition(code, True)[1], description)
        self.assertEqual(weather.condition(1000, True)[1], "Unknown conditions")

    def test_request_rounds_coordinates(self):
        with patch.object(weather, "urlopen", return_value=io.StringIO(json.dumps(DATA))) as request:
            self.assertEqual(weather.fetch_weather(12.34567, -45.67891), DATA)
        url = request.call_args.args[0].full_url
        params = parse_qs(urlparse(url).query)
        self.assertEqual(params["latitude"], ["12.35"])
        self.assertEqual(params["longitude"], ["-45.68"])
        self.assertEqual(request.call_args.kwargs["timeout"], 12)

    def test_location_failure_uses_explicit_fallback(self):
        with patch.object(weather, "locate", side_effect=RuntimeError), \
                patch.object(weather, "fetch_weather", return_value=DATA) as fetch:
            widget, fresh = weather.update(None)
        self.assertTrue(fresh)
        fetch.assert_called_once_with(*weather.MONTERREY[:2])
        self.assertIn("Monterrey (fallback", widget["tooltip"])

    def test_automatic_location_used(self):
        with patch.object(weather, "locate", return_value=(12.3, 45.6, "Automatic location")), \
                patch.object(weather, "fetch_weather", return_value=DATA) as fetch:
            widget, fresh = weather.update(None)
        self.assertTrue(fresh)
        fetch.assert_called_once_with(12.3, 45.6)
        self.assertIn("Automatic location", widget["tooltip"])

    def test_network_failure_marks_cache_stale(self):
        cached = {"widget": weather.render(DATA, "Old location"), "fetched_at": 1000}
        with patch.object(weather, "locate", side_effect=RuntimeError), \
                patch.object(weather, "fetch_weather", side_effect=OSError), \
                patch.object(weather.time, "time", return_value=1600):
            widget, fresh = weather.update(cached)
            empty, _ = weather.update(None)
        self.assertFalse(fresh)
        self.assertEqual(widget["class"], "stale")
        self.assertIn("10 min ago", widget["tooltip"])
        self.assertEqual(cached["widget"]["class"], "weather")
        self.assertEqual(empty["class"], "unavailable")

    def test_invalid_weather_rejected(self):
        for value in (None, True, "24", float("nan"), float("inf")):
            with self.assertRaises(ValueError):
                weather.number(value)

    def test_cache_private_and_expires(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "current.json"
            widget = weather.render(DATA, "Automatic location")
            weather.write_cache(path, widget)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertEqual(weather.read_cache(path)["widget"], widget)
            self.assertNotIn("latitude", path.read_text())
            with patch.object(weather.time, "time", return_value=1e12):
                self.assertIsNone(weather.read_cache(path))
            for broken in ("not json", '{"fetched_at": null}', "[]"):
                path.write_text(broken)
                self.assertIsNone(weather.read_cache(path))

    def test_geoclue_requests_street_accuracy_and_cleans_up(self):
        bus, manager, client, props, location = (MagicMock() for _ in range(5))
        manager.GetClient.return_value = "/client"
        props.Get.return_value = "/location"
        location.GetAll.return_value = {"Latitude": 12.3, "Longitude": 45.6, "Accuracy": 250}
        dbus = SimpleNamespace(
            SystemBus=MagicMock(return_value=bus), String=str, UInt32=int,
            DBusException=RuntimeError,
            Interface=MagicMock(side_effect=[manager, client, props, location]),
        )
        with patch.dict(sys.modules, {"dbus": dbus}):
            lat, lon, label = weather.locate()
        self.assertEqual((lat, lon), (12.3, 45.6))
        self.assertIn("accuracy", label)
        props.Set.assert_any_call("org.freedesktop.GeoClue2.Client", "RequestedAccuracyLevel", 6, timeout=5)
        client.Stop.assert_called_once()
        manager.DeleteClient.assert_called_once_with("/client", timeout=2)
        bus.close.assert_called_once()

    def test_geoclue_start_failure_still_cleans_up(self):
        bus, manager, client, props = (MagicMock() for _ in range(4))
        manager.GetClient.return_value = "/client"
        client.Start.side_effect = RuntimeError("permission denied")
        dbus = SimpleNamespace(
            SystemBus=MagicMock(return_value=bus), String=str, UInt32=int,
            DBusException=RuntimeError,
            Interface=MagicMock(side_effect=[manager, client, props]),
        )
        with patch.dict(sys.modules, {"dbus": dbus}), self.assertRaises(RuntimeError):
            weather.locate()
        client.Stop.assert_called_once()
        manager.DeleteClient.assert_called_once_with("/client", timeout=2)
        bus.close.assert_called_once()

    def test_cached_main_does_not_request_location(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp) / "waybar-weather"
            directory.mkdir()
            weather.write_cache(directory / "current.json", weather.render(DATA, "Cached"))
            old_umask = os.umask(0o077)
            try:
                with patch.dict(os.environ, {"XDG_CACHE_HOME": temp}), \
                        patch.object(sys, "argv", ["waybar-weather"]), \
                        patch.object(weather, "locate") as locate, \
                        patch("sys.stdout", new_callable=io.StringIO) as output:
                    weather.main()
                    self.assertEqual(json.loads(output.getvalue())["class"], "weather")
                locate.assert_not_called()
            finally:
                os.umask(old_umask)


if __name__ == "__main__":
    unittest.main()
