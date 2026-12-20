"""Import all pinned carrier archives offline, leaving existing files intact."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parent


def repack(bundle):
    if bundle.is_symlink() or not bundle.is_dir():
        raise ValueError(f"Missing or invalid bundle: {bundle}")
    prefix = f"Payload/{bundle.name}/"
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as archive:
        for directory in ("Payload/", prefix, prefix + "signatures/"):
            entry = zipfile.ZipInfo(directory)
            entry.create_system = 3
            entry.external_attr = 0x41ED0010
            archive.writestr(entry, b"")
        for source in sorted(bundle.rglob("*")):
            if source == bundle / "signatures" and source.is_dir() and not source.is_symlink():
                continue
            if source.is_symlink() or not source.is_file() or source.stat().st_size > 262144:
                raise ValueError(f"Unexpected bundle entry: {source}")
            entry = zipfile.ZipInfo(prefix + source.relative_to(bundle).as_posix())
            entry.create_system = 3
            entry.external_attr = 0x81A40000
            archive.writestr(entry, source.read_bytes(), zipfile.ZIP_DEFLATED, compresslevel=6)
    return out.getvalue()


def prepare(source):
    dest = ROOT / "payload"
    if dest.is_symlink() or not dest.is_dir():
        raise ValueError(f"Missing or invalid destination: {dest}")
    verified = {}
    for row in json.loads((ROOT / "profiles.json").read_text(encoding="utf-8")):
        for region in ("hk", "cn"):
            stem = row[region]
            if not all(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", field)
                       for field in (stem, row["build"], row["group"])):
                raise ValueError("Invalid path in profiles.json")
            name = stem + ".ipcc"
            if name not in verified:
                ipcc = source / name
                bundle = source / row["build"] / row["group"] / f"CMCC_{region}.bundle"
                if ipcc.is_symlink():
                    raise ValueError(f"Unexpected link: {ipcc}")
                verified[name] = ipcc.read_bytes() if ipcc.is_file() else repack(bundle)
            if hashlib.sha256(verified[name]).hexdigest() != row[region + "SHA"]:
                raise ValueError(f"SHA-256 mismatch: {name}")
    for name, data in verified.items():
        target = dest / name
        if target.is_symlink() or (target.exists() and target.read_bytes() != data):
            raise ValueError(f"Refusing to overwrite: {target}")
    for name, data in verified.items():
        if not (dest / name).exists():
            with (dest / name).open("xb") as output:
                output.write(data)
    print(f"Verified {len(verified)} IPCC files. Run python3 -B compile_profiles.py next.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Directory of IPCCs or BUILD/GROUP/CMCC_{cn,hk}.bundle directories")
    try:
        prepare(parser.parse_args().source)
    except (OSError, ValueError) as error:
        parser.error(str(error))
