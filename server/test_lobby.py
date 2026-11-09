import concurrent.futures
import tempfile
import time
import unittest
from pathlib import Path
from lobby import Lobby, LobbyError, write_json


class ReservationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.directory = Path(self.temp.name)
        self.lobby = Lobby({'runtime': self.temp.name, 'public_host': '127.0.0.1'})
        self.room = {'code': 'ABC234', 'port': 24900, 'directory': self.directory, 'tickets': {}}
        self.status()

    def tearDown(self):
        self.temp.cleanup()

    def status(self, occupied=0, used=None, phase='lobby'):
        write_json(self.directory / 'status.json', {'updated': time.time(), 'occupied': occupied,
                   'used_tickets': used or [], 'phase': phase})

    def test_concurrent_joins_never_overbook_four_seats(self):
        def join(i):
            with self.lobby.lock:
                try:
                    return self.lobby.reserve(self.room, str(i))
                except LobbyError as exc:
                    return exc.status
        with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
            responses = list(pool.map(join, range(16)))
        self.assertEqual(sum(isinstance(r, dict) for r in responses), 4)
        self.assertEqual(responses.count(409), 12)

    def test_consumed_ticket_is_not_counted_twice(self):
        first = self.lobby.reserve(self.room, 'A')
        self.status(occupied=1, used=[first['ticket']])
        for name in ['B', 'C', 'D']:
            self.lobby.reserve(self.room, name)
        with self.assertRaises(LobbyError):
            self.lobby.reserve(self.room, 'E')

    def test_expired_reservations_release_capacity(self):
        for name in ['A', 'B', 'C', 'D']:
            self.lobby.reserve(self.room, name)
        for ticket in self.room['tickets'].values():
            ticket['expires'] = time.time() - 1
        self.assertIn('ticket', self.lobby.reserve(self.room, 'E'))

    def test_playing_room_and_wrong_requests_rejected(self):
        self.status(phase='playing')
        with self.assertRaises(LobbyError):
            self.lobby.reserve(self.room, 'A')
        for path, body in [('/join/ABC234', {'name': 'A', 'build': 'x'}), ('/rooms', {'name': '', 'build': 'x'})]:
            with self.assertRaises(LobbyError):
                self.lobby.handle('POST', path, body, '127.0.0.1')


if __name__ == '__main__':
    unittest.main()
