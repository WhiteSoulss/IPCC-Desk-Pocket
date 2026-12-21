"""Write only the verified, unsigned arm64 program, plist and checked resources."""
from pathlib import Path
import sys
import zipfile

root = Path(__file__).resolve().parents[1]
binary = Path(sys.argv[1])
out = Path(sys.argv[2])
files = [binary, root / "Info.plist", *sorted((root / "payload").iterdir())]
with zipfile.ZipFile(out, "x", compression=zipfile.ZIP_DEFLATED) as z:
    for f in files:
        if f.is_symlink() or not f.is_file():
            raise ValueError(f"Unexpected file {f.name}")
        entry = zipfile.ZipInfo("Payload/IPCCDesk.app/" + f.name)
        entry.create_system = 3
        entry.external_attr = (0o100755 if f == binary else 0o100644) << 16
        z.writestr(entry, f.read_bytes(), compress_type=zipfile.ZIP_DEFLATED)
