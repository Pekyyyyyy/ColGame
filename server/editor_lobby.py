"""Editor-owned source lobby; keep logs and stop children when the editor exits."""
import argparse
import ctypes
import json
import os
from pathlib import Path
import threading
import time
import traceback

from lobby import serve


def watch_editor(pid, stop_file):
    if os.name == 'nt':
        kernel = ctypes.WinDLL('kernel32', use_last_error=True)
        kernel.OpenProcess.argtypes = [ctypes.c_ulong, ctypes.c_bool, ctypes.c_ulong]
        kernel.OpenProcess.restype = ctypes.c_void_p
        kernel.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
        kernel.CloseHandle.argtypes = [ctypes.c_void_p]
        handle = kernel.OpenProcess(0x00100000, False, pid)  # SYNCHRONIZE only
        if not handle:
            stop_file.write_text('editor unavailable', encoding='utf-8')
            return
        try:
            kernel.WaitForSingleObject(handle, 0xFFFFFFFF)
        finally:
            kernel.CloseHandle(handle)
    else:
        while True:
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                break
            time.sleep(1)
    # serve() removes an old stop marker during startup; allow initialization first.
    for _ in range(10):
        stop_file.write_text('editor exited', encoding='utf-8')
        time.sleep(0.5)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--config', required=True)
    parser.add_argument('--editor-pid', required=True, type=int)
    args = parser.parse_args()
    config = json.loads(Path(args.config).read_text(encoding='utf-8'))
    runtime = Path(config['runtime'])
    import contextlib
    with (runtime / 'lobby.log').open('w', encoding='utf-8', buffering=1) as log:
        with contextlib.redirect_stdout(log), contextlib.redirect_stderr(log):
            threading.Thread(target=watch_editor, args=(args.editor_pid, runtime / 'stop'), daemon=True).start()
            try:
                serve(config)
            except Exception:
                traceback.print_exc()
                raise SystemExit(1)
