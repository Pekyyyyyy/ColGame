#!/bin/sh
# Prepare a release. Cutover is deliberately separate from installation.
set -eu
bundle=$(realpath "${1:?bundle directory}")
public_host=${2:?public IP or DNS name}
id colgame >/dev/null 2>&1 || useradd --system --home-dir /var/lib/colgame --shell /usr/sbin/nologin colgame
install -d -m 755 /opt/colgame /opt/colgame/server /opt/colgame/probe /etc/colgame
cp -a "$bundle/dist/linux-server/." /opt/colgame/server/
cp -a "$bundle/dist/linux-probe/." /opt/colgame/probe/
chown -R root:root /opt/colgame/server /opt/colgame/probe
chmod 755 /opt/colgame/server/ColGameServer.x86_64 /opt/colgame/probe/ColGameServer.x86_64
install -d -o colgame -g colgame -m 755 /opt/colgame/probe/build
install -m 644 "$bundle/server/lobby.py" /opt/colgame/lobby.py
install -m 644 "$bundle/server/cloud/colgame.service" /etc/systemd/system/colgame.service
install -m 644 "$bundle/server/cloud/colgame-probe.service" /etc/systemd/system/colgame-probe.service
python3 - "$public_host" <<'PY'
import json, sys
from pathlib import Path
base = dict(server_exe='/opt/colgame/server/ColGameServer.x86_64',
            runtime='/var/lib/colgame/rooms', bind='127.0.0.1', http_port=18080,
            public_host=sys.argv[1], first_port=24900, max_rooms=4, max_queue=32, empty_timeout=60)
Path('/etc/colgame/lobby.json').write_text(json.dumps(base, indent=2))
base.update(server_exe='/opt/colgame/probe/ColGameServer.x86_64',
            runtime='/var/lib/colgame-probe/rooms', max_rooms=1, empty_timeout=15,
            test_args=['--ds', '--index=-1', '--players=4'])
Path('/etc/colgame/probe.json').write_text(json.dumps(base, indent=2))
PY
systemctl daemon-reload
echo 'Cloud DS prepared; services not started and relay unchanged.'
