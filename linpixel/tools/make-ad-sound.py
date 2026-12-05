#!/usr/bin/env python3
"""Render assets/sounds/ad-break.wav: a soft, seamlessly looping "please wait" tune.

A warm detuned pad, a quiet bass and a sparse music-box melody over
Fmaj7 - Em7 - Dm7 - Cmaj7 at 76 BPM, softened with a low-pass filter. Every note
that rings past the end wraps around to the start, so the loop has no seam.
Pure standard library, no numpy: python3 tools/make-ad-sound.py
"""
import math
import os
import struct
import wave

SR = 22050
BPM = 76
BEAT = 60.0 / BPM
BARS = 8
N = int(round(BARS * 4 * BEAT * SR))
buf = [0.0] * N


def hz(note):
    """MIDI note number to frequency."""
    return 440.0 * 2 ** ((note - 69) / 12.0)


def add(start_s, length_s, fn):
    """Mix fn(t) into the buffer from start_s for length_s seconds, wrapping around."""
    s0 = int(start_s * SR)
    for i in range(int(length_s * SR)):
        buf[(s0 + i) % N] += fn(i / SR)


def pad_voice(freq, dur, amp):
    attack, release = 1.4, 1.8
    w1, w2 = 2 * math.pi * (freq - 0.3), 2 * math.pi * (freq + 0.3)

    def fn(t):
        if t < attack:
            env = 0.5 - 0.5 * math.cos(math.pi * t / attack)
        elif t < dur:
            env = 1.0
        else:
            env = 0.5 + 0.5 * math.cos(math.pi * min(1.0, (t - dur) / release))
        return amp * env * (math.sin(w1 * t) + math.sin(w2 * t)) * 0.5

    return fn, dur + release


def bass_voice(freq, dur, amp):
    w = 2 * math.pi * freq

    def fn(t):
        env = min(1.0, t / 0.25) * math.exp(-t / (dur * 0.7))
        return amp * env * math.sin(w * t)

    return fn, dur + 1.0


def bell(freq, amp):
    w = 2 * math.pi * freq

    def fn(t):
        env = min(1.0, t / 0.006) * math.exp(-t / 0.85)
        return amp * env * (math.sin(w * t) + 0.22 * math.sin(2 * w * t) * math.exp(-t / 0.3)
                            + 0.06 * math.sin(3 * w * t) * math.exp(-t / 0.15))

    return fn, 4.0


# MIDI notes: F3=53 A3=57 C4=60 E4=64 ...
chords = [
    (41, [53, 57, 60, 64]),  # Fmaj7
    (40, [52, 55, 59, 62]),  # Em7
    (38, [50, 53, 57, 60]),  # Dm7
    (36, [48, 52, 55, 59]),  # Cmaj7
]
# Melody per bar as (beat, index into the chord's tones, octave up); a gentle rise and fall.
patterns = [
    [(0, 0, 12), (1.5, 2, 12), (2.5, 3, 12), (3.5, 1, 24)],
    [(0.5, 3, 12), (2, 2, 12), (3, 1, 12)],
]

bar_len = 4 * BEAT
for c, (root, tones) in enumerate(chords):
    t0 = c * 2 * bar_len
    dur = 2 * bar_len
    for note in tones:
        fn, length = pad_voice(hz(note), dur, 0.045)
        add(t0, length, fn)
    fn, length = bass_voice(hz(root), dur, 0.11)
    add(t0, length, fn)
    for b in range(2):
        for beat, idx, octave in patterns[b]:
            fn, length = bell(hz(tones[idx] + octave), 0.10)
            add(t0 + b * bar_len + beat * BEAT, length, fn)

# Soft one-pole low-pass (~2.4 kHz). Run twice around the loop so the filter state at
# the start matches the end and the seam stays clean.
a = 1 - math.exp(-2 * math.pi * 2400 / SR)
y = 0.0
out = [0.0] * N
for p in range(2):
    for i in range(N):
        y += a * (buf[i] - y)
        if p:
            out[i] = y

peak = max(abs(v) for v in out) or 1.0
gain = 0.5 / peak  # about -6 dBFS

path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds", "ad-break.wav")
os.makedirs(os.path.dirname(path), exist_ok=True)
with wave.open(path, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    loop = b"".join(struct.pack("<h", int(max(-1, min(1, v * gain)) * 32767)) for v in out)
    # Two passes in the file, so a typical 15-30 s ad never reaches the player's loop point.
    w.writeframes(loop * 2)
print(f"wrote {os.path.normpath(path)}: {2 * N / SR:.1f}s")
