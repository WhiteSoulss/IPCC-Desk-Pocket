#include "Base.h"
// Only in-memory, non-persistent Security objects. Never export private keys.
extern void *SecCertificateCreateWithData(const void *,const void *);
extern void *SecCertificateCopyKey(const void *);
extern void *SecKeyCreateWithData(const void *,const void *,void **);
extern void *SecKeyCopyPublicKey(const void *);
extern void *SecKeyCopyExternalRepresentation(const void *,void **);
extern void CFRelease(const void *);
extern NSString *const kSecAttrKeyType,*const kSecAttrKeyTypeRSA,*const kSecAttrKeyClass,*const kSecAttrKeyClassPrivate;
@interface NSData (DeskPairDecode)
- (instancetype)initWithBase64EncodedData:(NSData *)bytes options:(U)options;
@end
typedef struct {const unsigned char *p;U n;} Slice;
static BOOL gap(unsigned char x){return x==32||x==10||x==13||x==9;}
static NSData *unpack(NSData * __attribute__((objc_precise_lifetime)) d,BOOL secret){
    const unsigned char *p=d.bytes;U n=d.length;
    if(!n||n>65536)return nil;
    if(p[0]==0x30)return d; // DER
    while(n&&gap(*p)){p++;n--;}
    while(n&&(gap(p[n-1])||!p[n-1]))n--;
    const char *begin[]={"-----BEGIN CERTIFICATE-----","-----BEGIN RSA PRIVATE KEY-----","-----BEGIN PRIVATE KEY-----"};
    const char *end[]={"-----END CERTIFICATE-----","-----END RSA PRIVATE KEY-----","-----END PRIVATE KEY-----"};
    for(int i=secret?1:0;i<=(secret?2:0);i++){
        U a=strlen(begin[i]),b=strlen(end[i]);
        if(n<=a+b||strncmp((const char*)p,begin[i],a)||strncmp((const char*)p+n-b,end[i],b))continue;
        p+=a;n-=a+b;
        for(U j=0;j<n;j++){
            unsigned char c=p[j];
            if(!gap(c)&&!(c>='a'&&c<='z')&&!(c>='A'&&c<='Z')&&!(c>='0'&&c<='9')&&c!='+'&&c!='/'&&c!='=')return nil;
        }
        return [[NSData alloc] initWithBase64EncodedData:[NSData dataWithBytes:p length:n] options:1];
    }
    // idevice also accepts a certificate encoded in Base64 without PEM delimiters.
    if(!secret&&n){
        for(U i=0;i<n;i++){
            unsigned char c=p[i];
            if(!gap(c)&&!(c>='a'&&c<='z')&&!(c>='A'&&c<='Z')&&!(c>='0'&&c<='9')&&c!='+'&&c!='/'&&c!='=')return nil;
        }
        return [[NSData alloc] initWithBase64EncodedData:[NSData dataWithBytes:p length:n] options:1];
    }
    return nil;
}
// DER definite lengths only. The input is capped at 64 KiB.
static BOOL takeTag(Slice *s,unsigned char tag,Slice *out){
    if(s->n<2||s->p[0]!=tag)return NO;
    U n=s->p[1],start=2;
    if(n>=128){
        U k=n&127;
        if(!k||k>3||k>s->n-2||!s->p[2])return NO;
        n=0;while(k--)n=(n<<8)|s->p[start++];
        if(n<128)return NO;
    }
    if(n>s->n-start)return NO;
    *out=(Slice){s->p+start,n};s->p+=start+n;s->n-=start+n;
    return YES;
}
static int rsaSlice(Slice all,Slice *rsa){
    *rsa=all;
    Slice seq,version,alg,oid;
    if(!takeTag(&all,48,&seq)||all.n||!takeTag(&seq,2,&version)||version.n!=1||!seq.n)return 1;
    if(seq.p[0]==48){
        static const unsigned char rsaOID[]={42,134,72,134,247,13,1,1,1};
        if(!takeTag(&seq,48,&alg)||!takeTag(&alg,6,&oid))return 1;
        if(oid.n!=sizeof(rsaOID))return 3;
        for(U i=0;i<oid.n;i++)if(oid.p[i]!=rsaOID[i])return 3;
        if(!takeTag(&seq,4,rsa)||!rsa->n)return 1;
        Slice body=*rsa;
        if(!takeTag(&body,48,&seq)||body.n||!takeTag(&seq,2,&version)||version.n!=1)return 1;
    }else if(seq.p[0]!=2)return 3;
    if(version.p[0])return 3;
    for(int i=0;i<8;i++){
        Slice component;
        if(!takeTag(&seq,2,&component)||!component.n)return 1;
    }
    return seq.n?1:0;
}
int deskPairGuard(NSData *record){
    @autoreleasepool {
        void *cert=NULL,*pub=NULL,*priv=NULL,*derived=NULL;
        @try {
            if(!record.length||record.length>131072)return 1;
            NSDictionary *d=[NSPropertyListSerialization propertyListWithData:record options:0 format:NULL error:NULL];
            if(![d isKindOfClass:[NSDictionary class]])return 1;
            NSData *c=d[@"HostCertificate"],*k=d[@"HostPrivateKey"];
            if(![c isKindOfClass:[NSData class]]||![k isKindOfClass:[NSData class]])return 1;
            NSData *crt=unpack(c,NO);
            NSData * __attribute__((objc_precise_lifetime)) raw=unpack(k,YES);
            if(!crt.length||!raw.length)return 1;
            Slice block={raw.bytes,raw.length};int rc=rsaSlice(block,&block);if(rc)return rc;
            NSData *key=[NSData dataWithBytes:block.p length:block.n];
            NSDictionary *attrs=@{kSecAttrKeyType:kSecAttrKeyTypeRSA,kSecAttrKeyClass:kSecAttrKeyClassPrivate};
            cert=SecCertificateCreateWithData(NULL,(__bridge const void*)crt);
            if(!cert)return 1;
            pub=SecCertificateCopyKey(cert);
            priv=SecKeyCreateWithData((__bridge const void*)key,(__bridge const void*)attrs,NULL);
            if(!pub||!priv)return 3;
            derived=SecKeyCopyPublicKey(priv);if(!derived)return 3;
            NSData *a=(__bridge_transfer NSData*)SecKeyCopyExternalRepresentation(pub,NULL);
            NSData *b=(__bridge_transfer NSData*)SecKeyCopyExternalRepresentation(derived,NULL);
            if(!a.length||!b.length||((const unsigned char*)a.bytes)[0]!=48||((const unsigned char*)b.bytes)[0]!=48)return 3;
            return [a isEqual:b]?0:2;
        } @catch (...) {return 3;}
        @finally {
            if(derived)CFRelease(derived);
            if(priv)CFRelease(priv);
            if(pub)CFRelease(pub);
            if(cert)CFRelease(cert);
        }
    }
}
