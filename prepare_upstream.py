"""Check two upstream source ZIPs and recreate only the public loopback profile."""
import base64
import hashlib
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parent
ARCHIVES = {
    'em_proxy-0.9.3.zip': 'e2a4195fc691e309804eec174d05c986d2c186dce75041e67656f9b83b3566f2',
    'idevice-0.1.68.zip': 'ac6bf929cb2df87211bc9e0eb34c520c0e13293afcaa03cc7a9e0624930e3e7c',
}
PROFILE_HASH = 'fb53f2f835b7265d1622a608715a6a4410d05d525dd24d9533715c6df95bba8b'


def verify_archives():
    for name, digest in ARCHIVES.items():
        path = ROOT / 'upstream' / name
        if path.is_symlink() or not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise SystemExit(f'Missing or mismatched upstream/{name}. See docs/BUILD.md.')


def create_profile():
    verify_archives()
    # These are upstream's public demo values. Never use this fixture for an external tunnel.
    with ZipFile(ROOT / 'upstream/em_proxy-0.9.3.zip') as z:
        def sample(name):
            value = z.read('em_proxy-0.9.3/keys/' + name).strip()
            if len(base64.b64decode(value, validate=True)) != 32:
                raise ValueError('Unexpected sample length')
            return value.decode('ascii')

        profile = f"""[Interface]
PrivateKey = {sample('client_privatekey')}
Address = 10.7.0.10/24

[Peer]
PublicKey = {sample('server_publickey_client')}
AllowedIPs = 10.7.0.1/32
Endpoint = 127.0.0.1:51821
PersistentKeepalive = 25
""".encode('ascii')

    if hashlib.sha256(profile).hexdigest() != PROFILE_HASH:
        raise SystemExit('Unexpected local profile')
    target = ROOT / 'payload/Pocket03.conf'
    if target.is_symlink() or target.parent.is_symlink():
        raise SystemExit('Refusing to follow links')
    if target.exists():
        if target.read_bytes() != profile:
            raise SystemExit('Refusing to replace existing Pocket03.conf')
    else:
        with target.open('xb') as out:
            out.write(profile)
    print('Verified upstream archives and loopback profile.')


if __name__ == '__main__':
    create_profile()
