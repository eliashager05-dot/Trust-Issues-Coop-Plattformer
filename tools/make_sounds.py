#!/usr/bin/env python3
"""Synthesises every sound effect and the music of the game into assets/audio.

Usage: python3 tools/make_sounds.py
Needs numpy. The output is the same on every run.
"""
import pathlib
import wave

import numpy as np

RATE = 44100
PEAK = 10 ** (-3 / 20)
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "audio"


def times(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def curve(t, *points):
    """Straight lines through (time, value) points."""
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def phase(frequency):
    return 2 * np.pi * np.cumsum(frequency) / RATE


def noise(count, seed):
    return np.random.default_rng(seed).uniform(-1, 1, count)


def band(signal, low, high):
    """Soft band-pass in the frequency domain."""
    spectrum = np.fft.rfft(signal)
    f = np.maximum(np.fft.rfftfreq(len(signal), 1 / RATE), 1e-3)
    gain = 1 / np.sqrt(1 + (low / f) ** 6) / np.sqrt(1 + (f / high) ** 6)
    return np.fft.irfft(spectrum * gain, len(signal))


def voice(frequency, vowels, seed):
    """A buzzing throat behind two moving mouth resonances.

    vowels is a list of (time, first formant, second formant).
    """
    count = len(frequency)
    t = np.arange(count) / RATE
    first = curve(t, *[(v[0], v[1]) for v in vowels])
    second = curve(t, *[(v[0], v[2]) for v in vowels])
    angle = phase(frequency)
    out = np.zeros(count)
    for n in range(1, 26):
        f = frequency * n
        mouth = (
            np.exp(-(((f - first) / 170) ** 2))
            + 0.6 * np.exp(-(((f - second) / 240) ** 2))
            + 0.18 * np.exp(-(((f - 2900) / 500) ** 2))
            + 0.05
        )
        out += np.sin(angle * n) * mouth / n ** 0.6 * (f < 9000)
    return out + 0.05 * band(noise(count, seed), 800, 5000)


def save(name, signal, loop=False, rate=RATE):
    signal = signal - signal.mean()
    if not loop:
        fade_in, fade_out = int(0.002 * RATE), int(0.015 * RATE)
        signal[:fade_in] *= np.linspace(0, 1, fade_in)
        signal[-fade_out:] *= np.linspace(1, 0, fade_out)
    signal = signal / np.abs(signal).max() * PEAK
    with wave.open(str(OUT / f"{name}.wav"), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(rate)
        file.writeframes((signal * 32767).round().astype("<i2").tobytes())


def jump(k):
    t = times(0.34)
    wobble = 1 + 0.16 * np.sin(2 * np.pi * (17 + 2 * k) * t) * np.exp(-5 * t)
    f = curve(t, (0, 170 + 20 * k), (0.12, 390 + 35 * k), (0.34, 520 + 30 * k)) * wobble
    a = phase(f)
    return (np.sin(a) + 0.35 * np.sin(2 * a) + 0.2 * np.sin(3 * a)) * np.exp(-8 * t)


def step(k):
    t = times(0.09)
    tap = band(noise(len(t), 10 + k), 250, 1500 + 250 * k) * np.exp(-65 * t)
    return tap * 1.4 + 0.5 * np.sin(phase(150 + 15 * k - 500 * t)) * np.exp(-45 * t)


def land_soft(k):
    t = times(0.18)
    thud = np.sin(phase(75 + (100 + 15 * k) * np.exp(-30 * t))) * np.exp(-22 * t)
    return thud + band(noise(len(t), 20 + k), 150, 1100) * np.exp(-40 * t)


def land_heavy(k):
    t = times(0.42)
    boom = np.sin(phase(48 + (130 + 20 * k) * np.exp(-18 * t))) * np.exp(-9 * t)
    splat = band(noise(len(t), 30 + k), 200, 2600) * np.exp(-24 * t)
    jelly = np.sin(phase(190 + 60 * np.sin(2 * np.pi * 13 * t))) * np.exp(-9 * t)
    return boom + 0.9 * splat + 0.3 * jelly


def bonk(k):
    t = times(0.4)
    base = 420 + 70 * k
    out = np.zeros(len(t))
    for ratio, level, decay in ((1, 1, 14), (2.76, 0.5, 24), (5.4, 0.25, 40)):
        out += level * np.sin(phase(base * ratio * (1 + 0.25 * np.exp(-50 * t)))) * np.exp(-decay * t)
    return out + 0.6 * band(noise(len(t), 40 + k), 500, 5000) * np.exp(-120 * t)


def waah(k):
    t = times(0.75)
    f = curve(t, (0, 250), (0.12, 430 + 40 * k), (0.4, 370 + 20 * k), (0.75, 190))
    f = f * (1 + 0.05 * np.sin(2 * np.pi * (8 + k) * t))
    env = curve(t, (0, 0), (0.05, 0.7), (0.15, 1), (0.5, 0.8), (0.75, 0))
    return voice(f, [(0, 330, 750), (0.14, 820, 1300), (0.5, 750, 1200), (0.75, 450, 900)], 50 + k) * env


def bump(k):
    t = times(0.22)
    f = (180 + 35 * k) * (1 + 0.8 * np.exp(-28 * t)) * (1 + 0.12 * np.sin(2 * np.pi * 27 * t))
    a = phase(f)
    return (np.sin(a) + 0.4 * np.sin(2 * a)) * np.exp(-16 * t) + band(
        noise(len(t), 60 + k), 300, 1800
    ) * np.exp(-70 * t)


def grab():
    t = times(0.38)
    slap = band(noise(len(t), 70), 700, 4500) * np.exp(-75 * t)
    s = np.maximum(t - 0.07, 0)
    f = curve(t, (0.07, 250), (0.15, 290), (0.38, 200))
    env = curve(t, (0.06, 0), (0.1, 1), (0.22, 0.7), (0.38, 0))
    grunt = voice(f, [(0, 480, 1050), (0.38, 350, 850)], 71) * env * np.exp(-2 * s)
    return slap / np.abs(slap).max() + 0.7 * grunt / np.abs(grunt).max()


def hup():
    t = times(0.26)
    f = curve(t, (0, 260), (0.13, 470), (0.26, 510))
    env = curve(t, (0, 0), (0.03, 0.8), (0.12, 1), (0.17, 0.15), (0.26, 0))
    return voice(f, [(0, 600, 1150), (0.15, 700, 1250)], 80) * env


def recover():
    t = times(0.8)
    out = np.zeros(len(t))
    for i, f in enumerate((880, 1175, 988, 1319, 1568)):
        s = t - i * 0.11
        on = s >= 0
        bird = f * (1 + 0.03 * np.sin(2 * np.pi * 14 * s))
        out += on * np.sin(phase(bird)) * np.exp(-11 * np.maximum(s, 0)) * np.minimum(
            np.maximum(s, 0) / 0.006, 1
        )
    return out


def whistle():
    t = times(2.6)
    f = 1750 * (330 / 1750) ** (t / 2.6) * (1 + 0.025 * np.sin(2 * np.pi * 6.5 * t))
    a = phase(f)
    env = curve(t, (0, 0), (0.08, 1), (2.2, 0.8), (2.6, 0))
    breath = band(noise(len(t), 90), 900, 4000)
    return (np.sin(a) + 0.18 * np.sin(2 * a) + 0.06 * np.sin(3 * a) + 0.06 * breath) * env


def snap(k):
    t = times(0.35)
    f = (120 + 25 * k) * (1 + 1.5 * np.exp(-22 * t)) * (1 + 0.06 * np.sin(2 * np.pi * 31 * t))
    a = phase(f)
    twang = sum(np.sin(n * a) * np.exp(-(8 + 5 * n) * t) / n for n in range(1, 8))
    return twang + band(noise(len(t), 100 + k), 1200, 7000) * np.exp(-110 * t)


def ratchet(k):
    t = times(0.06)
    click = np.sin(2 * np.pi * (1500 + 180 * k) * t) * np.exp(-130 * t)
    click += 0.6 * np.sin(2 * np.pi * (2900 + 250 * k) * t) * np.exp(-190 * t)
    return click + 0.8 * band(noise(len(t), 110 + k), 1000, 7000) * np.exp(-220 * t)


def creak():
    """Fibres slipping one after another. Everything wraps, so it loops cleanly."""
    count = 2 * RATE
    random = np.random.default_rng(120)
    ticks = np.zeros(count)
    at = 0.0
    while at < count:
        place = at / count
        ticks[int(at)] += random.uniform(0.4, 1)
        rate = 62 + 26 * np.sin(2 * np.pi * place) + 12 * np.sin(2 * np.pi * 3 * place)
        at += RATE / rate * random.uniform(0.88, 1.12)
    body = np.fft.rfft(ticks)
    f = np.fft.rfftfreq(count, 1 / RATE)
    gain = sum(
        level / (1 + ((f - centre) / width) ** 2)
        for centre, width, level in ((340, 45, 1), (760, 70, 0.7), (1450, 130, 0.4))
    )
    out = np.fft.irfft(body * gain * (f > 60), count)
    place = np.arange(count) / count
    return out * (0.7 + 0.3 * np.sin(2 * np.pi * 2 * place))


def pitch(note):
    """Frequency of a MIDI note."""
    return 440 * 2 ** ((note - 69) / 12)


def toot(note, seconds, brightness=0.6):
    """A small brass player with more enthusiasm than breath."""
    t = times(seconds)
    f = pitch(note) * (1 - 0.06 * np.exp(-45 * t) + 0.008 * np.sin(2 * np.pi * 6 * t))
    a = phase(f)
    tone = sum(np.sin(n * a) * brightness ** (n - 1) for n in range(1, 8))
    return tone * np.minimum(t / 0.012, 1) * np.minimum((seconds - t) / 0.03, 1)


def pluck(note, seconds):
    t = times(seconds)
    a = phase(np.full(len(t), pitch(note)))
    tone = np.sin(a) + 0.4 * np.sin(4 * a) * np.exp(-30 * t)
    return tone * np.exp(-9 * t) * np.minimum(t / 0.003, 1) * np.minimum((seconds - t) / 0.01, 1)


def sequence(seconds, notes):
    """Mixes (start in seconds, signal, level)."""
    out = np.zeros(int(seconds * RATE))
    for start, signal, level in notes:
        at = int(start * RATE)
        part = signal[: len(out) - at]
        out[at : at + len(part)] += part * level
    return out


def checkpoint():
    tune = [(0, 72), (0.1, 76), (0.2, 79), (0.32, 84)]
    notes = [(at, pluck(note, 0.7), 1) for at, note in tune]
    notes += [(at, toot(note - 12, 0.12 if at < 0.3 else 0.4, 0.4), 0.35) for at, note in tune]
    return sequence(1.05, notes)


def duck():
    t = times(0.2)
    f = curve(t, (0, 330), (0.05, 390), (0.2, 250))
    quack = voice(f, [(0, 750, 1500), (0.2, 950, 1250)], 130) * curve(
        t, (0, 0), (0.015, 1), (0.12, 0.8), (0.2, 0)
    )
    quack = quack / np.abs(quack).max()
    return sequence(1.0, [
        (0, quack, 1), (0.17, quack, 0.8), (0.36, pluck(88, 0.6), 0.6), (0.44, pluck(93, 0.55), 0.6),
    ])


def boioing(k):
    t = times(0.9)
    wobble = 1 + 0.35 * np.sin(2 * np.pi * (11 + k - 4 * t) * t) * np.exp(-3 * t)
    a = phase(curve(t, (0, 110 + 15 * k), (0.15, 260 + 20 * k), (0.9, 330)) * wobble)
    return sum(np.sin(n * a) / n for n in range(1, 6)) * np.exp(-4.2 * t)


def crumble(k):
    t = times(0.75)
    random = np.random.default_rng(140 + k)
    out = 0.15 * band(noise(len(t), 150 + k), 150, 900) * np.exp(-4 * t)
    grain = times(0.05)
    for i in range(32):
        at = int(random.uniform(0, 1) ** 1.5 * 0.66 * RATE)
        chip = band(noise(len(grain), 1000 + 50 * k + i), 300, random.uniform(1200, 4500))
        out[at : at + len(grain)] += chip * np.exp(-90 * grain) * random.uniform(0.3, 1)
    return out


def whack(k):
    t = times(0.5)
    meat = np.sin(phase(65 + (190 + 25 * k) * np.exp(-26 * t))) * np.exp(-11 * t)
    slap = band(noise(len(t), 160 + k), 500, 5000) * np.exp(-60 * t)
    ring = np.sin(phase(560 + 60 * k + 90 * np.exp(-9 * t))) * np.exp(-13 * t)
    return meat + 1.3 * slap + 0.3 * ring


def clunk(base):
    t = times(0.22)
    out = np.sin(phase(base * (0.6 + 0.6 * np.exp(-35 * t)))) * np.exp(-24 * t)
    out += 0.4 * np.sin(2 * np.pi * base * 4.3 * t) * np.exp(-50 * t)
    return out + 0.7 * band(noise(len(t), 170), 400, 3500) * np.exp(-130 * t)


def fanfare():
    """Everything goes well until the very last note."""
    tune = [
        (0, 67, 0.13), (0.15, 67, 0.13), (0.3, 67, 0.13), (0.45, 72, 0.4),
        (0.9, 67, 0.2), (1.12, 72, 0.2), (1.34, 76, 0.55),
    ]
    notes = []
    for at, note, length in tune:
        notes += [(at, toot(note, length), 1), (at, toot(note - 5, length), 0.5)]
    t = times(1.1)
    sour = phase(pitch(78) * curve(t, (0, 1), (0.5, 0.985), (1.1, 0.8)))
    sour = sum(np.sin(n * sour) * 0.6 ** (n - 1) for n in range(1, 8))
    notes.append((2.0, sour * curve(t, (0, 0), (0.02, 1), (0.7, 0.8), (1.1, 0)), 1))
    notes += [(2.0, toot(note, 0.7), 0.5) for note in (60, 67)]
    return sequence(3.15, notes)


def music():
    """Oom-pah for two people who should not be tied together.

    Notes that ring past the end continue at the start, so the loop has no seam.
    """
    beat = 20160
    chords = {
        "C": (48, 55, (64, 67, 72)), "F": (53, 48, (65, 69, 72)), "G": (43, 50, (62, 67, 71)),
        "A": (45, 52, (64, 69, 72)), "D": (50, 45, (62, 66, 69)),
    }
    bars = "C C G C C C D G F C G A F C G C".split()
    # (note, beats) per bar. 0 is a rest.
    melody = [
        [(76, 1), (79, 0.5), (76, 0.5), (72, 1), (0, 1)],
        [(76, 0.5), (77, 0.5), (79, 1), (84, 1), (0, 1)],
        [(83, 1), (79, 0.5), (77, 0.5), (74, 1), (0, 1)],
        [(76, 0.5), (75, 0.5), (76, 0.5), (75, 0.5), (76, 1), (0, 1)],
        [(76, 1), (79, 0.5), (76, 0.5), (72, 1), (0, 1)],
        [(76, 0.5), (77, 0.5), (79, 1), (84, 1), (0, 1)],
        [(81, 0.5), (78, 0.5), (74, 1), (78, 1), (81, 1)],
        [(79, 1.5), (78, 0.5), (79, 1), (0, 1)],
        [(81, 1), (77, 0.5), (81, 0.5), (84, 1.5), (0, 0.5)],
        [(79, 1), (76, 0.5), (79, 0.5), (84, 1.5), (0, 0.5)],
        [(77, 0.5), (76, 0.5), (74, 0.5), (71, 0.5), (67, 1), (0, 1)],
        [(69, 0.5), (71, 0.5), (72, 0.5), (74, 0.5), (76, 1), (0, 1)],
        [(77, 1), (81, 0.5), (77, 0.5), (84, 1), (81, 1)],
        [(79, 0.5), (0, 0.5), (76, 0.5), (0, 0.5), (72, 1), (0, 1)],
        [(74, 0.5), (76, 0.5), (77, 0.5), (78, 0.5), (79, 1), (71, 1)],
        [(72, 1), (0, 1), (60, 0.5), (0, 1.5)],
    ]
    out = np.zeros(beat * 4 * len(bars))

    def add(at, signal, level):
        np.add.at(out, (int(at * beat) + np.arange(len(signal))) % len(out), signal * level)

    second = beat / RATE
    shaker = times(0.05)
    for number, chord in enumerate(bars):
        root, fifth, triad = chords[chord]
        for i, note in enumerate((root, fifth)):
            start = number * 4 + i * 2
            add(start, toot(note, 0.6 * second, 0.65), 0.55)
            for tone in triad:
                add(start + 1, pluck(tone, 0.3), 0.22)
        for eighth in range(8):
            hiss = band(noise(len(shaker), 200 + eighth), 4000, 9000) * np.exp(-90 * shaker)
            add(number * 4 + eighth / 2, hiss, 0.35 if eighth % 2 else 0.15)
        at = number * 4
        for note, length in melody[number]:
            if note:
                add(at, toot(note, 0.85 * length * second, 0.45), 0.4)
                add(at, pluck(note + 12, 0.4), 0.15)
            at += length
    # Halve the sample rate to keep the file small.
    spectrum = np.fft.rfft(out)
    spectrum[np.fft.rfftfreq(len(out), 1 / RATE) > 10000] = 0
    return np.fft.irfft(spectrum, len(out))[::2]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for make, variants in (
        (jump, 3), (step, 3), (land_soft, 2), (land_heavy, 2), (bonk, 2),
        (waah, 3), (bump, 3), (snap, 2), (ratchet, 3),
        (boioing, 2), (crumble, 2), (whack, 2),
    ):
        for k in range(variants):
            save(f"{make.__name__}_{k + 1}", make(k))
    for make in (grab, hup, recover, whistle, checkpoint, duck, fanfare):
        save(make.__name__, make())
    save("plate_down", clunk(170))
    save("plate_up", clunk(250))
    save("creak_loop", creak(), loop=True)
    save("music_loop", music(), loop=True, rate=RATE // 2)


if __name__ == "__main__":
    main()
