"""Temporary Linux capacity sampler; does not alter services or game files."""
import json
from pathlib import Path
import sys
import time

runtime = Path('/var/lib/colgame-probe/rooms')
if sys.argv[1] == 'collect':
    records = []
    for directory in runtime.iterdir():
        try:
            code = json.loads((directory / 'managed.json').read_text())['code']
            report_path = directory / 'app--1.json'
            records.append(dict(code=code, report=json.loads(report_path.read_text()) if report_path.exists() else None,
                                log=(directory / 'server.log').read_text(errors='replace')))
        except (OSError, ValueError):
            pass
    print(json.dumps(records))
else:
    cgroup = Path('/sys/fs/cgroup/system.slice/colgame-probe.service')
    for _ in range(int(sys.argv[1])):
        try:
            memory = dict(line.split(':', 1) for line in Path('/proc/meminfo').read_text().splitlines())
            states = []
            for status in runtime.glob('*/status.json'):
                value = json.loads(status.read_text())
                if time.time() - value['updated'] < 3:
                    states.append({key: value[key] for key in ('phase', 'occupied', 'updated')})
            cpu = dict(line.split() for line in (cgroup / 'cpu.stat').read_text().splitlines())
            print(json.dumps(dict(time=time.time(), available_kib=int(memory['MemAvailable'].split()[0]),
                                  memory=int((cgroup / 'memory.current').read_text()),
                                  cpu_usec=int(cpu['usage_usec']), states=states)), flush=True)
        except (OSError, ValueError):
            pass
        time.sleep(1)
