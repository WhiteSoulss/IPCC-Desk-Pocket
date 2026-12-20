"""Exercise the actual Files export code on Linux using disposable app containers."""
from pathlib import Path
import tempfile,ctypes,subprocess,hashlib,configparser,base64,zipfile
here=Path(__file__).resolve().parent
profile=(here/'payload/Pocket03.conf').read_bytes()
p=configparser.ConfigParser()
p.read_string(profile.decode('ascii'))
assert set(p.sections())=={'Interface','Peer'}
assert set(p['Interface'])=={'address','privatekey'} and p['Interface']['Address']=='10.7.0.10/24'
assert set(p['Peer'])=={'endpoint','allowedips','publickey','persistentkeepalive'}
assert p['Peer']['AllowedIPs']=='10.7.0.1/32' and p['Peer']['Endpoint']=='127.0.0.1:51821'
with zipfile.ZipFile(here/'upstream/em_proxy-0.9.3.zip') as z:
    for section, key, upstream in [('Peer','PublicKey','server_publickey_client'),('Interface','PrivateKey','client_privatekey')]:
        assert base64.b64decode(p[section][key])==base64.b64decode(z.read('em_proxy-0.9.3/keys/'+upstream))
with tempfile.TemporaryDirectory() as d:
    d=Path(d)
    subprocess.run(['cc','-O2','-Wall','-Werror','-fPIC','-shared',str(here/'src/Inbox.c'),'-o',str(d/'test.so')],check=True)
    m=ctypes.CDLL(str(d/'test.so'))
    m.deskWriteConfig.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_ulong]
    m.deskWriteConfig.restype=ctypes.c_int
    export=lambda:m.deskWriteConfig(bytes(d),profile,len(profile))
    f=d/'Pocket03.conf'
    assert export()==1 and f.read_bytes()==profile and export()==1
    f.write_bytes(b'z'*len(profile))
    assert export()==0 and f.read_bytes()==b'z'*len(profile)
    f.unlink()
    private=d/'unrelated'
    private.write_bytes(b'unrelated')
    f.symlink_to(private)
    assert export()==0 and private.read_bytes()==b'unrelated'
print('PASS local WireGuard settings, source keys, export, reopening, mismatch and link protection')
