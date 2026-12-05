#!/usr/bin/env python3
"""Generates the game's sound effects as small mono 16-bit WAV files (client/audio). Everything is synthesised here from
sines and filtered noise with a fixed seed, so the files are original work, reproducible, and free of third-party licences.
Usage: python3 scripts/audio/make_sfx.py [output-dir]"""
import sys, wave, pathlib
import numpy as np

SR = 32000
rng = np.random.default_rng(8)

def t(sec): return np.arange(int(SR * sec)) / SR
def env(n, attack=0.002, decay=0.05):
    x = np.arange(n) / SR
    a = np.minimum(1.0, x / max(attack, 1e-4))
    return a * np.exp(-x / decay)
def lowpass(x, fc):
    a = np.exp(-2 * np.pi * fc / SR); y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x): s = (1 - a) * v + a * s; y[i] = s
    return y
def highpass(x, fc): return x - lowpass(x, fc)
def noise(sec): return rng.standard_normal(int(SR * sec))
def sine(f, sec, phase=0.0): return np.sin(2 * np.pi * f * t(sec) + phase)
def sweep(f0, f1, sec):
    x = t(sec); f = f0 * (f1 / f0) ** (x / sec)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)
def mix(*parts):
    n = max(len(p) for p in parts); out = np.zeros(n)
    for p in parts: out[:len(p)] += p
    return out
def delay(x, sec): return np.concatenate([np.zeros(int(SR * sec)), x])
def bell(f, sec=0.7, bright=1.0):
    x = t(sec); out = np.zeros_like(x)
    for ratio, amp, dec in [(1, 1, 0.45), (2.01, 0.5 * bright, 0.28), (2.76, 0.35 * bright, 0.18), (5.4, 0.18 * bright, 0.08)]:
        out += amp * np.sin(2 * np.pi * f * ratio * x) * np.exp(-x / dec)
    return out * np.minimum(1, x / 0.003)

def ball_hit(pitch=1.0, body=1.0):
    n = int(SR * 0.09)
    click = highpass(noise(0.09), 1800) * env(n, 0.0004, 0.006)
    ring = sine(2900 * pitch, 0.09) * env(n, 0.0004, 0.018) * 0.7 + sine(1450 * pitch, 0.09) * env(n, 0.0004, 0.03) * 0.5
    thock = sine(480 * pitch, 0.09) * env(n, 0.0005, 0.012) * 0.5 * body
    return mix(click * 0.9, ring, thock)
def cushion(pitch=1.0):
    n = int(SR * 0.22)
    thud = sweep(170 * pitch, 80 * pitch, 0.22) * env(n, 0.001, 0.05)
    felt = lowpass(noise(0.22), 900) * env(n, 0.001, 0.025) * 1.6
    return mix(thud, felt)
def pocket():
    n = int(SR * 0.55)
    drop = sweep(260, 95, 0.3) * env(int(SR * 0.3), 0.001, 0.07)
    hollow = lowpass(noise(0.3), 700) * env(int(SR * 0.3), 0.002, 0.05) * 1.2
    out = mix(drop, hollow)
    for k, (d, a) in enumerate([(0.11, 0.8), (0.19, 0.55), (0.25, 0.35), (0.30, 0.2)]):
        out = mix(out, delay(ball_hit(0.55 - 0.04 * k, 0.3) * a * 0.6, d))
    return out
def cue_strike(power=0.7):
    n = int(SR * 0.16)
    tip = highpass(noise(0.16), 2200) * env(n, 0.0003, 0.005)
    knock = sweep(900, 320, 0.16) * env(n, 0.0004, 0.02) * 0.9
    body = sine(150 + 70 * power, 0.16) * env(n, 0.001, 0.04) * (0.4 + 0.5 * power)
    return mix(tip * (0.6 + 0.6 * power), knock, body)
def break_shot():
    out = mix(cue_strike(1.0) * 1.0,
              delay(highpass(noise(0.45), 1200) * env(int(SR * 0.45), 0.001, 0.07) * 1.3, 0.012),
              delay(sweep(260, 70, 0.4) * env(int(SR * 0.4), 0.001, 0.12), 0.01))
    for d in [0.02, 0.035, 0.05, 0.07, 0.09, 0.12, 0.15, 0.19]:
        out = mix(out, delay(ball_hit(rng.uniform(0.85, 1.2)) * rng.uniform(0.5, 0.9), d))
    return out
