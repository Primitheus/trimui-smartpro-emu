"""Exercise both real Linux PTYs without touching the system's serial devices."""
import os
import select
import struct
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path


@unittest.skipUnless(sys.platform.startswith('linux'), 'Linux PTYs required')
class ControllerTest(unittest.TestCase):
    def test_serial(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            src = Path(__file__).resolve().parents[1] / 'guest/tools/smartpro-uart.c'
            subprocess.run(['cc', '-Wall', '-Werror', '-DCONTROLLER_DIR="."',
                            '-DPAD_PATH="pad"', src, '-o', base / 'uart'], check=True)
            with (base / 'pad').open('w+b', buffering=0) as pad:
                def publish(bits, lx, ly, rx, ry):
                    pad.seek(0)
                    pad.write(f'{bits:05} {lx:04} {ly:04} {rx:04} {ry:04}\n'.encode())

                def expect(port, keys, x, y):
                    frame = struct.pack('>BBBHHB', 255, 0, keys, x, y, 254)
                    data = b''
                    deadline = time.monotonic() + 2
                    while time.monotonic() < deadline:
                        if select.select([port], [], [], .1)[0]:
                            data += os.read(port.fileno(), 512)
                            if frame in data:
                                return
                    self.fail(f'Expected {frame.hex()}, got {data[-24:].hex()}')

                publish(0, 2150, 2150, 2150, 2150)
                with subprocess.Popen([base / 'uart'], cwd=base) as proc:
                    try:
                        left, right = base / 'ttyS4', base / 'ttyS3'
                        for _ in range(200):
                            if right.exists():
                                break
                            time.sleep(.01)
                        with left.open('rb', buffering=0) as l, right.open('rb', buffering=0) as r:
                            expect(l, 0, 2150, 2150)
                            expect(r, 0, 2150, 2150)
                            publish(0x1004, 1605, 2520, 2520, 1605)
                            expect(l, 4, 1605, 2520)
                            expect(r, 16, 2520, 1605)
                            publish(0, 2150, 2150, 2150, 2150)
                            expect(l, 0, 2150, 2150)
                            expect(r, 0, 2150, 2150)
                        with left.open('rb', buffering=0) as l:
                            expect(l, 0, 2150, 2150)
                    finally:
                        proc.terminate()
