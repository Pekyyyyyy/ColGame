"""Small demo lobby and Windows/Linux DS supervisor. Python standard library only."""
import argparse
import collections
import json
import os
from pathlib import Path
import secrets
import signal
import ssl
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def write_json(path, value):
    temporary = path.with_suffix('.tmp')
    temporary.write_text(json.dumps(value, ensure_ascii=False), encoding='utf-8')
    os.replace(temporary, path)


class LobbyError(Exception):
    def __init__(self, status, message):
        self.status, self.message = status, message


class Lobby:
    def __init__(self, config):
        self.config = config
        self.lock = threading.RLock()
        self.rooms = {}
        self.requests = collections.defaultdict(collections.deque)
        self.queue = {}  # Insertion order is FIFO; tokens are cancellation capabilities.
        self.runtime = Path(config['runtime']).resolve()
        self.runtime.mkdir(parents=True, exist_ok=True)
        self.stopping = threading.Event()

    def status(self, room):
        try:
            data = json.loads((room['directory'] / 'status.json').read_text(encoding='utf-8'))
            if time.time() - data['updated'] < 10:
                return data
        except (OSError, ValueError, KeyError):
            pass
        return None

    def expire_tickets(self, room):
        room['tickets'] = {k: v for k, v in room['tickets'].items() if v['expires'] > time.time()}

    def reserve(self, room, name, creator=False):
        status = self.status(room)
        if not status or status['phase'] != 'lobby':
            raise LobbyError(409, '房间正在开局或暂不可加入。')
        self.expire_tickets(room)
        used = status.get('used_tickets', [])
        pending = sum(token not in used for token in room['tickets'])
        if status['occupied'] + pending >= 4:
            raise LobbyError(409, '房间已满，请选择其他房间。')
        token = secrets.token_urlsafe(32)
        room['tickets'][token] = {'name': name, 'expires': time.time() + 30, 'creator': creator}
        write_json(room['directory'] / 'tickets.json', room['tickets'])
        return {'code': room['code'], 'host': self.config['public_host'],
                'port': room['port'], 'ticket': token}

    def create(self, name, title, build, queued=False):
        with self.lock:
            if not queued and any(q['state'] in ('waiting', 'allocating') for q in self.queue.values()):
                raise LobbyError(503, '已有玩家排队，请使用排队开房。')
            if len(self.rooms) >= self.config.get('max_rooms', 4):
                raise LobbyError(503, '演示房间已用完，请稍后再试。')
            occupied_ports = {r['port'] for r in self.rooms.values()}
            port = next(p for p in range(self.config.get('first_port', 24900),
                                        self.config.get('first_port', 24900) + self.config.get('max_rooms', 4))
                        if p not in occupied_ports)
            code = ''.join(secrets.choice('ABCDEFGHJKLMNPQRSTUVWXYZ23456789') for _ in range(6))
            while code in self.rooms:
                code = ''.join(secrets.choice('ABCDEFGHJKLMNPQRSTUVWXYZ23456789') for _ in range(6))
            directory = self.runtime / secrets.token_hex(12)
            directory.mkdir()
            write_json(directory / 'tickets.json', {})
            write_json(directory / 'managed.json', {'code': code, 'directory': str(directory)})
            command = [str(Path(self.config['server_exe']).resolve()), '--headless',
                       '--log-file', str(directory / 'server.log')]
            if self.config.get('project_path'):
                command += ['--path', str(Path(self.config['project_path']).resolve())]
            if self.config.get('test_scene'):
                command += [self.config['test_scene']]
            command += ['--', '--server', f'--port={port}', f'--managed-config={directory / "managed.json"}']
            command += self.config.get('test_args', [])
            output = (directory / 'process.log').open('wb')
            try:
                process = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT,
                                           creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
            except OSError:
                output.close()
                raise LobbyError(503, '服务器启动失败，请联系演示管理员。')
            room = {'code': code, 'title': title, 'port': port, 'directory': directory,
                    'process': process, 'output': output, 'tickets': {}, 'created': time.time(),
                    'last_active': time.time(), 'build': build}
            self.rooms[code] = room
        # Never hold the global lock while waiting for a child process.
        for _ in range(160):
            if process.poll() is not None or self.stopping.wait(0.05):
                break
            status = self.status(room)
            if status and status['phase'] == 'lobby':
                with self.lock:
                    if status['build'] != build:
                        self.remove(code)
                        raise LobbyError(409, '客户端与服务器版本不一致，请更新游戏。')
                    try:
                        answer = self.reserve(room, name, creator=True)
                    except LobbyError:
                        self.remove(code)
                        raise
                    room['published'] = True
                    return answer
        with self.lock:
            self.remove(code)
        raise LobbyError(503, '服务器未能就绪，请稍后重试。')

    def release_queue_room(self, entry):
        allocation = entry.get('allocation')
        room = self.rooms.get(allocation['code']) if allocation else None
        if room:
            status = self.status(room)
            if not status or not status.get('humans', 0):
                self.remove(room['code'])

    def expire_queue(self):
        for token, entry in list(self.queue.items()):
            if entry['expires'] < time.time():
                del self.queue[token]
                self.release_queue_room(entry)

    def enqueue(self, name, title, build):
        with self.lock:
            self.expire_queue()
            if len(self.queue) >= self.config.get('max_queue', 32):
                raise LobbyError(503, '排队人数已满，请稍后再试。')
            token = secrets.token_urlsafe(32)
            self.queue[token] = dict(name=name, title=title, build=build, state='waiting', expires=time.time() + 60)
            return {'queue_token': token, 'position': sum(q['state'] in ('waiting', 'allocating') for q in self.queue.values())}

    def poll_queue(self, token):
        with self.lock:
            self.expire_queue()
            entry = self.queue.get(token)
            if not entry:
                raise LobbyError(410, '排队已取消或过期，请重新创建房间。')
            entry['expires'] = time.time() + 60
            if entry['state'] == 'ready':
                return entry['allocation']
            if entry['state'] == 'failed':
                return {'error': entry['error']}
            waiting = [q for q in self.queue.values() if q['state'] in ('waiting', 'allocating')]
            position = next(i + 1 for i, q in enumerate(waiting) if q is entry)
            if position != 1 or entry['state'] == 'allocating' or len(self.rooms) >= self.config.get('max_rooms', 4):
                return {'queue_token': token, 'position': position}
            entry['state'] = 'allocating'
        try:
            allocation = self.create(entry['name'], entry['title'], entry['build'], queued=True)
        except LobbyError as exc:
            with self.lock:
                entry.update(state='failed', error=exc.message)
            return {'error': exc.message}
        except Exception:
            with self.lock:
                entry.update(state='failed', error='房间启动失败，请重新排队。')
            raise
        with self.lock:
            entry.update(state='ready', allocation=allocation)
            if self.queue.get(token) is not entry:
                self.release_queue_room(entry)
                raise LobbyError(410, '排队已取消。')
            return allocation

    def cancel_queue(self, token):
        with self.lock:
            entry = self.queue.pop(token, None)
            if entry:
                self.release_queue_room(entry)
            return {'cancelled': True}

    def remove(self, code):
        room = self.rooms.pop(code, None)
        if not room:
            return
        process = room['process']
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        room['output'].close()

    def sweep(self):
        while not self.stopping.wait(1):
            with self.lock:
                self.expire_queue()
                for code, room in list(self.rooms.items()):
                    status = self.status(room)
                    self.expire_tickets(room)
                    if status and status['humans']:
                        room['last_active'] = time.time()
                    if (room['process'].poll() is not None
                            or (not status and time.time() - room['created'] > 15)
                            or (time.time() - room['last_active'] > self.config.get('empty_timeout', 60)
                                and not room['tickets'])):
                        self.remove(code)
                for ip, recent in list(self.requests.items()):
                    while recent and recent[0] < time.time() - 60:
                        recent.popleft()
                    if not recent:
                        del self.requests[ip]

    def handle(self, method, path, body, ip):
        with self.lock:
            token = str(body.get('queue_token', ''))
            # Polling is limited per valid capability, not per shared proxy/NAT IP.
            rate_key = ('queue', token) if path in ('/queue/poll', '/queue/cancel') and token in self.queue else ip
            recent = self.requests[rate_key]
            while recent and recent[0] < time.time() - 60:
                recent.popleft()
            if len(recent) >= 120:
                raise LobbyError(429, '操作过于频繁，请稍后重试。')
            recent.append(time.time())
        if method == 'GET' and path == '/health':
            return {'ok': True}
        if method == 'POST' and path == '/queue/poll':
            return self.poll_queue(token)
        if method == 'POST' and path == '/queue/cancel':
            return self.cancel_queue(token)
        if method == 'GET' and path == '/rooms':
            result = []
            with self.lock:
                for room in self.rooms.values():
                    status = self.status(room)
                    if room.get('published') and status and status['phase'] == 'lobby':
                        self.expire_tickets(room)
                        count = status['occupied'] + sum(t not in status.get('used_tickets', []) for t in room['tickets'])
                        result.append({'code': room['code'], 'title': room['title'],
                                       'players': min(count, 4), 'capacity': 4, 'build': room['build']})
            return {'rooms': result}
        if method == 'POST' and (path in ('/rooms', '/queue') or path.startswith('/join/')):
            name = str(body.get('name', '')).strip()[:24]
            build = str(body.get('build', ''))[:256]
            if not name or not build:
                raise LobbyError(400, '请填写玩家名字并使用兼容的游戏版本。')
            if path == '/rooms':
                return self.create(name, str(body.get('title', '')).strip()[:32] or name + '的房间', build)
            if path == '/queue':
                return self.enqueue(name, str(body.get('title', '')).strip()[:32] or name + '的房间', build)
            code = path.removeprefix('/join/').upper()
            with self.lock:
                room = self.rooms.get(code)
                if not room or not room.get('published'):
                    raise LobbyError(404, '房间不存在或已经关闭。')
                if room['build'] != build:
                    raise LobbyError(409, '客户端与服务器版本不一致，请更新游戏。')
                return self.reserve(room, name)
        raise LobbyError(404, '未找到请求的服务。')

    def close(self):
        self.stopping.set()
        with self.lock:
            for code in list(self.rooms):
                self.remove(code)


