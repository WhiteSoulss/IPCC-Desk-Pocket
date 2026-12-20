"""Regenerate the pinned, firmware-specific table without touching any IPCC."""
import hashlib,json,plistlib,re,sys,zipfile
from pathlib import Path
root=Path(__file__).resolve().parent
dest=root/'payload'
def digest(data):return hashlib.sha256(data).hexdigest()
def check(p, data):
    if '--check' in sys.argv: assert p.read_bytes()==data,p
    else:p.write_bytes(data)
def table():
    entries=json.loads((root/'profiles.json').read_text())
    boards={'iPhone19,2':'V63AP','iPhone19,3':'V64AP','iPhone19,7':'V64SAP','iPhone19,4':'V68AP'}
    seen=set()
    rows=[]
    allstems=set()
    for e in entries:
        model,board,build=e['product'],e['board'],e['build']
        assert boards[model]==board and (model,build) not in seen
        seen.add((model,build))
        url=e['source']
        assert url.startswith('https://updates.cdn-apple.com/') and url.endswith('_'+build+'_Restore.ipsw')
        assert model in url.split('/')[-1].split('_')[0].replace(',iPhone',';iPhone').split(';')
        assert re.fullmatch(r'[a-zA-Z0-9]+',build)
        p=[model,board,build,e['hkVersion'],e['cnVersion'],e['device']]
        for which in ('hk','cn'):
            s=e[which]
            v=e[which+'Version']
            assert re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,3}',v)
            assert s=='CMCC_'+which+'_'+v+'_'+e['group']+'_'+build and re.fullmatch('[0-9a-zA-Z_.-]+',s)
            allstems.add(s)
            path=dest/(s+'.ipcc')
            h=digest(path.read_bytes())
            assert h==e[which+'SHA']
            prefix='Payload/CMCC_'+which+'.bundle/'
            with zipfile.ZipFile(path) as z:
                assert z.testzip() is None
                assert len(set(z.namelist()))==len(z.namelist())
                assert all(f.startswith(prefix) or f=='Payload/' for f in z.namelist())
                files={f[len(prefix):]:z.read(f) for f in z.namelist() if not f.endswith('/')}
            assert all(re.fullmatch(r'(signatures/)?[a-zA-Z0-9_.-]+',k) and '..' not in k and 0<len(x)<=262144 for k,x in files.items())
            info=plistlib.loads(files['Info.plist'])
            assert info['CFBundleVersion']==v and info['CFBundleIdentifier']=='com.apple.CMCC_'+which
            assert 'carrier.plist' in files and 'signatures/common.plist' in files
            assert ('overrides_V64.plist' if board=='V64AP' else 'overrides_V63_V64s_V68.plist') in files
            assert len(files) in (5,6,8,9)
            for k,b in files.items():
                if k.endswith('.plist'):
                    obj=plistlib.loads(b)
                    if k.startswith('signatures/'):
                        assert any(isinstance(val,bytes) and len(val)>50 for key,val in obj.items() if key.startswith('CBSignature'))
                    if k.startswith('overrides_'): assert 'signatures/'+k in files
                if k.endswith('.der.pri'):assert k[:-8]+'.plist' in files
            cache=plistlib.dumps(files,fmt=plistlib.FMT_BINARY,sort_keys=True)
            check(dest/(s+'.dat'),cache)
            p.extend([s,h,digest(cache),len(files)])
        rows.append('    {'+', '.join(json.dumps(s) for s in p)+'},')
    assert {f.stem for f in dest.glob('*.ipcc')}==allstems=={f.stem for f in dest.glob('*.dat')}
    header="""// Generated from profiles.json and unmodified package contents by compile_profiles.py
#pragma once
typedef struct {
    const char *product,*board,*build,*hkVersion,*cnVersion,*device;
    const char *hkStem,*hkSHA,*hkCache; int hkCount;
    const char *cnStem,*cnSHA,*cnCache; int cnCount;
} PocketProfile;
static const PocketProfile pocketProfiles[]={
"""+'\n'.join(rows)+"""
};
#define POCKET_PROFILE_COUNT """+str(len(entries))+"""
static inline const PocketProfile *pocketProfile(int id){
    return id>0&&id<=POCKET_PROFILE_COUNT?&pocketProfiles[id-1]:0;
}
"""
    check(root/'src/Profiles.h',header.encode())
    print('Checked',len(entries),'firmware and board combinations,',len(allstems),'archives')
if __name__=='__main__':table()
