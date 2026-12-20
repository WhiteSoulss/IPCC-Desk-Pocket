"""Exercise the real C reader through a local mock of idevice/plist_ffi.
Synthetic, memory-only test data. No phone, private files, user IDs or network.
"""
import ctypes as c
import copy
import json
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
profiles = json.loads((HERE/'profiles.json').read_text())
models = {(p['product'],p['board'],p['build']):i for i,p in enumerate(profiles,1)}
assert profiles and len(models) == len(profiles), 'Duplicate or missing model/build tuple'
# Separate translation unit to avoid changing implementation headers. The
# 64-bit lengths and enum values follow plist_ffi 0.1.6, as in the iOS build.
MOCK = r"""
#include "src/Ffi.h"
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <assert.h>
typedef struct Value {
    int kind;
    uint64_t n;
    const char *text;
    struct Value **values;
    const char **keys;
    int outstanding;
} Value;
static int open_nodes, open_errors;
static int fault;
static int token;
static Value *look(Value *d, const char *key) {
    assert(d && key);
    if (d->kind==5)
        for (uint64_t i=0;i<d->n;i++)
            if (!strcmp(d->keys[i], key)) return d->values[i];
    return NULL;
}
void *lockdownd_get_value(void *ld, const char *key, const char *domain, void **out) {
    assert(ld && key && !domain && out);
    Value *p = look(ld, key);
    if (!strcmp(key,"CarrierBundleInfoArray")) {
        if (fault==1) p=NULL;
        if (fault==2) { *out=NULL; return NULL; }
    }
    if (!p) { *out=NULL; open_errors++; return &token; }
    p->outstanding++; open_nodes++; *out=p; return NULL;
}
void idevice_error_free(void *e){ assert(e==&token && open_errors>0);open_errors--; }
void plist_free(void *node){
    if(!node)return;
    Value *p=node;assert(p->outstanding>0 && open_nodes>0);p->outstanding--;open_nodes--;
}
int plist_get_node_type(void *node){ assert(node);return ((Value*)node)->kind; }
unsigned plist_array_get_size(void *node){
    Value *v=node;assert(v);return v->kind==4 ? (unsigned)v->n : 0;
}
void *plist_array_get_item(void *node,unsigned i){
    Value *v=node;assert(v);
    if (fault==3 && i==0) return NULL;
    return v->kind==4 && i<v->n ? v->values[i]:NULL;
}
void *plist_dict_get_item(void *node, const char *key){ return look(node,key); }
const char *plist_get_string_ptr(void *node, unsigned long long *len){
    Value *v=node;assert(v && len);
    if(v->kind!=3)return NULL;
    if (fault==4 && v->n==6 && !memcmp(v->text,"74.5.1",6)) {
        *len=UINT64_MAX; return v->text;
    }
    if (fault==5 && v->n==6 && !memcmp(v->text,"74.5.1",6)) {
        *len=v->n;return NULL;
    }
    *len=v->n;
    return v->text;
}
void plist_get_uint_val(void *node,unsigned long long *x){
    Value *v=node; assert(v && x); if(v->kind==1)*x=v->n;
}
void test_fault(int f){assert(!open_nodes && !open_errors);fault=f;}
"""
class Line(c.Structure):
    _fields_ = [('slot',c.c_int),('carrier',c.c_int),('selector',c.c_char*80),('profile',c.c_int)]
class Node(c.Structure):
    pass
Ptr = c.POINTER(Node)
Node._fields_ = [('kind',c.c_int),('n',c.c_uint64),('text',c.c_char_p),
                 ('values',c.POINTER(Ptr)),('keys',c.POINTER(c.c_char_p)),('outstanding',c.c_int)]

def tree(x):
    if isinstance(x,(bytes,str)):
        b=x.encode() if isinstance(x,str) else x
        # Extra bytes after the valid slice catch accidental strlen()s.
        return Node(3,len(b),b+b'!!')
    if isinstance(x,int):
        return Node(1,x)
    if isinstance(x,dict):
        keys=(c.c_char_p*len(x))(*(k.encode() for k in x))
        values=(Ptr*len(x))(*(c.pointer(tree(a)) for a in x.values()))
        return Node(5,len(x),None,values,keys)
    if isinstance(x,list):
        values=(Ptr*len(x))(*(c.pointer(tree(a)) for a in x))
        return Node(4,len(x),None,values)
    return Node(0,0)

