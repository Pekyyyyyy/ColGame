"""Measure an idle forwarded room port. Stop if that room port is in use."""
import argparse
import json
import secrets
import socket
import statistics
import threading
import time
from pathlib import Path


def summary(values, sent):
    ordered = sorted(values)
    return {'sent': sent, 'received': len(values), 'loss_percent': round(100 * (sent-len(values))/sent, 2),
            'median_ms': round(statistics.median(values), 2) if values else None,
            'p95_ms': round(ordered[min(len(ordered)-1, int(len(ordered)*.95))], 2) if values else None,
            'max_ms': round(max(values), 2) if values else None,
            'mean_adjacent_jitter_ms': round(statistics.mean(abs(a-b) for a,b in zip(values,values[1:])),2) if len(values)>1 else None}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--host', required=True)
    parser.add_argument('--port', type=int, default=24903)
    parser.add_argument('--samples', type=int, default=100)
    parser.add_argument('--output', required=True)
    args = parser.parse_args()
    nonce = secrets.token_bytes(16)
    stop = threading.Event()
    echo = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    echo.bind(('127.0.0.1', args.port))
    echo.settimeout(.2)
    def serve():
        while not stop.is_set():
            try:
                data, addr = echo.recvfrom(1500)
                if data.startswith(nonce):
                    echo.sendto(data, addr)
            except socket.timeout:
                pass
    worker = threading.Thread(target=serve)
    worker.start()
    values = []
    client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    client.settimeout(.05)
    sent = {}
    start = time.perf_counter()
    sequence = 0
    try:
        while time.perf_counter()-start < args.samples*.1+3:
            now = time.perf_counter()
            if sequence < args.samples and now-start >= sequence*.1:
                packet = nonce+sequence.to_bytes(4,'big')+bytes(236)
                client.sendto(packet,(args.host,args.port))
                sent[sequence] = now
                sequence += 1
            try:
                packet, _ = client.recvfrom(1500)
                if packet.startswith(nonce):
                    index = int.from_bytes(packet[16:20],'big')
                    if index in sent:
                        values.append((time.perf_counter()-sent.pop(index))*1000)
            except socket.timeout:
                pass
            if sequence == args.samples and not sent:
                break
    finally:
        stop.set(); worker.join(); echo.close(); client.close()
    tcp = []
    for _ in range(20):
        before = time.perf_counter()
        try:
            with socket.create_connection((args.host,22),timeout=2):
                tcp.append((time.perf_counter()-before)*1000)
        except OSError:
            pass
        time.sleep(.1)
    report = {'utc':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),
              'relay_udp_rtt':summary(values,args.samples), 'cloud_tcp_connect':summary(tcp,20),
              'udp_samples_ms':values}
    Path(args.output).write_text(json.dumps(report,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k!='udp_samples_ms'},indent=2))


if __name__ == '__main__':
    main()
