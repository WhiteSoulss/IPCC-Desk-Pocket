import ctypes as c
import tempfile, os, stat, pathlib, plistlib
P=pathlib.Path
import subprocess
tmp=tempfile.TemporaryDirectory()
so=P(tmp.name)/'libInbox.so'
subprocess.run(['cc','-std=gnu17','-Wall','-Wextra','-Werror','-shared','-fPIC',str(P(__file__).resolve().parent/'src/Inbox.c'),'-o',str(so)],check=True)
x=c.CDLL(str(so))
H=c.c_void_p
for k,v in {
 'deskOpen':(c.c_int,c.c_char_p,c.POINTER(H)),
 'deskOpenRP':(c.c_int,c.c_char_p,c.POINTER(H)),
 'deskPrepare':(c.c_int,c.c_char_p),
 'deskLength':(c.c_ulong,H),
 'deskBytes':(H,H),
 'deskRemoveImportCopy':(c.c_int,H),
 'deskEnd':(None,H)
}.items():
 f=getattr(x,k);f.restype=v[0];f.argtypes=list(v[1:])
def op(path,code,entry=x.deskOpen):
 h=H(123)
 r=entry(None if path is None else bytes(path),c.byref(h))
 assert r==code,(path,r,code)
 assert bool(h)==(code==0)
 return h
def buf(n):return bytes(i%251 for i in range(n))
def count():return len(os.listdir('/dev/fd' if os.uname().sysname=='Darwin' else '/proc/self/fd'))
cases=[]
def test(label):
 def deco(f):
  with tempfile.TemporaryDirectory() as d:
   root=P(d).resolve()
   before=count()
   f(root, root/'Import',root/'Import'/'测试🔑.plist')
   assert before==count(),(before,count())
   cases.append(label)
 return deco
@test('null and no directory')
def a(d,i,p):
 op(None,1);op(b'',1);op(d/'no-dir',1)
 assert x.deskOpen(bytes(d),None)==6
 assert x.deskLength(None)==0 and not x.deskBytes(None) and not x.deskRemoveImportCopy(None)
 x.deskEnd(None)
@test('prepare empty hidden')
def a(d,i,p):
 assert x.deskPrepare(bytes(d))==0 and i.is_dir() and stat.S_IMODE(i.stat().st_mode)==0o700
 assert x.deskPrepare(bytes(d))==0
 op(d,2);(i/'.DS_Store').write_bytes(buf(1000));op(d,2)
for n in [0,1,511,512,513,4095,4096,4097,65535,65536,131071,131072,131073,262144]:
 @test('boundary '+str(n))
 def a(d,i,p):
  op(d,2)
  (i/'.metadata').write_bytes(b'hidden')
  data=buf(n);p.write_bytes(data)
  if n<512 or n>131072:
   op(d,5);assert p.exists();return
  h=op(d,0)
  assert x.deskLength(h)==n and c.string_at(x.deskBytes(h),n)==data
  x.deskEnd(h);assert p.read_bytes()==data
  h=op(d,0)
  assert x.deskRemoveImportCopy(h)==1 and not p.exists()
  assert x.deskRemoveImportCopy(h)==0
  assert (i/'.metadata').read_bytes()==b'hidden'
  x.deskEnd(h)
@test('multiple')
def a(d,i,p):
 op(d,2);p.write_bytes(buf(5000));(i/'b').write_text('a');op(d,3)
@test('Import symlink')
def a(d,i,p):
 (d/'other').mkdir();i.symlink_to(d/'other',True);op(d,1)
@test('Import regular file')
def a(d,i,p):
 i.write_bytes(buf(600));op(d,1)
@test('folder')
def a(d,i,p):
 op(d,2);p.mkdir();op(d,4)
@test('symlink')
def a(d,i,p):
 op(d,2);(d/'target').write_bytes(buf(1000));p.symlink_to(d/'target');op(d,4)
@test('hardlink')
def a(d,i,p):
 op(d,2);(d/'target').write_bytes(buf(1000));os.link(d/'target',p);op(d,4)
@test('fifo')
def a(d,i,p):
 op(d,2);os.mkfifo(p);op(d,4)
@test('no read')
def a(d,i,p):
 op(d,2);p.write_bytes(buf(1000));p.chmod(0);op(d,6)
