"""Summarize one archived test-app run (client reports and warning events)."""
import argparse
import json
import statistics
from pathlib import Path


def distribution(values):
    values = sorted(values)
    if not values:
        return None
    return {'samples': len(values), 'min': round(values[0], 2), 'median': round(statistics.median(values), 2),
            'p95': round(values[min(len(values)-1, int(len(values)*.95))], 2),
            'max': round(values[-1], 2)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--players', type=int, default=4)
    args = parser.parse_args()
    samples = []
    warnings = {'history_limit': 0, 'missing_diff_reference': 0}
    for i in range(args.players):
        data = json.loads((args.directory / f'app-{i}.json').read_text(encoding='utf-8-sig'))
        samples.extend(data.get('network_samples', []))
        for line in (args.directory / f'app-{i}.log').read_text(encoding='utf-8-sig').splitlines():
            # Godot prints both WARNING and the netfox line; count each event once.
            if not line.startswith('WARNING:'):
                continue
            warnings['history_limit'] += 'past the history limit' in line
            warnings['missing_diff_reference'] += 'Reference tick' in line
    result = {'directory': str(args.directory), 'client_warnings': warnings,
              'rtt_ms': distribution([s['rtt_ms'] for s in samples if s['rtt_ms'] > 0]),
              'rollback_ms': distribution([s['rollback_ms'] for s in samples if 'rollback_ms' in s]),
              'rollback_ticks': distribution([s['rollback_ticks'] for s in samples if 'rollback_ticks' in s])}
    result['enet_throttle'] = distribution([t['throttle'] for s in samples for t in s.get('transport', [])])
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
