"""Check encoded asset levels, loop seams and the actual scene_audio_probe mix."""
import importlib.util
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("prepare_audio", ROOT / "tools/prepare_scene_audio.py")
audio = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audio)

for name in ("menu", "battle", "victory", "defeat", "button"):
    path = ROOT / "assets/audio" / (name + ".ogg")
    samples = audio.decode(path)
    peak = 20 * np.log10(np.max(np.abs(samples)))
    assert peak < -2, (name, "asset peak", peak)
    if name != "button":
        loudness = audio.measure(path)["input_i"]
        assert abs(loudness + 23) < .3, (name, "loudness", loudness)
    if name in ("menu", "battle"):
        # A splice should not jump farther than normal nearby waveform changes.
        seam = np.max(np.abs(samples[0] - samples[-1]))
        nearby = np.concatenate((samples[-4410:], samples[:4410]))
        normal = np.quantile(np.abs(np.diff(nearby, axis=0)), .995)
        assert seam < max(normal * 1.5, .002), (name, "loop discontinuity", seam, normal)
        edge_rms = np.sqrt(np.mean(nearby.reshape(20, 441, 2) ** 2, axis=(1, 2)))
        assert edge_rms.min() > edge_rms.mean() * .1, (name, "silent gap at loop")
    print(name, "PASS peak=%.2f dBFS" % peak)

capture = ROOT / "build/scene-audio.wav"
mixed = audio.decode(capture)
peak = 20 * np.log10(np.max(np.abs(mixed)))
assert len(mixed) > audio.RATE * 8, "Probe capture is incomplete"
assert -1.2 < peak <= -.95, ("Six-hit burst failed to exercise the limiter", peak)
assert np.sqrt(np.mean(mixed ** 2)) > .005, "Probe capture is silent"
print("mixed capture PASS peak=%.2f dBFS; no clipping" % peak)
