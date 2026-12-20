"""Namespace one Rust ABI name in the local static-archive copy to allow the two Rust libraries to coexist."""
from pathlib import Path
import sys,hashlib
b=Path(sys.argv[1]).read_bytes()
if hashlib.sha256(b).hexdigest()!='9c4e4129211528b84e1a4ebf0eec49e62ffffcf42e074ab1c8a8475b4bc1e914':
    raise SystemExit('Expected SideStore/em_proxy v0.9.3, static archive ios-arm64')
name=b'_rust_eh_personality\x00';private=b'_empx_eh_personality\x00'
assert len(name)==len(private) and name in b and not private in b
Path(sys.argv[2]).write_bytes(b.replace(name,private))
