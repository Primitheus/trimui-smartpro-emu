#!/usr/bin/env python3
"""Download or import the pinned Smart Pro firmware.
Usage: fetch.py firmware [v1.1.1|FILE] DATA_DIR
"""
import hashlib, shutil, tempfile
from pathlib import Path
import json, os, ssl, subprocess, sys, urllib.request, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
UA = {'User-Agent': 'trimui-smartpro-emu', 'Accept': 'application/vnd.github+json'}
FW_REPO, FW_TAG = 'trimui/firmware_smartpro', 'v1.1.1'


def _ssl_context():
    """TLS context with the system's CA certificates, wherever the distro
    keeps them (a Python/OpenSSL built elsewhere may not know the path)."""
    ctx = ssl.create_default_context()
    if not ctx.get_ca_certs():
        for f in ('/etc/ssl/certs/ca-certificates.crt',            # Debian, Ubuntu, Arch, Gentoo
                  '/etc/pki/tls/certs/ca-bundle.crt',               # Fedora, RHEL
                  '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem',
                  '/etc/ssl/ca-bundle.pem',                         # openSUSE
                  '/etc/ssl/cert.pem'):                             # Alpine, macOS-like
            if os.path.isfile(f):
                ctx.load_verify_locations(f)
                break
    return ctx


CTX = _ssl_context()


def urlopen(req, timeout):
    return urllib.request.urlopen(req, timeout=timeout, context=CTX)


def release(repo, tag=None):
    url = f'https://api.github.com/repos/{repo}/releases/' + (f'tags/{tag}' if tag else 'latest')
    with urlopen(urllib.request.Request(url, headers=UA), 30) as r:
        return json.load(r)


def download(url, dest):
    if os.path.exists(dest):
        return dest
    part = dest + '.part'
    with urlopen(urllib.request.Request(url, headers={'User-Agent': UA['User-Agent']}), 60) as r:
        total = int(r.headers.get('Content-Length') or 0)
        done = 0
        with open(part, 'wb') as f:
            while True:
                b = r.read(1 << 20)
                if not b:
                    break
                f.write(b)
                done += len(b)
                if total:
                    print(f'\rdownloading {os.path.basename(dest)}: {done * 100 // total}% '
                          f'({done >> 20} / {total >> 20} MB)', end='', file=sys.stderr, flush=True)
    print(file=sys.stderr)
    os.replace(part, dest)
    return dest


ZIP_NAME = 'trimui_tg5040_20251128_v1.1.1.zip'
ZIP_HASH = '43950ed504b83cca2f553168bf8dfcc17e6d689c02dc621f0f0f26954d182d18'
IMAGE_HASH = 'b2c8d1eb3d42aca027babbf9aa038fdcfc60ef4430b529b6e26ccf1280541ebd'


def verify(path, expected):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024**2), b''):
            digest.update(block)
    if digest.hexdigest() != expected:
        sys.exit(f'{path}: SHA-256 mismatch for TG5040 {FW_TAG}, got {digest.hexdigest()}')


def firmware(tag, data):
    base = Path(data).resolve() / 'firmware'
    base.mkdir(parents=True, exist_ok=True)
    if tag == FW_TAG:
        source = base / 'download' / ZIP_NAME
        if not source.exists():
            assets = [a for a in release(FW_REPO, tag)['assets'] if a['name'] == ZIP_NAME]
            if len(assets) != 1:
                sys.exit(f'Expected exactly one {ZIP_NAME} in {FW_REPO} {tag}')
            source.parent.mkdir(exist_ok=True)
            download(assets[0]['browser_download_url'], str(source))
    else:
        source = Path(tag).resolve()
        if not source.is_file():
            sys.exit(f'Expected {FW_TAG} or a local TG5040 ZIP or AWIMG')
    with tempfile.TemporaryDirectory(dir=base) as tmp:
        stage = Path(tmp) / 'unpacked'
        image = source
        if source.suffix.lower() == '.zip':
            verify(source, ZIP_HASH)
            with zipfile.ZipFile(source) as zf:
                names = [n for n in zf.namelist() if n.lower().endswith('.awimg')]
                if len(names) != 1 or Path(names[0]).name != 'trimui_tg5040.awimg':
                    sys.exit('Expected a single trimui_tg5040.awimg')
                image = Path(tmp) / 'trimui_tg5040.awimg'
                with zf.open(names[0]) as src, image.open('wb') as dst:
                    shutil.copyfileobj(src, dst)
        verify(image, IMAGE_HASH)
        subprocess.run([sys.executable, '-I', os.path.join(HERE, 'awimg_unpack.py'),
                        image, stage], check=True)
        subprocess.run([sys.executable, '-I', os.path.join(HERE, 'layout.py'),
                        'firmware', stage], check=True)
        dest = base / 'unpacked'
        previous = Path(tmp) / 'previous'
        if dest.exists():
            dest.rename(previous)
        try:
            stage.rename(dest)
        except OSError:
            if previous.exists():
                previous.rename(dest)
            raise
    print(f'TG5040 {FW_TAG} ready in {dest}')


if __name__ == '__main__':
    args = sys.argv[1:]
    if len(args) in (2, 3) and args[0] == 'firmware':
        firmware(args[1] if len(args) == 3 else FW_TAG, args[-1])
    else:
        sys.exit(__doc__)