for mode in ['swap','grow','truncate','sameSize','rename','link','denied']:
 @test(mode)
 def a(d,i,p):
  op(d,2);p.write_bytes(buf(8192));h=op(d,0)
  if mode=='swap':
   t=d/'swap';t.write_bytes(buf(8192));os.replace(t,p)
  elif mode=='grow':p.write_bytes(buf(8193))
  elif mode=='truncate':p.write_bytes(buf(500))
  elif mode=='sameSize':p.write_bytes(b'z'+buf(8191))
  elif mode=='rename':p.rename(d/'moved')
  elif mode=='link':os.link(p,d/'linked')
  elif mode=='denied':i.chmod(0o500)
  assert x.deskRemoveImportCopy(h)==0
  i.chmod(0o700)
  assert (p if mode!='rename' else d/'moved').exists()
  x.deskEnd(h)
@test('repeat 500')
def a(d,i,p):
 op(d,2);p.write_bytes(buf(8192))
 for _ in range(500):x.deskEnd(op(d,0))
def rp(path,code):
 return op(path,code,x.deskOpenRP)
for n in (0,99,100,101,439,511,512,131072,131073):
 @test('RP boundary '+str(n))
 def a(d,i,p):
  rp(d,2)
  data=buf(n);p.write_bytes(data)
  if n<100 or n>131072:
   rp(d,5);assert p.exists();return
  if n<512:op(d,5)
  h=rp(d,0)
  assert x.deskLength(h)==n and c.string_at(x.deskBytes(h),n)==data
  x.deskEnd(h);assert p.read_bytes()==data
  h=rp(d,0)
  assert x.deskRemoveImportCopy(h)==1 and not p.exists()
  x.deskEnd(h)
@test('RP symlink hardlink multiple')
def a(d,i,p):
 rp(d,2);t=d/'raw';t.write_bytes(buf(439))
 p.symlink_to(t);rp(d,4);p.unlink()
 os.link(t,p);rp(d,4);p.unlink()
 p.write_bytes(buf(439));(i/'extra').write_bytes(buf(100));rp(d,3)
 assert t.exists() and p.exists()
@test('RP changed import retained')
def a(d,i,p):
 rp(d,2);p.write_bytes(buf(439));h=rp(d,0)
 p.write_bytes(b'a'*439)
 assert not x.deskRemoveImportCopy(h)
 x.deskEnd(h);assert p.read_bytes()==b'a'*439
for fmt in [plistlib.FMT_BINARY,plistlib.FMT_XML]:
 for combined in [False,True]:
  @test('RP transport '+str((fmt,combined)))
  def a(d,i,p):
   # Synthetic data for the C file reader only. No real private credentials.
   fields=dict(public_key=buf(32),private_key=buf(32),identifier='device-test')
   if combined:fields.update(alt_irk=buf(16),HostCertificate=buf(1024))
   rp(d,2);raw=plistlib.dumps(fields,fmt=fmt);p.write_bytes(raw)
   h=rp(d,0)
   assert plistlib.loads(c.string_at(x.deskBytes(h),x.deskLength(h)))==fields
   x.deskEnd(h);assert p.read_bytes()==raw
# Static guards for the Objective-C-only portion. iOS Keychain requires a real phone.
intake=(P(__file__).resolve().parent/'src/Intake.m').read_text().split('#define RPITEM ')[1]
assert 'personal-remote' in intake and 'SecItemUpdate' not in intake
assert 'personal-local' not in intake and 'savePair(' not in intake and 'forgetPair(' not in intake
assert 'if(status==-25300)d=deskPrimaryRecord();' in intake
assert all(s in intake for s in ('pub.length!=32','priv.length!=32','irk.length!=16','!remoteID(identifier)','deskRPParse(canonical.bytes,canonical.length)'))
assert all(s not in intake for s in ('lockdownd_', 'installation_proxy_', 'deskRPLogin(', 'NSLog', 'printf(', 'HostPrivateKey'))
assert 'kSecValueData:canonical' in intake and 'kSecAttrAccessibleWhenUnlockedThisDeviceOnly' in intake
imp=intake.split('int deskImportRP(void)')[1]
assert imp.index('deskOpenRP(')<imp.index('remoteFields(data)')<imp.index('SecItemAdd(')<imp.index('dedicatedRemote(&status) isEqual:canonical')<imp.index('deskRemoveImportCopy(')
print('PASS',len(cases),cases)
