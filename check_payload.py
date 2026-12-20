"""Limit packaging to the known resources. Run after compile_profiles.py --check."""
import hashlib
import json
from pathlib import Path
from prepare_upstream import PROFILE_HASH

ROOT = Path(__file__).resolve().parent
ASSETS = {
    'AGPL-3.0.txt': '8486a10c4393cee1c25392769ddd3b2d6c242d6ec7928e1414efff7dfb2f07ef',
    'AppIcon1024.png': 'b09face64dd6b2de1862fd2ccd3b8cf5abfbaff974f627a52a440e572ca46fb7',
    'AppIcon20@2x.png': '50ffd9a62082528e4884e09a21c591c4ee9b567336fed0e98636f255e8665ce0',
    'AppIcon20@3x.png': '85dc122590f40fccf16144a435fd60c400853c4a46ddd6a057a312366e3adcd4',
    'AppIcon29@2x.png': 'da7b1d332495ffe8c48d16acef0558bd794ec731b49f4acf02a5f7ef3fe2da5d',
    'AppIcon29@3x.png': '098347cbf29edcc95634b955a93aaec848f521df19bda42d15c11d4c4216f34b',
    'AppIcon40@2x.png': '35af239ed32c3d3d985912561300f89b0fd3b71bed61f52ffa2b35c6ba25f026',
    'AppIcon40@3x.png': '008a8ed3560d39bdfd8df6758dd40929a083831a14c86c2871e18fbed0f95516',
    'AppIcon60@2x.png': '008a8ed3560d39bdfd8df6758dd40929a083831a14c86c2871e18fbed0f95516',
    'AppIcon60@3x.png': 'a9f85797bf0249cb4ed1918487a6192e86fa2a1ca6e1d39f6f85b2f5d35d33d1',
    'CarrierSelector-MIT.txt': '2f161ce82cc6a2a9f5a2635b75f45b40665a32b7527b290809b2fc46f313bf64',
    'idevice-MIT.txt': '131488ce7e302b9f62e3236793e57c86a208d3dfaf03e6d7d03ddc0fc82392ed',
}


def check():
    folder = ROOT / 'payload'
    if folder.is_symlink():
        raise SystemExit('Refusing a resource directory symlink')
    entries = json.loads((ROOT / 'profiles.json').read_text(encoding='utf8'))
    allowed = {row[r] + suffix for row in entries for r in ('hk', 'cn') for suffix in ('.dat', '.ipcc')}
    pinned = dict(ASSETS, **{'Pocket03.conf': PROFILE_HASH})
    actual = {p.name for p in folder.iterdir()}
    if actual != allowed.union(pinned):
        raise SystemExit('Unexpected or missing resources in payload. See docs/BUILD.md.')
    for name in actual:
        path = folder / name
        if path.is_symlink() or not path.is_file():
            raise SystemExit('Unexpected resource type')
        if name in pinned and hashlib.sha256(path.read_bytes()).hexdigest() != pinned[name]:
            raise SystemExit(f'Unexpected contents of {name}')
    print('Verified build resource names and static assets.')


if __name__ == '__main__':
    check()
