"""Recheck archived/local profile JSON; write derived reports outside the archive."""
import argparse
import json
import math
import statistics
from pathlib import Path


def stats(values):
    values = sorted(values)
    if not values:
        return {}
    return {
        key: round(value, 3)
        for key, value in (
            ("mean", statistics.mean(values)),
            ("p95", values[int(len(values) * 0.95)]),
            ("max", max(values)),
        )
    }


def analyze(folder):
    paths = sorted(folder.glob("app-*.json"))
    if not paths:
        raise ValueError(f"No app reports in {folder}")
    data = [json.loads(path.read_text(encoding="utf-8-sig")) for path in paths]
    logs = sorted(folder.glob("app-*.log"))
    log_issues = [
        line
        for path in logs
        for line in path.read_text(encoding="utf-8-sig").splitlines()
        if line.startswith(("ERROR:", "SCRIPT ERROR:", "WARNING: Trying to run rollback", "WARNING: Reference tick"))
    ]
    logs_complete = all(path.with_suffix(".log").is_file() for path in paths)
    issues = []
    base = data[0]
    error = 0.0
    for document in data:
        if not document.get("passed"):
            issues.append("probe did not pass")
        if len(document["reports"]) != len(base["reports"]):
            issues.append("round count mismatch")
        for left, right in zip(base["reports"], document["reports"]):
            if left["result"] != right["result"] or left["layout_hash"] != right["layout_hash"]:
                issues.append("result/layout mismatch")
            if len(left["states"]) != len(right["states"]):
                issues.append("state count mismatch")
            for first, second in zip(left["states"], right["states"]):
                if first["id"] != second["id"]:
                    issues.append("actor order mismatch")
                error = max(error, math.dist(first["position"], second["position"]))
    grouped = {"clients": [], "server": []}
    for path, document in zip(paths, data):
        starts = {
            report["result"]["round"]: report["result"]["tick"] - round(report["result"]["elapsed"] * 60)
            for report in document["reports"]
        }
        target = grouped["server" if path.name == "app--1.json" else "clients"]
        target.extend(sample for sample in document["network_samples"] if sample["tick"] >= starts[sample["round"]])
    out = {
        "folder": folder.name,
        "logs_checked": len(logs),
        "logs_complete": logs_complete,
        "runtime_errors": len(log_issues) if logs_complete else None,
        "consistency_issues": sorted(set(issues)),
        "max_position_error": error,
    }
    for name, samples in grouped.items():
        out[name] = {
            "samples": len(samples),
            **{key: stats([sample[key] for sample in samples]) for key in ("rollback_ms", "rollback_ticks", "frame_max_ms", "rtt_ms")},
        }
    return out


def main():
    archive = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", nargs="*", help="Folder names under --input-root; defaults to all local-* folders")
    parser.add_argument("--input-root", type=Path, default=archive / "samples")
    parser.add_argument("--output-dir", type=Path, default=archive.parents[2] / "build" / "ai-stutter-review")
    args = parser.parse_args()
    folders = [args.input_root / name for name in args.folders] if args.folders else sorted(args.input_root.glob("local-*"))
    if not folders:
        parser.error("No profile folders found")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for folder in folders:
        result = analyze(folder)
        (args.output_dir / f"{folder.name}.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(result))


if __name__ == "__main__":
    main()
