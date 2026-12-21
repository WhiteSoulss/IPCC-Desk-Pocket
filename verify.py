"""Offline verification of the unsigned artifact. Python 3.9+."""
import io, zipfile, plistlib, hashlib, sys
from pathlib import Path
from build import verify
from verify_layout import check_layout
here=Path(__file__).resolve().parent
path=Path(sys.argv[1]) if len(sys.argv)>1 else here.parent/'IPCC-Desk-Pocket-0.15.3-APN.ipa'
prefix='Payload/IPCCDesk.app/'
with zipfile.ZipFile(path) as z:
    assert z.testzip() is None
    expected={'Info.plist','IPCCDesk'}|{p.name for p in (here/'payload').iterdir()}
    assert sorted(z.namelist())==sorted(prefix+k for k in expected)
    assert z.getinfo(prefix+'IPCCDesk').external_attr >> 16 & 0o111
    info=plistlib.loads(z.read(prefix+'Info.plist'))
    assert info==plistlib.loads((here/'Info.plist').read_bytes())
    exe=z.read(prefix+'IPCCDesk')
    import re
    assert not re.search(rb"-----BEGIN (?:RSA |EC )?PRIVATE KEY-----[\r\n]+[a-zA-Z0-9/+]{24}", exe)
    assert str(Path.home()).encode()+b'/' not in exe, "remap local account paths before distribution"
    assert hashlib.sha256((here/'apn/CMHK.xml').read_bytes()).hexdigest()=='51d4c4b3437196c601ffa9df874a68cdf9c286b75a5fb95ad79164fe29c94ab8'
    verify(exe,17<<16)
    check_layout(exe)
    assert info['UIFileSharingEnabled'] and info['LSSupportsOpeningDocumentsInPlace']
    assert info['CFBundleShortVersionString']=='0.15.3' and info['CFBundleVersion']=='18'
    assert info['CFBundleIdentifier']=='net.ipccdesk.pocket'
    assert (here/'apn'/'CMHK.xml').read_bytes() in exe
    assert b'InstallProfileSilent' not in exe and b'net.ipccdesk.pocket.apn.cmhk' in exe
    for key in (b'checkAPN',b'syncCurrentAPN',b'changeAPN',b'restoreHK',b'apn.policy17',b'setSelectedSegmentIndex:',b'com.apple.mobile.MCInstall',b'GetProfileList',b'RemoveProfile',b'InstallProfile'):
        assert key in exe,key
    for label in ('常驻','跟随','关闭','恢复香港原厂配置','安装 cmhk','已安装','未安装','待确认','检查失败'):
        assert label.encode('utf-16le') in exe,label
    assert b'importClassicKeepingRP:' in exe and b'reviewed18' in exe
    assert b'_SecItemUpdate' not in exe
    for label in ('导入传统配对 · 保留 RP','RP 已启用 · 切回传统配对','另存传统配对，保留 RP？'):
        assert label.encode('utf-16le') in exe,label
    for old in (b'UIDocumentPicker',b'initForOpeningContentTypes:',b'_UTTypeItem',b'UniformTypeIdentifiers.framework'):
        assert old not in exe
    for current in (b'ipccImportLocal:',b'Import',b'_openat',b'_fstatat',b'_unlinkat',b'_SecItemCopyMatching'):
        assert current in exe
    assert b'127.0.0.1:51821' in exe and b'Pocket03.conf' in exe
    for m in (b'probeTapped:',b'initWithBlock:',b'setStackSize:',b'PocketLastStep',b'writeToURL:atomically:',b'reviewed15',b'_sigaction',b'_SecCertificateCopyKey',b'_SecKeyCopyPublicKey',b'_SecKeyCreateWithData',b'IPCCDeskReadStatus'):
        assert m in exe,m
    for v in (b'testFiles:',b'com.apple.mobile.heartbeat',b'com.apple.afc',b'com.apple.mobile.installation_proxy',b'UnexpectedEof',b'ConnectionReset',b'BrokenPipe'):
        assert v in exe,v
    assert b'_poll' in exe and b'_arc4random_buf' in exe
    for word in [b'com.apple.mobile.lockdown', b'alternateTapped:', b'personal-local-alt',b'useAlternate',b'early eof']:
        assert word in exe,word
    assert '读取本机配置'.encode('utf-16le') in exe and '重读核对结果'.encode('utf-16le') not in exe
    for v in (b'rpTapped:', b'useRP',b'personal-remote',b'public_key',b'private_key',b'alt_irk',b'identifier',b'com.apple.afc.shim.remote',b'com.apple.mobile.lockdown.remote.trusted',b'com.apple.mobile.installation_proxy.shim.remote'):
        assert v in exe,v
    for t in ['本机 RP 连接超时','本机 RP 连接被拒','上次提交待核对，勿重复切换。','启用 Remote Pairing','导入 Remote Pairing','读取本机配置','深圳 · 中国移动']:
        assert t.encode('utf-16le') in exe,t
    print('Local import and Files flags present, old picker absent.')
    for present in (b'DeskApp',b'DeskScene',b'24D5036h',b'V63AP',b'45412',b'iPhone19,2',b'CarrierBundleInfoArray',b'CarrierBundle',b'com.apple.CMCC_cn',b'com.apple.CMCC_hk',b'InternationalMobileSubscriberIdentity2',b'IntegratedCircuitCardIdentifier2'):
        assert present in exe
    for k in expected-{'Info.plist','IPCCDesk'}:
        assert z.read(prefix+k)==(here/'payload'/k).read_bytes()
    import json
    table=json.loads((here/'profiles.json').read_text())
    found=set()
    pins=(here/'src/Profiles.h').read_text()
    for entry in table:
        for k in ['product','board','build','hkVersion','cnVersion']:
            assert entry[k].encode() in exe,entry[k]
        for cc in ('hk','cn'):
            stem=entry[cc];name='CMCC_'+cc
            packed=z.read(prefix+stem+'.ipcc')
            raw=z.read(prefix+stem+'.dat')
            for data in (packed,raw):
                digest=hashlib.sha256(data).hexdigest()
                assert digest in pins and digest.encode() in exe
            assert stem.encode() in exe and hashlib.sha256(packed).hexdigest()==entry[cc+'SHA']
            items=plistlib.loads(raw)
            info=plistlib.loads(items['Info.plist'])
            assert info['CFBundleIdentifier']=='com.apple.'+name and info['CFBundleVersion']==entry[cc+'Version']
            assert ('overrides_V64.plist' if entry['board']=='V64AP' else 'overrides_V63_V64s_V68.plist') in items
            assert len(items) in (5,6,8,9) and len([k for k in items if k.startswith('signatures/')]) in (2,3)
            with zipfile.ZipFile(io.BytesIO(packed)) as archive:
                assert archive.testzip() is None
                assert sorted(('Payload/'+name+'.bundle/'+k,v) for k,v in items.items())==sorted((p.filename,archive.read(p)) for p in archive.infolist() if not p.is_dir())
            found.add(stem)
    assert len(found)==30 and len(table)==23
    assert {k for k in expected if k.endswith(('.dat','.ipcc'))}=={k+suffix for k in found for suffix in ('.dat','.ipcc')}
    print('PASS 23 models/builds and 30 pinned IPCC archives are intact, including signature files.')
print('Unsigned IPA SHA-256',hashlib.sha256(path.read_bytes()).hexdigest())
