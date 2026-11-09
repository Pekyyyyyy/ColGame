import concurrent.futures
import tempfile
import threading
import time
import unittest
from unittest.mock import Mock
from lobby import Lobby, LobbyError


class QueueTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.lobby = Lobby(dict(runtime=self.temp.name, max_rooms=4))
        self.created = []
        self.lobby.create = self.create
        self.lobby.status = lambda room: {'humans': room.get('humans', 0)}
        self.lobby.remove = lambda code: self.lobby.rooms.pop(code, None)

    def tearDown(self):
        self.temp.cleanup()

    def create(self, name, title, build, queued=False):
        with self.lobby.lock:
            if len(self.lobby.rooms) >= 4:
                raise LobbyError(503, 'full')
            self.created.append(name)
            self.lobby.rooms[name] = {'code': name}
            return {'code': name, 'ticket': name}

    def enqueue(self, name):
        return self.lobby.enqueue(name, name, 'build')['queue_token']

    def test_fifo_cancel_and_capacity(self):
        tokens = [self.enqueue(str(i)) for i in range(7)]
        for token in tokens[:4]:
            self.assertIn('ticket', self.lobby.poll_queue(token))
        self.assertEqual(self.lobby.poll_queue(tokens[5])['position'], 2)
        self.lobby.cancel_queue(tokens[4])
        self.assertEqual(self.lobby.poll_queue(tokens[5])['position'], 1)
        self.lobby.cancel_queue(tokens[0])
        self.assertIn('ticket', self.lobby.poll_queue(tokens[5]))
        self.assertEqual(len(self.lobby.rooms), 4)
        self.assertEqual(self.created, ['0', '1', '2', '3', '5'])
        self.assertEqual(self.lobby.poll_queue(tokens[6])['position'], 1)

    def test_simultaneous_poll_never_duplicates_or_overbooks(self):
        tokens = [self.enqueue(str(i)) for i in range(12)]
        for _ in range(3):
            with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
                list(pool.map(self.lobby.poll_queue, tokens * 2))
        self.assertEqual(self.created, ['0', '1', '2', '3'])
        self.assertEqual(len(self.lobby.rooms), 4)

    def test_abandoned_queue_expires_and_admitted_room_survives(self):
        abandoned = self.enqueue('abandoned')
        active = self.enqueue('active')
        self.lobby.queue[abandoned]['expires'] = time.time() - 1
        self.assertIn('ticket', self.lobby.poll_queue(active))
        self.lobby.rooms['active']['humans'] = 1
        self.lobby.queue[active]['expires'] = time.time() - 1
        self.lobby.expire_queue()
        self.assertEqual(self.lobby.queue, {})
        self.assertIn('active', self.lobby.rooms)

    def test_cancel_during_allocation_reclaims_late_room(self):
        entered, release = threading.Event(), threading.Event()
        def slow(*args, **kwargs):
            entered.set()
            release.wait(2)
            return self.create(*args, **kwargs)
        self.lobby.create = slow
        token = self.enqueue('slow')
        with concurrent.futures.ThreadPoolExecutor() as pool:
            future = pool.submit(self.lobby.poll_queue, token)
            self.assertTrue(entered.wait(1))
            self.lobby.cancel_queue(token)
            release.set()
            with self.assertRaises(LobbyError):
                future.result()
        self.assertEqual(self.lobby.rooms, {})

    def test_legacy_create_cannot_jump_queue(self):
        self.enqueue('first')
        with self.assertRaises(LobbyError) as error:
            Lobby.create(self.lobby, 'second', 'second', 'build')
        self.assertEqual(error.exception.status, 503)

    def test_failed_allocation_does_not_block_next_entry(self):
        first, second = self.enqueue('first'), self.enqueue('second')
        self.lobby.create = Mock(side_effect=LobbyError(503, 'startup failed'))
        self.assertIn('error', self.lobby.poll_queue(first))
        self.lobby.create = self.create
        self.assertIn('ticket', self.lobby.poll_queue(second))