IM='InternationalMobileSubscriberIdentity'
IC='IntegratedCircuitCardIdentity'
ALT='IntegratedCircuitCardIdentifier'
ROWS='CarrierBundleInfoArray'
BID='CFBundleIdentifier'
VER='CFBundleVersion'
im='45412'+'0'*10
ic='89852'+'0'*14
hk={'MCC':'454','MNC':'12','Slot':'kOne',BID:'com.apple.CMCC_hk',VER:'74.5.1',IM:im,IC:ic}
other={'MCC':'460','MNC':'11','Slot':'kTwo',BID:'com.apple.ChinaTelecom_USIM_cn',VER:'74.5.2',
       IM:'46011'+'1'*10,IC:'89860'+'1'*14}
base={'ProductType':'iPhone19,2','HardwareModel':'V63AP','BuildVersion':'24D5036h',ROWS:[hk,other]}
selector=(im+'_ID-'+ic+'_ID-.bundle').encode()
seen=0
def exercise(db,slot=0,carrier=1,fault=0,label='invalid',expect_error=None):
    global seen
    observed=[]
    @Mark
    def keep(step):
        observed.append(step)
    value=tree(db)
    out=Line()
    c.memset(c.byref(out),0xA5,c.sizeof(out)) # no stale result after failure
    lib.test_fault(fault)
    rc=lib.pocketCarrier(c.byref(value),c.byref(out),keep)
    lib.test_fault(0) # every owned root and error released, no children freed
    seen+=1
    assert observed[0]==14 and observed.count(15)<=1
    if 15 in observed:
        assert observed[observed.index(15)+1]==22
    if slot:
        assert observed[:4]==[14,15,22,23] and observed[-1]==27
        assert (24 in observed)==(len(db[ROWS])==2)
        assert 25 in observed and 26 in observed
        assert rc==0 and (out.slot,out.carrier,out.selector)==(slot,carrier,selector), (label,rc,out.slot,out.carrier,observed)
        assert out.profile==models[db['ProductType'],db['HardwareModel'].upper(),db['BuildVersion']], (label,out.profile)
    else:
        assert rc!=0 and not out.slot and not out.carrier and not out.selector and not out.profile, (label,rc,observed)
        if expect_error is not None:
            assert rc==expect_error, (label,rc,observed)
        if rc==1:
            assert observed==[14], 'Queried carrier array on an unsupported device'

