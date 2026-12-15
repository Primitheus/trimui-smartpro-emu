from pathlib import Path
import struct
import sys
import zlib

# TG5040 1.1.1 sunxi_gpt.fex and sys_partition.fex. UDISK is expandable.
SIZE = 8 * 1024**3
PARTS = [
    ('bootloader', 1024, 50175, 'boot-resource.fex'),
    ('env', 50176, 51199, 'env.fex'),
    ('env-redund', 51200, 52223, 'env.fex'),
    ('boot', 52224, 101375, 'boot.fex'),
    ('rootfs', 101376, 1248255, 'rootfs.fex'),
    ('rootfs_data', 1248256, 5442559, 'ext4'),
    ('private', 5442560, 5443583, '-'),
    ('recovery', 5443584, 5476351, 'recovery.fex'),
    ('pstore', 5476352, 5477375, '-'),
    ('UDISK', 5477376, SIZE // 512 - 34, 'ext4'),
]


def check(path, vendor=False):
    path = Path(path)
    if not vendor and path.stat().st_size != SIZE:
        raise ValueError('expected an 8 GiB eMMC')
    with path.open('rb') as f:
        f.seek(512)
        header = bytearray(f.read(512))
        if header[:8] != b'EFI PART':
            raise ValueError('missing GPT')
        length, crc = struct.unpack_from('<II', header, 12)
        header[16:20] = bytes(4)
        if length != 92 or zlib.crc32(header[:length]) != crc:
            raise ValueError('invalid GPT header checksum')
        sector, count, stride, crc = struct.unpack_from('<QIII', header, 72)
        if sector != 2 or stride != 128 or count != (10 if vendor else 128):
            raise ValueError('unexpected GPT format')
        table = f.read(count * stride)
        if len(table) != count * stride or zlib.crc32(table) != crc:
            raise ValueError('invalid GPT partition array')
    for i, (name, start, end, source) in enumerate(PARTS):
        entry = table[i*stride:(i+1)*stride]
        label = entry[56:128].decode('utf-16le').rstrip('\0')
        if vendor and name == 'UDISK':
            end = start + 15
        if (label != name or not any(entry[:16]) or
                struct.unpack_from('<QQ', entry, 32) != (start, end)):
            raise ValueError(f'partition {i+1} does not match TG5040 {name}')
        if vendor and source.endswith('.fex'):
            size = (path.parent / source).stat().st_size
            if not 0 < size <= (end-start+1)*512:
                raise ValueError(f'invalid payload size for {name}')
    if any(table[len(PARTS)*stride:]):
        raise ValueError('unexpected extra partitions')


if __name__ == '__main__':
    action, filename = sys.argv[1:]
    try:
        if action == 'firmware':
            check(Path(filename) / 'sunxi_gpt.fex', True)
            for i, part in enumerate(PARTS, 1):
                print(i, *part)
        elif action == 'disk':
            check(filename)
            devices = {p[0]: f'mmcblk0p{i}' for i, p in enumerate(PARTS, 1)}
            print('/dev/' + devices['rootfs'], ':'.join(f'{k}@{v}' for k,v in devices.items()))
        else:
            sys.exit('expected firmware DIR or disk FILE')
    except (ValueError, OSError, struct.error) as error:
        sys.exit(f'{filename}: {error}')
