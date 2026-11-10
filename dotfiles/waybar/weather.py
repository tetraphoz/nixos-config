#!/usr/bin/env python3
"""Waybar weather: short-lived GeoClue lookup, Open-Meteo, private UI cache."""

import argparse
from contextlib import suppress
import fcntl
from html import escape
import json
import math
import os
from pathlib import Path
import tempfile
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen

APP_ID = "io.github.tetra.WaybarWeather"
MONTERREY = (25.6866, -100.3161, "Monterrey (fallback; location unavailable)")
MAX_CACHE_AGE = 6 * 3600


def number(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        raise ValueError("Invalid number")
    return float(value)


def locate():
    # Import lazily: tests and the fallback do not need access to the system bus.
    import dbus

    service = "org.freedesktop.GeoClue2"
    properties = "org.freedesktop.DBus.Properties"
    bus = dbus.SystemBus(private=True)
    manager = None
    client = None
    path = None
    try:
        def proxy(path):
            return bus.get_object(service, path, introspect=False)

        manager = dbus.Interface(proxy("/org/freedesktop/GeoClue2/Manager"), service + ".Manager")
        path = manager.GetClient(timeout=5)
        obj = proxy(path)
        client = dbus.Interface(obj, service + ".Client")
        props = dbus.Interface(obj, properties)
        props.Set(service + ".Client", "DesktopId", dbus.String(APP_ID), timeout=5)
        # STREET (6), not EXACT/GPS (8). Actual accuracy depends on coverage.
        props.Set(service + ".Client", "RequestedAccuracyLevel", dbus.UInt32(6), timeout=5)
        client.Start(timeout=10)
        deadline = time.monotonic() + 20
        best = None
        while time.monotonic() < deadline:
            location_path = props.Get(service + ".Client", "Location", timeout=3)
            if location_path != "/":
                fix = dbus.Interface(proxy(location_path), properties).GetAll(
                    service + ".Location", timeout=3
                )
                lat, lon, accuracy = (float(fix[key]) for key in ("Latitude", "Longitude", "Accuracy"))
                if -90 <= lat <= 90 and -180 <= lon <= 180 and 0 <= accuracy < math.inf:
                    if best is None or accuracy < best[2]:
                        best = lat, lon, accuracy
                    if accuracy <= 1000:
                        break
            time.sleep(1)
        if best is None:
            raise ValueError("No location fix")
        lat, lon, accuracy = best
        return lat, lon, f"Automatic location (GeoClue; accuracy ~{max(0.1, accuracy / 1000):.1f} km)"
    finally:
        if client is not None:
            with suppress(dbus.DBusException):
                client.Stop(timeout=2)
        if path is not None:
            with suppress(dbus.DBusException):
                manager.DeleteClient(path, timeout=2)
        bus.close()


def condition(code, day):
    if code == 0:
        return ("☀" if day else "☾"), "Clear"
    if code in (1, 2):
        return "⛅", "Partly cloudy"
    if code == 3:
        return "☁", "Overcast"
    if code in (45, 48):
        return "≋", "Fog"
    if code in (51, 53, 55, 56, 57):
        return "☂", "Drizzle"
    if code in (61, 63, 65, 66, 67, 80, 81, 82):
        return "☂", "Rain"
    if code in (71, 73, 75, 77, 85, 86):
        return "❄", "Snow"
    if code in (95, 96, 99):
        return "ϟ", "Thunderstorm"
    return "☁", "Unknown conditions"


def fetch_weather(lat, lon):
    # Weather models do not need street-address precision. Never send raw fixes.
    query = urlencode({
        "latitude": f"{lat:.2f}",
        "longitude": f"{lon:.2f}",
        "current": "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m",
        "daily": "temperature_2m_max,temperature_2m_min,precipitation_probability_max",
        "temperature_unit": "celsius",
        "wind_speed_unit": "kmh",
        "timezone": "auto",
        "forecast_days": 1,
    })
    request = Request(
        "https://api.open-meteo.com/v1/forecast?" + query,
        headers={"User-Agent": "tetra-waybar-weather/1.0"},
    )
    with urlopen(request, timeout=12) as response:
        return json.load(response)


def render(data, label):
    current, daily = data["current"], data["daily"]
    temperature = number(current["temperature_2m"])
    icon, description = condition(number(current["weather_code"]), bool(current["is_day"]))
    tooltip = (
        f"{label}\n{description}: {temperature:.0f}°C"
        f" (feels like {number(current['apparent_temperature']):.0f}°C)\n"
        f"Humidity {number(current['relative_humidity_2m']):.0f}% · "
        f"Wind {number(current['wind_speed_10m']):.0f} km/h\n"
        f"Today {number(daily['temperature_2m_min'][0]):.0f}–"
        f"{number(daily['temperature_2m_max'][0]):.0f}°C · "
        f"Rain chance {number(daily['precipitation_probability_max'][0]):.0f}%\n"
        f"Model time: {current['time']} (local)\n"
        "Weather: Open-Meteo · Location: GeoClue/beaconDB\nClick to refresh"
    )
    return {"text": f"{icon} {temperature:.0f}°C", "tooltip": escape(tooltip), "class": "weather"}


def read_cache(path):
    try:
        cached = json.loads(path.read_text())
        age = time.time() - number(cached["fetched_at"])
        if not 0 <= age <= MAX_CACHE_AGE:
            return None
        if not all(isinstance(cached["widget"][key], str) for key in ("text", "tooltip", "class")):
            return None
        return cached
    except (OSError, ValueError, KeyError, TypeError):
        return None


def write_cache(path, widget):
    # Cache only display data, never coordinates, access points or location history.
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            json.dump({"fetched_at": time.time(), "widget": widget}, output)
            output.flush()
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def update(cached):
    try:
        location = locate()
    except Exception:
        # Do not log D-Bus/network exception payloads or actual location data.
        location = MONTERREY
    try:
        return render(fetch_weather(*location[:2]), location[2]), True
    except Exception:
        if cached is not None:
            widget = dict(cached["widget"])
            minutes = int((time.time() - cached["fetched_at"]) / 60)
            widget["text"] += " ⟳"
            widget["class"] = "stale"
            widget["tooltip"] = f"Offline/stale: last successful fetch {minutes} min ago\n" + widget["tooltip"]
            return widget, False
        return {"text": "☁ —", "tooltip": "Weather unavailable; click to retry", "class": "unavailable"}, False


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true")
    args = parser.parse_args()
    os.umask(0o077)
    directory = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-weather"
    try:
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        # Multiple bars share one fetch/cache, rather than duplicate location queries.
        with (directory / "lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            path = directory / "current.json"
            cached = read_cache(path)
            if not args.refresh and cached and time.time() - cached["fetched_at"] < 60:
                widget = cached["widget"]
            else:
                widget, fresh = update(cached)
                if fresh:
                    write_cache(path, widget)
    except OSError:
        widget = {"text": "☁ —", "tooltip": "Weather cache unavailable", "class": "unavailable"}
    print(json.dumps(widget, ensure_ascii=False))


if __name__ == "__main__":
    main()
