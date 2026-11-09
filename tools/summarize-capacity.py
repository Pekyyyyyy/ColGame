import json
from pathlib import Path
import statistics
import sys

root = Path(sys.argv[1])
metrics = []
for line in Path('build/capacity-metrics.jsonl').read_text(encoding='utf-8-sig').splitlines():
    try:
        metrics.append(json.loads(line))
    except ValueError:
        pass  # The live sampler may still be writing its final line.
cpu = []
memory = []
available = []
rooms = int(sys.argv[2])
for before, after in zip(metrics, metrics[1:]):
    playing = sum(s.get('phase') == 'playing' for s in after['states'])
    if playing == rooms and len(after['states']) == rooms:
        dt = after['time'] - before['time']
        used = after['cpu_usec'] - before['cpu_usec']
        if used >= 0:
            cpu.append(used / (dt * 10000))
        memory.append(after['memory'] / 1024**2)
        available.append(after['available_kib'] / 1024)
rtt = []
frames = []
warnings = 0
for report in root.glob('room-*/app-*.json'):
    data = json.loads(report.read_text(encoding='utf-8-sig'))
    if report.name == 'app--1.json':
        frames.append(data['max_frame_ms'])
    else:
        rtt.extend(s['rtt_ms'] for s in data['network_samples'])
for log in root.glob('room-*/app-*.log'):
    text = log.read_text(encoding='utf-8-sig')
    warnings += text.count('past the history limit')
print(json.dumps(dict(rooms=rooms, simultaneous_playing_seconds=len(cpu),
    cpu_percent_one_core_median=statistics.median(cpu) if cpu else None,
    peak_cgroup_mib=max(memory, default=0), min_vm_available_mib=min(available, default=0),
    rtt_median=statistics.median(rtt) if rtt else None,
    rtt_p95=sorted(rtt)[int(len(rtt)*.95)] if rtt else None,
    server_max_frame_ms=frames, history_warnings=warnings), indent=2))
