#!/usr/bin/env python3
"""Cross-build and check an unsigned arm64 iOS IPA from Objective-C sources.
Requires Python 3.9+, Zig 0.13 (or clang) and LLVM ld64.lld. No Apple SDK.
Set ZIG or CLANG and LD64_LLD if not available in PATH.
Emulated linker descriptions cannot guarantee that iOS exports every symbol.
"""
import argparse, hashlib, os, plistlib, re, shutil, struct, subprocess, sys, tempfile, zipfile
from pathlib import Path
sys.dont_write_bytecode=True
import stubs

HERE=Path(__file__).resolve().parent

def run(cmd, **kw):
    p=subprocess.run([str(c) for c in cmd],**kw)
    if p.returncode:
        raise SystemExit(p.returncode)

def pick_tool(override, names):
    if override: return override
    for item in names:
        found=shutil.which(str(item))
        if found: return found
    raise SystemExit('Tool not found: '+str(names[0]))

def verify(exe, minimum):
    magic,arch,sub,kind,n,sz,flags,_=struct.unpack_from('<8I',exe)
    if (magic,arch,kind)!=(0xfeedfacf,0x100000c,2) or not flags & 0x200000 or not flags & 1:
        raise ValueError('Expected a linked arm64 iOS PIE executable')
    o=32; libs=[]; main=False; target=False; signed=False
    for _ in range(n):
        cmd, size=struct.unpack_from('<II',exe,o)
        if size<8 or o+size>32+sz: raise ValueError('Invalid load command')
        if cmd==0x32:
            plat,ver,sdk=struct.unpack_from('<III',exe,o+8)
            target=(plat==2 and ver==minimum and sdk>=ver)
        if cmd==0x1d: signed=True
        if cmd==0x80000028:
            main=0<struct.unpack_from('<Q',exe,o+8)[0]<len(exe)
        if cmd in (0xc, 0x80000018, 0x8000001f):
            off=struct.unpack_from('<I',exe,o+8)[0]
            path=exe[o+off:o+size].split(b'\0',1)[0].decode()
            if not path.startswith(('/System/Library/Frameworks/','/usr/lib/','@rpath/','@executable_path/Frameworks/')):
                raise ValueError('Unexpected dynamic library '+path)
            libs.append(path)
        o+=size
    if o!=sz+32 or not main or not target or signed:
        raise ValueError('Expected unsigned iOS executable with correct minimum OS and entry point')
    print('arm64 iOS Mach-O, unsigned, PIE, main entry and load commands OK.')
    print('Loaded libraries:',', '.join(libs))

def link(args,lld,objects,libraries,stage,exe):
    for extra in args.symbol:
        if ':' not in extra: raise ValueError('Use --symbol Foundation:_NSExample')
        stubs.add_symbol(*extra.split(':',1))
    for attempt in range(4):
        desc=stubs.generate(stage/'tbd')
        cmd=[lld,'--error-limit=0','-arch','arm64','-platform_version','ios',args.minimum,args.minimum,
             '-no_adhoc_codesign','-e','_main','-dead_strip','-dead_strip_dylibs','-pie','-x','-S',
             '-headerpad','0x400','-o',str(exe)]
        if args.framework or any(i.endswith('.dylib') for i in args.link):
            cmd.extend(['-rpath','@executable_path/Frameworks'])
        cmd.extend(str(x) for x in objects+libraries+desc)
        cmd.extend(args.ldflag)
        proc=subprocess.run(cmd,capture_output=True,text=True)
        if proc.returncode==0:
            if proc.stderr: print(proc.stderr,file=sys.stderr)
            return
        missing=set(re.findall(r'undefined symbol: ([A-Za-z0-9_$]+)',proc.stderr))
        added=0
        if not args.strict and attempt<3:
            for symbol in sorted(missing):
                frame=stubs.framework_for(symbol)
                if not frame or symbol in stubs.SYMBOLS.get(frame,'').split(): continue
                stubs.add_symbol(frame,symbol)
                print('Inferred import, check against public interface:',frame,symbol,file=sys.stderr)
                added+=1
        if not added:
            print(proc.stderr,file=sys.stderr)
            raise SystemExit(proc.returncode)

def copy_tree(source, destination):
    src=Path(source).resolve()
    if not src.is_dir(): raise ValueError('Expected a directory: '+str(src))
    if src in destination.resolve().parents: raise ValueError('Resources cannot contain the build directory')
    destination.mkdir(exist_ok=True,parents=True)
    for item in src.rglob('*'):
        if item.is_symlink(): raise ValueError('Unsupported resource link: '+str(item))
        if item.is_dir() or item.name in ('.DS_Store','embedded.mobileprovision') or '_CodeSignature' in item.parts: continue
        to=destination/item.relative_to(src)
        to.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(item,to)