with tempfile.TemporaryDirectory() as td:
    td=Path(td)
    (td/'reader.c').write_text('#include "src/Carrier.c"\n')
    (td/'mock.c').write_text(MOCK)
    subprocess.run(['gcc','-std=gnu17','-shared','-fPIC','-Wall','-Werror','-O2','-I',str(HERE),
                    str(td/'reader.c'),str(td/'mock.c'),'-o',str(td/'test.so')],check=True)
    lib=c.CDLL(str(td/'test.so'))
    Mark=c.CFUNCTYPE(None,c.c_int)
    lib.pocketCarrier.argtypes=(Ptr,c.POINTER(Line),Mark)
    lib.pocketCarrier.restype=c.c_int
    lib.test_fault.argtypes=(c.c_int,)
    lib.test_fault.restype=None
    for p in profiles:
        dimensions=('ProductType','HardwareModel','BuildVersion')
        config=(p['product'],p['board'],p['build'])
        versions={q[k] for q in profiles for k in ('hkVersion','cnVersion')}
        for carrier,key,name in [(1,'hkVersion','com.apple.CMCC_hk'),(2,'cnVersion','com.apple.CMCC_cn')]:
            row=dict(hk,**{BID:name,VER:p[key]})
            d=dict(zip(dimensions,config))
            d[ROWS]=[row,other]
            exercise(d,1,carrier,label='exact profile')
            exercise(dict(d,HardwareModel=p['board'].lower()),1,carrier,label='lowercase board')
            exercise(dict(d,HardwareModel=p['board'].capitalize()),1,carrier,label='mixed case board')
            for version in (versions-{p[key]})|{p[key]+'.0',p[key]+' ',p[key]+'\0x'}:
                altered=dict(row,**{VER:version})
                exercise(dict(d,**{ROWS:[altered,other]}),label='wrong '+key,expect_error=7)
            for i,field in enumerate(dimensions):
                missing=d.copy()
                del missing[field]
                exercise(missing,label='missing '+field,expect_error=1)
                wrong={config[i]+'x',config[i]+'\0x'}|{model[i] for model in models}
                if field!='HardwareModel':
                    wrong.add(config[i].swapcase())
                for value in wrong:
                    if config[:i]+(value,)+config[i+1:] in models:continue
                    exercise(dict(d,**{field:value}),label='wrong '+field,expect_error=1)
    for slot in (1,2):
        for carrier in (1,2):
            for numeric in (0,1):
                d=copy.deepcopy(base)
                h,o=d[ROWS]
                if slot==2:
                    h['Slot'],o['Slot']='kTwo','kOne'
                if numeric:
                    h.update(MCC=454,MNC=12)
                if carrier==2:
                    h.update(CFBundleIdentifier='com.apple.CMCC_cn',CFBundleVersion='74.5.2')
                for order in (0,1):
                    if order:d[ROWS].reverse()
                    exercise(d,slot,carrier,label='valid pair')
                d[ROWS]=[h]
                h[IC]=ic+'F'
                exercise(d,slot,carrier,label='single upper nibble')
                h[ALT]=h.pop(IC)
                exercise(d,slot,carrier,label='identifier alias')
                suf='2' if slot==2 else ''
                d[IM+suf]=h.pop(IM);d[ALT+suf]=h.pop(ALT)
                exercise(d,slot,carrier,label='root fallback')
                d[IC+suf]=d.pop(ALT+suf)
                exercise(d,slot,carrier,label='root fallback Identity')
                h[IM]=im[:-1]+'2'
                exercise(d,label='inline/root conflict')
    for k,v in [('ProductType','iPhone18,1'),('BuildVersion','24D5036x'),('HardwareModel','V53AP'),
                (ROWS,[]),(ROWS,{}),(ROWS,[None]),(ROWS,[other]),(ROWS,[hk,hk]),
                (ROWS,[hk,dict(hk,Slot='kTwo')]),(ROWS,[hk,other,other]),(ROWS,[hk,dict(other,Slot='kOne')]),
                (ROWS,[hk,dict(other,**{IM:im})]),(ROWS,[hk,dict(other,**{IC:ic})])]:
        exercise(dict(base,**{k:v}),label='device or rows '+k)
    for k,v in [(BID,'com.apple.CMCC_HKBN_hk'),(BID,'com.apple.CMCC_cn'),(VER,'74.5.2'),
                (VER,'74.5.1\0trailer'),(VER,'74.5'),(VER,'x'*4096),('Slot','kThree'),
                ('MCC',460),('MNC',''),('MCC','45\0'),(IM,'46011'+'0'*10),(IM,'45412'),
                (IM,im[:-1]+'a'),(IM,im*33),(IC,'0001'),(IC,ic*33),(IC,ic[:-1]+'/')]:
        exercise(dict(base,**{ROWS:[dict(hk,**{k:v}),other]}),label='field '+k)
    for k in hk:
        row=hk.copy();del row[k]
        exercise(dict(base,**{ROWS:[row,other]}),label='missing '+k)
    exercise(dict(base,HardwareModel='v63ap'),1,label='hardware case')
    exercise(dict(base,**{ROWS:[dict(hk,**{ALT:ic[:-1]+'2'}),other]}),label='conflicting ICC aliases')
    for fault in range(1,6):
        exercise(base,fault=fault,label='FFI fault '+str(fault))
    print('PASS',seen,'synthetic carrier reads across',len(profiles),'profiles, slot matching, rejected malformed data and FFI ownership')
