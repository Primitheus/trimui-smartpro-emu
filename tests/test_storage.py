import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import fetch
import layout


def fixture(path, vendor=False, shift=0):
    entries = bytearray(128 * (10 if vendor else 128))
    for i, (name, start, end, source) in enumerate(layout.PARTS):
        if name == 'rootfs':
            start += shift
        if vendor and name == 'UDISK':
            end = start + 15
        if vendor and source.endswith('.fex'):
            (path.parent / source).write_bytes(b'x')
        struct.pack_into('<16s16sQQQ72s', entries, 128*i, b'type', b'id', start,
                         end, 0, name.encode('utf-16le'))
    header = bytearray(512)
    struct.pack_into('<8sII', header, 0, b'EFI PART', 65536, 92)
    struct.pack_into('<QIII', header, 72, 2, len(entries)//128, 128, zlib.crc32(entries))
    struct.pack_into('<I', header, 16, zlib.crc32(header[:92]))
    path.write_bytes(bytes(512) + header + entries)


class StorageTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.gpt = self.base / 'sunxi_gpt.fex'
        fixture(self.gpt, vendor=True)

    def test_vendor(self):
        layout.check(self.gpt, True)

    def test_corruption(self):
        data = bytearray(self.gpt.read_bytes())
        for index in (532, 1056):
            damaged = data.copy()
            damaged[index] ^= 1
            self.gpt.write_bytes(damaged)
            with self.assertRaises(ValueError):
                layout.check(self.gpt, True)

    def test_overflow(self):
        (self.base / 'env.fex').write_bytes(bytes(524289))
        with self.assertRaisesRegex(ValueError, 'payload'):
            layout.check(self.gpt, True)

    def test_shifted_disk_with_valid_checksums(self):
        fixture(self.gpt)
        with patch.object(layout, 'SIZE', self.gpt.stat().st_size):
            layout.check(self.gpt)
            fixture(self.gpt, shift=1)
            with self.assertRaisesRegex(ValueError, 'rootfs'):
                layout.check(self.gpt)

    def test_recovery_and_ambiguity(self):
        for count in (0, 2):
            assets = [{'name': 'sd_recovery_tg5040.zip'}] + [{'name': fetch.ZIP_NAME}]*count
            with patch.object(fetch, 'release', return_value={'assets': assets}):
                with self.assertRaisesRegex(SystemExit, 'exactly one'):
                    fetch.firmware(fetch.FW_TAG, self.base)

    def test_wrong_image_preserves_cache(self):
        cache = self.base / 'firmware/unpacked'
        cache.mkdir(parents=True)
        (cache / 'existing').touch()
        with self.assertRaisesRegex(SystemExit, 'SHA-256'):
            fetch.firmware(self.gpt, self.base)
        self.assertTrue((cache / 'existing').exists())


if __name__ == '__main__':
    unittest.main()
