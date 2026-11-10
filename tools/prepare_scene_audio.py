"""Prepare the supplied scene audio. Requires Python, NumPy and FFmpeg on PATH."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100


def decode(path):
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le",
        "-ar", str(RATE), "-ac", "2", "-",
    ])
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()


def measure(path):
    run = subprocess.run([
        "ffmpeg", "-hide_banner", "-i", str(path), "-af",
        "loudnorm=I=-23:TP=-2:LRA=11:print_format=json", "-f", "null", "-",
    ], capture_output=True, text=True, check=True)
    start = run.stderr.rfind("{")
    end = run.stderr.find("}", start) + 1
    stats = json.loads(run.stderr[start:end])
    return {key: float(stats[key]) for key in ("input_i", "input_tp", "input_lra")}


def wav(path, samples):
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
        "-ac", "2", "-i", "-", "-c:a", "pcm_f32le", str(path),
    ], input=samples.astype(np.float32).tobytes(), check=True)


def loop_region(samples, start, duration, blend):
    """Keep the exact bar count; blend the tail into the lead-in to loop start."""
    first, count, overlap = round(start * RATE), round(duration * RATE), round(blend * RATE)
    assert first >= overlap and first + count <= len(samples)
    loop = samples[first:first + count].copy()
    weight = np.linspace(0, 1, overlap)[:, None]
    weight = weight * weight * (3 - 2 * weight)
    loop[-overlap:] = loop[-overlap:] * (1 - weight) + samples[first - overlap:first] * weight
    return loop


def one_shot(samples):
    # Keep reverb tails, remove encoder padding, and suppress endpoint clicks.
    active = np.flatnonzero(np.max(np.abs(samples), axis=1) > 10 ** (-60 / 20))
    assert len(active)
    samples = samples[max(0, active[0] - 220):min(len(samples), active[-1] + 882)].copy()
    for end, seconds in ((False, .003), (True, .025)):
        n = min(round(seconds * RATE), len(samples) // 2)
        if end:
            samples[-n:] *= np.linspace(1, 0, n)[:, None]
        else:
            samples[:n] *= np.linspace(0, 1, n)[:, None]
    return samples


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--kenney", type=Path, required=True, help="Extracted Interface Sounds 1.0 folder")
    args = parser.parse_args()
    out = ROOT / "assets/audio"
    work = ROOT / "build/audio-source"
    out.mkdir(parents=True, exist_ok=True)
    work.mkdir(parents=True, exist_ok=True)
    definitions = [
        ("menu", next(args.source.glob("grand_project-*.mp3")), (7.705, 15.36, .06)),
        ("battle", next(args.source.glob("darren_hirst-*.mp3")), (9.025, 90.0, .12)),
        ("victory", args.source / "victory sound.mp3", None),
        ("defeat", args.source / "defeat sound.mp3", None),
        ("button", args.kenney / "Audio/click_003.ogg", None),
    ]
    report = {}
    for name, source, region in definitions:
        samples = decode(source)
        samples = loop_region(samples, *region) if region else one_shot(samples)
        scratch = work / (name + ".wav")
        wav(scratch, samples)
        if name == "button":
            # Sub-400 ms clicks cannot be meaningfully measured with integrated LUFS.
            gain = -20 - 20 * np.log10(np.max(np.abs(samples)))
        else:
            gain = -23 - measure(scratch)["input_i"]
        samples *= 10 ** (gain / 20)
        wav(scratch, samples)
        destination = out / (name + ".ogg")
        subprocess.run([
            "ffmpeg", "-v", "error", "-y", "-i", str(scratch), "-map_metadata", "-1",
            "-c:a", "libvorbis", "-q:a", "5", str(destination),
        ], check=True)
        decoded = decode(destination)
        peak = float(20 * np.log10(np.max(np.abs(decoded))))
        assert peak < -2, (name, peak)
        stats = measure(destination) if name != "button" else {}
        if name != "button":
            assert abs(stats["input_i"] + 23) < .3, (name, stats)
        report[name] = {
            "source": source.name, "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
            "duration": round(len(decoded) / RATE, 4), "peak_dbfs": round(peak, 2),
            "loudness": stats, "loop_region": region,
            "seam_delta_dbfs": round(float(20 * np.log10(np.max(np.abs(decoded[0] - decoded[-1])) + 1e-12)), 2) if region else None,
        }
    shutil.copyfile(args.kenney / "License.txt", out / "Kenney-License.txt")
    (out / "processing.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=True, indent=2))


if __name__ == "__main__":
    main()