def serve(config):
    lobby = Lobby(config)

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_args):
            pass  # Never put admission tokens into request logs.

        def do_GET(self):
            self.respond('GET')

        def do_POST(self):
            self.respond('POST')

        def respond(self, method):
            self.connection.settimeout(15)
            try:
                size = int(self.headers.get('Content-Length', '0'))
                if size < 0 or size > 4096:
                    raise LobbyError(413, '请求内容过大。')
                body = json.loads(self.rfile.read(size)) if size else {}
                if not isinstance(body, dict):
                    raise LobbyError(400, '请求格式不正确。')
                value = lobby.handle(method, self.path, body, self.client_address[0])
                status = 200
            except LobbyError as exc:
                status, value = exc.status, {'error': exc.message}
            except (ValueError, UnicodeError):
                status, value = 400, {'error': '请求格式不正确。'}
            except Exception as exc:
                print('Request failed:', type(exc).__name__, flush=True)
                status, value = 500, {'error': '大厅暂时不可用，请稍后重试。'}
            data = json.dumps(value, ensure_ascii=False).encode('utf-8')
            try:
                self.send_response(status)
                self.send_header('Content-Type', 'application/json; charset=utf-8')
                self.send_header('Content-Length', str(len(data)))
                self.send_header('Cache-Control', 'no-store')
                self.end_headers()
                self.wfile.write(data)
            except (BrokenPipeError, ConnectionResetError):
                pass

    server = ThreadingHTTPServer((config.get('bind', '127.0.0.1'), config.get('http_port', 8080)), Handler)
    if config.get('tls_cert'):
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(config['tls_cert'], config['tls_key'])
        server.socket = context.wrap_socket(server.socket, server_side=True)
    threading.Thread(target=lobby.sweep, daemon=True).start()
    stop_file = lobby.runtime / 'stop'
    stop_file.unlink(missing_ok=True)
    def watch_stop_file():
        while not lobby.stopping.wait(0.2):
            if stop_file.exists():
                server.shutdown()
                return
    threading.Thread(target=watch_stop_file, daemon=True).start()
    print(f'Lobby listening {server.server_address}', flush=True)
    def stop(_signum, _frame):
        threading.Thread(target=server.shutdown, daemon=True).start()
    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGTERM, stop)
    try:
        server.serve_forever()
    finally:
        server.server_close()
        lobby.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--config', required=True)
    args = parser.parse_args()
    config_path = Path(args.config).resolve()
    config = json.loads(config_path.read_text(encoding='utf-8-sig'))
    for key in ['server_exe', 'runtime', 'project_path', 'tls_cert', 'tls_key']:
        if config.get(key):
            config[key] = str((config_path.parent / config[key]).resolve())
    serve(config)
