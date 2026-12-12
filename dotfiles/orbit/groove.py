"""Ember's offline tape machine. One score drives the MIDI and all six stems."""

from pathlib import Path

import mido
import numpy as np
import soundfile as sf

RATE = 96000
PPQ = 480
KEYS = "C C# D D# E F F# G G# A A# B".split()
TRACKS = ("Kick", "Snap", "Dust", "Sub", "Felt", "Glass")


def midi(path, tracks, bpm, beats):
    song = mido.MidiFile(ticks_per_beat=PPQ)
    tempo = mido.bpm2tempo(bpm)
    conductor = song.add_track("Ember")
    conductor.append(mido.MetaMessage("set_tempo", tempo=tempo))
    conductor.append(mido.MetaMessage("time_signature", numerator=4, denominator=4))
    for name, notes in tracks.items():
        track = song.add_track(name)
        channel = 9 if name in TRACKS[:3] else len(song.tracks) - 2
        events = []
        for start, length, pitch, velocity in notes:
            events.append((start, velocity, pitch))
            events.append((start + length, 0, pitch))
        last = 0
        # Sort note-offs before retriggers on the same tick.
        for tick, velocity, pitch in sorted(events):
            track.append(
                mido.Message(
                    "note_on" if velocity else "note_off",
                    channel=channel,
                    note=pitch,
                    velocity=velocity,
                    time=tick - last,
                )
            )
            last = tick
        track.append(mido.MetaMessage("end_of_track", time=beats * PPQ - last))
    song.save(path)


def score(root, rng):
    # Two four-bar phrases: i9 / VImaj7 / IIImaj7 / VII(add9).
    voicings = [
        (0, [3, 7, 10, 14]),
        (-4, [3, 7, 8, 12]),
        (3, [2, 7, 10, 15]),
        (-2, [0, 5, 10, 14]),
    ]
    tracks = {name: [] for name in TRACKS}
    swing = int(rng.integers(12, 26))
    for bar in range(8):
        bass, chord = voicings[bar % 4]

        def hit(track, step, pitch, velocity, duration=1):
            start = (bar * 16 + step) * 120 + (swing if step % 2 else 0)
            length = duration * 120 - (swing if step % 2 else 0)
            tracks[track].append(
                (start, length, pitch, velocity + int(rng.integers(-5, 6)))
            )

        for step in [0, 6, 10] if bar % 2 == 0 else [0, 7, 10, 14]:
            hit("Kick", step, 36, 119 if step == 0 else 103)
        for step in (4, 12):
            hit("Snap", step, 38, 108)
        if bar in (3, 7):
            hit("Snap", 15, 38, 49)
        for step in range(16):
            if step % 2 == 0 or rng.random() < 0.35:
                hat = 46 if step == 14 and bar % 2 == 0 else 42
                hit("Dust", step, hat, [48, 28, 82, 39][step % 4])
        for step, interval, length in [(0, 0, 5), (6, 12, 2), (10, 0, 4), (15, 7, 1)]:
            hit("Sub", step, root + bass + interval, 110 if step == 0 else 88, length)
        for pitch in chord:
            hit("Felt", 0, root + 12 + pitch, 91, 9)
            hit("Felt", 11, root + 12 + pitch, 64, 3)
        # Leave the first bar open, then answer the phrase in a higher register.
        if bar:
            for step in [2, 5, 8, 14] if bar % 2 else [3, 6, 12]:
                hit("Glass", step, root + 24 + int(rng.choice(chord)), 83, 2)
    return tracks


def voice(track, pitch, gate, rng):
    release = {"Sub": 0.04, "Felt": 0.55, "Glass": 0.48}
    t = np.arange(round((gate + release.get(track, 0.31)) * RATE)) / RATE
    phase = 2 * np.pi * t
    if track == "Kick":
        sweep = 47 * t + 3.8 * (1 - np.exp(-48 * t))
        wave = 0.86 * np.sin(2 * np.pi * sweep) * np.exp(-11 * t)
    elif track == "Snap":
        noise = rng.normal(size=len(t))
        # Three short noise bursts over a falling drum head.
        env = sum(np.where(t >= d, np.exp(-42 * (t - d)), 0) for d in (0, 0.011, 0.022))
        wave = 0.13 * env * np.convolve(noise, np.ones(6) / 3, mode="same")
        wave += 0.38 * np.sin(phase * (174 + 45 * np.exp(-42 * t))) * np.exp(-25 * t)
    elif track == "Dust":
        noise = np.diff(rng.normal(size=len(t) + 1))
        wave = 0.056 * noise * np.exp(-t * (16 if pitch == 46 else 69))
    else:
        p = phase * 440 * 2 ** ((pitch - 69) / 12)
        if track == "Sub":
            wave = 0.45 * np.tanh(1.45 * np.sin(p) + 0.24 * np.sin(2 * p))
        elif track == "Felt":
            drift = 0.33 * np.sin(phase * 0.71)
            wave = (
                0.11
                * (
                    np.sin(p + 0.9 * np.sin(2 * p) * np.exp(-9 * t))
                    + np.sin(1.002 * p + drift)
                )
                * np.exp(-1.35 * t)
            )
        else:
            wave = (
                0.22
                * np.sin(p + 1.8 * np.sin(2.01 * p) * np.exp(-8 * t))
                * np.exp(-5 * t)
            )
        wave *= np.minimum(1, t / (0.012 if track == "Felt" else 0.004))
        wave *= np.exp(-6 * np.maximum(0, t - gate) / release[track])
    wave[:48] *= np.linspace(0, 1, 48)
    wave[-480:] *= np.linspace(1, 0, 480)
    return wave