def ui_tap(): return mix(sine(1900, 0.05) * env(int(SR * 0.05), 0.0005, 0.008), highpass(noise(0.05), 3000) * env(int(SR * 0.05), 0.0003, 0.003) * 0.4)
def ui_toggle(on=True):
    a, b = (880, 1320) if on else (1320, 880)
    return mix(sine(a, 0.18) * env(int(SR * 0.18), 0.001, 0.05), delay(sine(b, 0.18) * env(int(SR * 0.18), 0.001, 0.06), 0.06))
def tick(): return mix(sine(2300, 0.025) * env(int(SR * 0.025), 0.0003, 0.004), highpass(noise(0.025), 4000) * env(int(SR * 0.025), 0.0002, 0.002) * 0.3)
def turn_ping(): return mix(bell(659.3, 0.5, 0.6) * 0.7, delay(bell(880.0, 0.6, 0.6) * 0.7, 0.09))
def foul():
    a = sweep(190, 120, 0.15) * env(int(SR * 0.15), 0.002, 0.07)
    b = sweep(170, 95, 0.2) * env(int(SR * 0.2), 0.002, 0.09)
    return mix(a, delay(b, 0.13))
def place(): return mix(sine(780, 0.07) * env(int(SR * 0.07), 0.0005, 0.012), sine(390, 0.07) * env(int(SR * 0.07), 0.0005, 0.02) * 0.8, highpass(noise(0.07), 2000) * env(int(SR * 0.07), 0.0003, 0.004) * 0.4)
def joined(): return mix(bell(523.3, 0.5, 0.5) * 0.6, delay(bell(784.0, 0.6, 0.5) * 0.6, 0.1), delay(bell(1046.5, 0.8, 0.5) * 0.5, 0.2))
def win():
    out = np.zeros(int(SR * 2.4))
    for k, f in enumerate([523.3, 659.3, 784.0, 1046.5, 1318.5]):
        b = bell(f, 1.2, 1.1) * (0.6 + 0.08 * k); d = int(SR * 0.11 * k); out[d:d + len(b)] += b[:len(out) - d]
    shimmer = highpass(noise(1.6), 5000) * env(int(SR * 1.6), 0.2, 0.6) * 0.06
    out[int(SR * 0.45):int(SR * 0.45) + len(shimmer)] += shimmer
    return out
def lose(): return mix(bell(392.0, 0.9, 0.3) * 0.6, delay(bell(329.6, 1.1, 0.3) * 0.6, 0.18))

def write(path, x, gain=0.9):
    x = np.asarray(x, dtype=np.float64)
    x = x - x.mean()
    fade = min(len(x) // 8, int(SR * 0.01)); x[-fade:] *= np.linspace(1, 0, fade)
    x = np.tanh(1.4 * x / max(1e-9, np.abs(x).max())) / np.tanh(1.4)       # soft limiter, no hard clipping
    pcm = (x * gain * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())

def main():
    out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "client/audio"); out.mkdir(parents=True, exist_ok=True)
    sounds = {"hit_a": ball_hit(1.0), "hit_b": ball_hit(1.12, 0.8), "hit_c": ball_hit(0.9, 1.2),
              "cushion_a": cushion(1.0), "cushion_b": cushion(1.15), "pocket": pocket(),
              "cue_soft": cue_strike(0.25), "cue_mid": cue_strike(0.6), "cue_hard": cue_strike(1.0), "break": break_shot(),
              "ui_tap": ui_tap(), "ui_on": ui_toggle(True), "ui_off": ui_toggle(False), "tick": tick(),
              "turn": turn_ping(), "foul": foul(), "place": place(), "joined": joined(), "win": win(), "lose": lose()}
    for i, f in enumerate([523.3, 587.3, 659.3, 784.0, 880.0, 1046.5]):          # pot streak ladder: C D E G A C
        sounds["pot_%d" % i] = bell(f, 0.8, 1.0)
    for name, x in sounds.items():
        write(out / (name + ".wav"), x)
        # Keep the raw file: sfx.gd reads it directly, so the editor must not convert it to an imported sample.
        (out / (name + ".wav.import")).write_text('[remap]\n\nimporter="keep"\n')
    total = sum(p.stat().st_size for p in out.glob("*.wav"))
    print("%d sounds, %.0f KB in %s" % (len(sounds), total / 1024, out))
main()