def package(args):
    zigargs=[pick_tool(os.getenv('ZIG'), ['zig']),'cc','-target','aarch64-ios.'+args.minimum] if not os.getenv('CLANG') else [os.environ['CLANG'],'-target','arm64-apple-ios'+args.minimum]
    lld=pick_tool(os.getenv('LD64_LLD'),[HERE/'tools/usr/lib/llvm-19/bin/ld64.lld','ld64.lld','ld64.lld-19'])
    if not re.fullmatch('[a-zA-Z0-9][A-Za-z0-9_.-]*',args.name): raise ValueError('Use an ASCII executable name without spaces')
    name=args.name
    info=plistlib.loads(Path(args.plist).read_bytes()) if args.plist else {}
    if args.bundle_id: info['CFBundleIdentifier']=args.bundle_id
    info.update(CFBundleExecutable=name,CFBundlePackageType='APPL',CFBundleSupportedPlatforms=['iPhoneOS'],MinimumOSVersion=args.minimum,LSRequiresIPhoneOS=True)
    defaults=dict(CFBundleIdentifier='local.iosdesk.'+name.lower().replace('_','-'),CFBundleName=name,CFBundleDisplayName=name,
                  CFBundleShortVersionString='1.0',CFBundleVersion='1',CFBundleInfoDictionaryVersion='6.0',CFBundleDevelopmentRegion='zh-Hans',
                  UIDeviceFamily=[1],UILaunchScreen={},UIRequiredDeviceCapabilities=['arm64'],UISupportedInterfaceOrientations=['UIInterfaceOrientationPortrait'])
    for k,v in defaults.items(): info.setdefault(k,v)
    minimum=tuple(int(x) for x in args.minimum.split('.'))+(0,0)
    minint=minimum[0]<<16|minimum[1]<<8|minimum[2]
    out=Path(args.output).resolve()
    out.parent.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(prefix='.iosdesk-',dir=out.parent) as td:
        stage=Path(td); app=stage/'Payload'/(name+'.app')
        app.mkdir(parents=True)
        exe=app/name
        if args.resources: copy_tree(args.resources,app)
        if exe.exists(): raise ValueError('Executable name already present in resources')
        (app/'Info.plist').write_bytes(plistlib.dumps(info,fmt=plistlib.FMT_BINARY))
        objects=[]; libraries=[]
        for i,src in enumerate(args.sources):
            obj=stage/('obj%d.o'%i)
            ccflags=['-nostdinc','-fblocks','-Os','-fno-common','-fvisibility=hidden','-Werror=implicit-function-declaration']
            if Path(src).suffix in ('.m','.mm'): ccflags+=['-fobjc-arc','-fobjc-arc-exceptions']
            if Path(src).suffix=='.o':
                objects.append(Path(src).resolve());continue
            run(zigargs+ccflags+args.cflag+['-c',str(Path(src).resolve()),'-o',str(obj)])
            objects.append(obj)
        for linkfile in args.link:
            linkpath=Path(linkfile).resolve()
            libraries.append(linkpath)
            if linkpath.suffix=='.dylib':
                (app/'Frameworks').mkdir(exist_ok=True)
                shutil.copy2(linkpath,app/'Frameworks'/linkpath.name)
        for frame in args.framework:
            fr=Path(frame).resolve()
            sub=plistlib.loads((fr/'Info.plist').read_bytes())['CFBundleExecutable']
            if Path(sub).name!=sub: raise ValueError('Malformed framework')
            libraries.append(fr/sub)
            copy_tree(fr,app/'Frameworks'/fr.name)
        link(args,lld,objects,libraries,stage,exe)
        exe.chmod(0o755)
        verify(exe.read_bytes(),minint)
        archive=stage/'archive.ipa'
        with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=8) as z:
            for item in sorted(app.rglob('*')):
                if item.is_file(): z.write(item,item.relative_to(stage).as_posix())
        root='Payload/'+name+'.app/'
        with zipfile.ZipFile(archive,'r') as z:
            if z.testzip() or not z.getinfo(root+name).external_attr >> 16 & 0o111:
                raise ValueError('Archive CRC or executable mode failed')
            if any(not p.startswith(root) for p in z.namelist()): raise ValueError('Unexpected top-level file')
            if plistlib.loads(z.read(root+'Info.plist'))['CFBundleExecutable']!=name: raise ValueError('Mismatched plist')
        archive.replace(out)
        print(out, out.stat().st_size, 'bytes, SHA-256',hashlib.sha256(out.read_bytes()).hexdigest())
        print('Static checks only. Supply a valid signature and provisioning profile before installation.')

if __name__=='__main__':
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument('sources',nargs='+')
    a.add_argument('--name',default='IPCCDesk')
    a.add_argument('--plist')
    a.add_argument('--bundle-id')
    a.add_argument('--minimum',default='17.0')
    a.add_argument('--resources')
    a.add_argument('--output',required=True)
    a.add_argument('--strict',action='store_true',help='Disable framework inference for unlisted symbols')
    for opt in ('link','framework','symbol','cflag','ldflag'):
        a.add_argument('--'+opt,action='append',default=[])
    package(a.parse_args())