def render(out, bpm, key, seed):
    rng = np.random.default_rng(seed)
    tracks = score(36 + KEYS.index(key), rng)
    midi(out / "Ember.mid", tracks, bpm, 32)
    beat = RATE * mido.bpm2tempo(bpm) / 1_000_000
    frames = round(32 * beat)
    mix = np.zeros((frames, 2), dtype=np.float32)
    stems = {}
    duck = np.ones(frames, dtype=np.float32)
    for tick, *_ in tracks["Kick"]:
        start = round(tick * beat / PPQ)
        pulse = np.arange(min(round(beat * 0.48), frames - start)) / RATE
        duck[start : start + len(pulse)] -= (
            0.64 * (1 - np.exp(-900 * pulse)) * np.exp(-21 * pulse)
        )

    for track, notes in tracks.items():
        audio = np.zeros_like(mix)
        for tick, duration, pitch, velocity in notes:
            start = round(tick * beat / PPQ)
            signal = voice(track, pitch, duration * beat / PPQ / RATE, rng)
            pan = rng.uniform(-0.48, 0.48) if track in ("Glass", "Felt", "Dust") else 0
            stereo = signal[:, None] * np.sqrt([1 - pan, 1 + pan]) * (velocity / 127)
            # Wrap release tails into the next iteration, including bar 8 → 1.
            n = min(frames - start, len(signal))
            audio[start : start + n] += stereo[:n]
            audio[: len(signal) - n] += stereo[n:]
        if track in ("Sub", "Felt", "Glass"):
            audio *= duck[:, None]
        if track == "Glass":
            dry = audio.copy()
            for tap in range(1, 5):
                echo = dry[:, ::-1] if tap % 2 else dry
                audio += np.roll(echo, round(beat * 0.75 * tap), axis=0) * 0.43**tap
        stems[track] = audio
        mix += audio

    # One gain for the whole session: summing the exports reproduces the preview.
    peak = max(float(np.max(np.abs(x))) for x in [mix, *stems.values()])
    gain = 10 ** (-3 / 20) / peak
    for name, data in {**stems, "Preview": mix}.items():
        sf.write(out / f"{name}.wav", data * gain, RATE, subtype="PCM_24")
    with (out / "Ember.rpp").open("w") as project:
        project.write(f'<REAPER_PROJECT 0.1 "7.0" 0\n  TEMPO {bpm} 4 4\n')
        for name in stems:
            project.write(
                f"""  <TRACK
    NAME "{name}"
    <ITEM
      POSITION 0
      LENGTH {frames / RATE:.10f}
      NAME "{name}"
      <SOURCE WAVE
        FILE "{name}.wav"
      >
    >
  >
"""
            )
        project.write(">\n")
    (out / "Session.txt").write_text(
        f"Ember / {key} minor / {bpm} BPM / 8 bars / 96 kHz, 24 bit\n"
        f"Recreate: studio sketch --bpm {bpm} --key '{key}' --seed {seed}\n"
        "Open Ember.rpp, or import the six stems at bar 1. Preview.wav is the mix.\n"
        "Ember.mid contains the six editable parts, without instruments or echoes.\n"
    )


def flip(source: Path, out: Path, slices, bpm, seed):
    # Read one slice at a time. Never rewrite, move or normalize the input.
    with sf.SoundFile(source) as audio:
        if (
            audio.channels not in (1, 2)
            or not 8000 <= audio.samplerate <= 384000
            or not 0.1 <= audio.frames / audio.samplerate <= 120
        ):
            raise ValueError("Use mono/stereo, 8–384 kHz, between 0.1 and 120 seconds")
        regions = ["<group> loop_mode=one_shot group=1 off_by=1 off_mode=fast"]
        for index in range(slices):
            data = audio.read(
                (index + 1) * audio.frames // slices - audio.tell(),
                dtype="float32",
                always_2d=True,
            )
            n = min(len(data) // 4, round(audio.samplerate * 0.001))
            ramp = np.linspace(0, 1, n)[:, None]
            data[:n] *= ramp
            data[-n:] *= ramp[::-1]
            name = f"Slice-{index + 1:02}.wav"
            sf.write(out / name, data, audio.samplerate, subtype="FLOAT")
            regions.append(f"<region> key={36 + index} sample={name}")
    (out / "Chop.sfz").write_text("\n".join(regions) + "\n")
    for name, order in [
        ("Grid", range(slices)),
        ("Flip", np.random.default_rng(seed).permutation(slices)),
    ]:
        notes = [(i * 120, 120, 36 + int(note), 112) for i, note in enumerate(order)]
        midi(out / f"{name}.mid", {name: notes}, bpm, slices // 4)
