"""Test the same DER parser with ephemeral keys. No device or user pairing record needed."""
from pathlib import Path
from tempfile import TemporaryDirectory
import ctypes as c, subprocess as sp
src=(Path(__file__).resolve().parent/'src/PairGuard.m').read_text()
body=src[src.index('static BOOL takeTag('):src.index('int deskPairGuard(')]
prefix='''typedef unsigned long U;
typedef _Bool BOOL;
#define YES 1
#define NO 0
typedef struct {const unsigned char *p;U n;} Slice;
'''
wrapper='''
int check(const unsigned char *data,U n){
    Slice item={data,n};
    int rc=rsaSlice(item,&item);
    if(rc)return -rc;
    return (int)item.n;
}
'''
with TemporaryDirectory() as d:
    dest=Path(d)/'guard.so'
    sp.run(['cc','-fPIC','-shared','-Wall','-Wextra','-Werror','-O2','-x','c','-','-o',str(dest)],input=(prefix+body+wrapper).encode(),check=True)
    parse=c.CDLL(str(dest)).check
    parse.restype=c.c_int
    parse.argtypes=(c.c_char_p,c.c_ulong)
    def tool(*args,data=None):
        return sp.run(['openssl',*args],input=data,stdout=sp.PIPE,stderr=sp.PIPE,check=True).stdout
    for bits in (2048,3072):
        key=tool('genpkey','-algorithm','RSA','-pkeyopt','rsa_keygen_bits:'+str(bits))
        raw=tool('rsa','-traditional','-outform','DER',data=key)
        wrapped=tool('pkcs8','-topk8','-nocrypt','-outform','DER',data=key)
        for x in (raw,wrapped):
            assert parse(x,len(x))==len(raw)
            for i in range(len(x)):assert parse(x,i)<0
            assert parse(x+b'x',len(x)+1)<0
    assert parse(b'XX',2)<0
    print('PASS synthetic PKCS#1 and PKCS#8 sample parsing, truncation and trailing data')
