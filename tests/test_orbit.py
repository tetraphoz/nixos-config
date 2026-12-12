"""Headless regression tests. All audio, photos and folder trees are synthetic."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import mido
import numpy as np
from PIL import Image
import soundfile as sf

import groove
import orbit
import proof
import studio


class OrbitTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_no_mount_no_writes(self):
        drive = self.root / "media"
        drive.mkdir()
        with patch.object(studio, "MEDIA", drive), patch.object(orbit, "MEDIA", drive):
            for path in (None, drive / "test"):
                with self.assertRaisesRegex(ValueError, "not mounted"):
                    studio.destination(path, "test")
            self.assertEqual(list(drive.iterdir()), [])
            self.assertEqual(list(orbit.walk([drive])), [])

    def test_never_reuse_existing_export(self):
        out = self.root / "my beat"
        studio.destination(out, "demo")
        with self.assertRaises(FileExistsError):
            studio.destination(out, "demo")
        link = self.root / "link"
        link.symlink_to(out)
        with self.assertRaises(FileExistsError):
            studio.destination(link, "demo")

    def test_picker_preserves_path_not_rendered_text(self):
        paths = [self.root / "a\nb.pdf", self.root / "a b.pdf"]
        for path in paths:
            path.touch()
        with patch("orbit.subprocess.run") as run:
            run.return_value = subprocess.CompletedProcess([], 0, "0\n")
            self.assertEqual(orbit.choose_path("Test", paths), str(paths[0]))
            self.assertEqual(len(run.call_args.kwargs["input"].splitlines()), 2)
            run.return_value = subprocess.CompletedProcess([], 0, "-1")
            with self.assertRaises(ValueError):
                orbit.pick("Test", ["a"])
            run.return_value = subprocess.CompletedProcess([], 1, "")
            with self.assertRaises(SystemExit) as cancelled:
                orbit.pick("Test", ["a"])
            self.assertEqual(cancelled.exception.code, 0)

    def test_discovery_skips_links_hidden_and_build_dirs(self):
        for directory in [
            ".git",
            ".hidden",
            "build",
            "node_modules",
            "backups",
            "sync",
            "notes",
        ]:
            folder = self.root / directory
            folder.mkdir()
            (folder / "doc.PDF").touch()
        (self.root / "notes/loop").symlink_to(self.root)
        (self.root / "link.pdf").symlink_to(self.root / ".hidden/doc.PDF")
        self.assertEqual(
            orbit.files([self.root], {".pdf"}), [self.root / "notes/doc.PDF"]
        )
        self.assertEqual(
            [p for p, repo, _ in orbit.walk([self.root]) if repo], [self.root]
        )

    def test_metadata_not_measured_latency(self):
        data = "key:'clock.rate' value:'96000'\nkey:'clock.quantum' value:'256'\n"
        with patch("studio.subprocess.run") as run:
            run.return_value.stdout = data
            self.assertIn("2.67 ms (default)", studio.clock())
            run.return_value.stdout += "key:'clock.force-quantum' value:'512'"
            self.assertIn("5.33 ms (forced)", studio.clock())
            run.side_effect = subprocess.TimeoutExpired("pw-metadata", 1)
            self.assertEqual(studio.clock(), "PipeWire offline")

    def test_sheet_pairs_camera_files_and_handles_bad_previews(self):
        Image.new("RGB", (100, 50), "red").save(self.root / "frame.jpg")
        (self.root / "frame.dng").touch()
        (self.root / "unreadable.jpg").touch()
        photos = proof.frames(self.root)
        self.assertEqual(len(photos), 2)
        self.assertEqual(photos[0], (self.root / "frame.jpg", True))
        path = self.root / "proof.jpg"
        proof.sheet(self.root, photos, 1, path, Path(os.environ["ORBIT_FONTS"]))
        with Image.open(path) as sheet:
            self.assertEqual(sheet.size, (1600, 1184))
            self.assertFalse(sheet.getexif())
            self.assertGreater(sheet.getpixel((218, 194))[0], 180)

    def test_sketch_timing_headroom_and_mix(self):
        groove.render(self.root, 180, "F#", 52)
        song = mido.MidiFile(self.root / "Ember.mid")
        self.assertEqual([t.name for t in song.tracks[1:]], list(groove.TRACKS))
        self.assertAlmostEqual(song.length, 32 * 60 / 180, places=4)
        mix, rate = sf.read(self.root / "Preview.wav")
        self.assertEqual(rate, 96000)
        self.assertEqual(len(mix), round(song.length * rate))
        self.assertAlmostEqual(np.max(np.abs(mix)), 10 ** (-3 / 20), places=5)
        project = (self.root / "Ember.rpp").read_text()
        total = np.zeros_like(mix)
        for name in groove.TRACKS:
            path = self.root / (name + ".wav")
            self.assertEqual(sf.info(path).subtype, "PCM_24")
            self.assertIn(f'FILE "{path.name}"', project)
            total += sf.read(path)[0]
        self.assertLess(np.max(np.abs(mix - total)), 1e-6)

    def test_chops_preserve_input_and_total_frames(self):
        source = self.root / "sample.wav"
        sf.write(source, np.linspace(-1, 1, 48001), 48000)
        original = source.read_bytes()
        groove.flip(source, self.root, 16, 97, 42)
        self.assertEqual(source.read_bytes(), original)
        parts = sorted(self.root.glob("Slice-*.wav"))
        self.assertEqual(len(parts), 16)
        self.assertEqual(sum(sf.info(p).frames for p in parts), 48001)
        sfz = (self.root / "Chop.sfz").read_text()
        for i, part in enumerate(parts):
            self.assertIn(f"key={36 + i} sample={part.name}", sfz)
        for name in ("Grid", "Flip"):
            song = mido.MidiFile(self.root / (name + ".mid"))
            pitches = [m.note for m in song if m.type == "note_on"]
            self.assertEqual(sorted(pitches), list(range(36, 52)))


if __name__ == "__main__":
    unittest.main()
