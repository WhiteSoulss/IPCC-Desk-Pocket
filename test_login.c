// Isolated lockdown entry tests. No device, network, credentials or installer.
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "src/Session.h"

const Endpoint peer={16,2,{242,126},{10,7,0,1},{0}};
static const unsigned char sample[1024]={0x21};
static unsigned char ids[14];
static int cases;
static char typeOK[]="com.apple.mobile.lockdown";
static char typeBad[]="com.apple.mobile.lockdown.extra";
static struct {
    int live,step,active,attempts,delays,fail,limit,failures,stopAt;
    StageServiceError error;
    int preflight,queries,authorized,preFail,mismatch;
    char *type;
    StageServiceError preError;
} sim;

// One token per FFI allocation site. An unbalanced release fails immediately.
static void give(int site,Handle *p){
    assert(p && !(sim.live&(1<<site)));
    *p=&ids[site];sim.live|=1<<site;
}
static void check(int site,Handle p){
    assert(p==&ids[site] && (sim.live&(1<<site)));
}
static void drop(int site,Handle p){
    check(site,p);sim.live&=~(1<<site);
}
static Failure failure(int site){
    assert(sim.active && sim.step==site);
    if(sim.stopAt==site)sim.active=0;
    if(sim.preflight && sim.preFail==site){
        assert(!(sim.live&1));sim.live|=1;
        return &sim.preError;
    }
    if(sim.fail!=site||sim.failures>=sim.limit)return NULL;
    sim.failures++;
    assert(!(sim.live&1));sim.live|=1;
    return &sim.error;
}
void idevice_error_free(Failure e){
    assert((e==&sim.error||e==&sim.preError) && (sim.live&1));sim.live&=~1;
}
Failure idevice_pairing_file_from_bytes(const unsigned char *p,unsigned long n,Handle *out){
    assert(p==sample && n==sizeof(sample));
    int site=sim.step;
    if(site==9){
        assert(!sim.live && !sim.attempts && !sim.delays);
        sim.attempts++;
    }else assert(site==12 && (sim.live&(1<<11)));
    Failure f=failure(site);
    if(!f)give(site,out);
    return f;
}
void idevice_pairing_file_free(Handle p){drop(p==&ids[9]?9:12,p);}
Failure idevice_tcp_provider_new(const void *a,Handle p,const char *label,Handle *out){
    assert(a&&!memcmp(a,&peer,sizeof(peer))&&label&&*label);
    check(9,p);
    Failure f=failure(10);
    if(!f){drop(9,p);give(10,out);} // v0.1.68 consumes the first record on success
    return f;
}
void idevice_provider_free(Handle p){drop(10,p);}
Failure lockdownd_connect(Handle p,Handle *out){
    check(10,p);
    Failure f=failure(11);
    if(f)drop(10,p); // v0.1.68 consumes the provider on this error
    else give(11,out);
    return f;
}
// 6 represents the temporary TCP socket, 7 the owned type string.
Failure idevice_new_tcp_socket(const void *addr,unsigned int size,const char *label,Handle *out){
    assert(size==sizeof(peer)&&addr&&!memcmp(addr,&peer,size)&&label&&*label);
    assert(!sim.live && sim.attempts==sim.delays && sim.attempts<2);
    sim.attempts++;sim.preflight++;
    Failure f=failure(75);
    if(!f)give(6,out);
    return f;
}
void idevice_free(Handle p){drop(6,p);}
Failure idevice_get_type(Handle p,char **out){
    check(6,p);
    assert(out && !sim.queries && !sim.type);
    sim.queries++;
    Failure f=failure(76);
    if(!f){
        sim.type=sim.mismatch?typeBad:typeOK;
        *out=sim.type;sim.live|=1<<7;
    }
    return f;
}
void idevice_string_free(char *str){
    assert(str && str==sim.type && (sim.live&(1<<7)));
    sim.type=NULL;sim.live&=~(1<<7);
}
Failure lockdownd_new(Handle socket,Handle *out){
    assert(sim.queries==1 && !sim.mismatch);
    drop(6,socket); // lockdownd_new takes ownership of a non-null socket.
    Failure f=failure(77);
    if(!f)give(11,out);
    return f;
}
void lockdownd_client_free(Handle p){drop(11,p);}
Failure lockdownd_start_session(Handle ld,Handle pair){
    check(11,ld);check(12,pair);
    Failure f=failure(13); // both arguments borrowed
    if(!f)sim.authorized++;
    return f;
}
static int active(void *ctx){assert(ctx==&sim);return sim.active;}
static void mark(int n){sim.step=n;}
static void delay(void){
    assert(!sim.live && !sim.delays && sim.attempts==1);
    sim.delays++;
    if(sim.stopAt==-1)sim.active=0;
}
static void run(int step,int code,int io,const char *msg,int limit,int allow,int stop,int expected,int attempts){
    DeskLogin s={0};int retried=0;
    deskLoginResetForTest();
    memset(&sim,0,sizeof(sim));
    sim.active=stop!=1;sim.stopAt=stop;sim.fail=step;sim.limit=limit;
    sim.error=(StageServiceError){code,0,msg};
    StageError e=deskLogin(&s,sample,sizeof(sample),allow,active,&sim,mark,delay,&retried);
    assert(e.step==expected && sim.attempts==attempts && !((unsigned)sim.live&1));
    assert(sim.preflight==(attempts==2));
    assert(sim.delays==(attempts==2 || stop==-1));
    if(stop!=-1)assert(retried==(attempts==2));
    if(expected==0){
        assert(sim.authorized==1);
        if(attempts==2)assert(!s.provider && sim.queries==1);
        else check(10,s.provider);
        check(11,s.ld);check(12,s.pair);
    }else{
        if(expected!=49)assert(e.code==code&&e.sub==0&&e.io==io);
        assert(!s.provider&&!s.ld&&!s.pair&&!sim.live);
    }
    deskLogout(&s);
    assert(!sim.live&&!s.provider&&!s.ld&&!s.pair);
    deskLogout(&s);
    assert(!sim.live);
    cases++;
}
// Exercise the full fallback and then an independent operation in the same process.
static void preflight(int fail,int mismatch,int cancel,int code){
    deskLoginResetForTest();
    memset(&sim,0,sizeof(sim));
    sim.active=1;sim.fail=11;sim.limit=1;
    sim.error=(StageServiceError){1,0,"ConnectionReset"};
    sim.preFail=fail;sim.preError=(StageServiceError){code,0,"not exposed"};
    sim.mismatch=mismatch;sim.stopAt=cancel;
    DeskLogin s={0};int retried=0;
    StageError e=deskLogin(&s,sample,sizeof(sample),1,active,&sim,mark,delay,&retried);
    assert(sim.delays==1 && sim.attempts==2 && sim.preflight==1 && retried==1);
    int expected=cancel?49:mismatch?76:fail;
    assert(e.step==expected);
    if(!cancel)assert(e.code==(mismatch?13:fail?code:0));
    if(expected)assert(!sim.live && !s.ld && !s.provider && !s.pair);
    else assert(!s.provider && s.ld && s.pair && sim.authorized==1);
    deskLogout(&s);
    assert(!sim.live && !sim.type);
    // Success alone selects QueryType on the next operation. No retried write.
    memset(&sim,0,sizeof(sim));sim.active=1;
    e=deskLogin(&s,sample,sizeof(sample),0,active,&sim,mark,delay,&retried);
    assert(!e.step && sim.authorized==1 && sim.attempts==1 && !sim.delays && !retried);
    assert(sim.queries==!expected && sim.preflight==!expected);
    assert((s.provider!=NULL)==(expected!=0) && s.ld && s.pair);
    deskLogout(&s);
    assert(!sim.live);
    if(!expected){
        memset(&sim,0,sizeof(sim));sim.active=1;sim.preFail=13;
        sim.preError=(StageServiceError){1,0,"ConnectionReset"};
        e=deskLogin(&s,sample,sizeof(sample),0,active,&sim,mark,delay,&retried);
        assert(e.step==13 && !sim.live && !retried && !sim.delays && sim.queries==1 && sim.attempts==1);
    }
    cases++;
}
int main(void){
    run(0,0,0,NULL,0,1,0,0,1);
    for(int i=9;i<=13;i++)run(i,1,1,"UnexpectedEof",1,0,0,i,1);
    for(int i=9;i<=12;i++)if(i!=11)run(i,1,1,"UnexpectedEof",1,1,0,i,1);
    const char *tags[]={"unknown","UnexpectedEof","ConnectionReset","BrokenPipe","TimedOut",
        "ConnectionRefused","NotConnected","PermissionDenied","InvalidData","NetworkUnreachable",
        "ConnectionAborted","AddrNotAvailable","HostUnreachable","WouldBlock","WriteZero"};
    for(int site=11;site<=13;site+=2){
        for(int io=0;io<15;io++){
            int ok=(io>=1&&io<=4)||io==6||io==10;
            run(site,1,io,tags[io],1,1,0,ok?0:site,1+ok);
            if(site==13||!ok)run(site,1,io,tags[io],2,1,0,site,1+ok);
        }
        int codes[]={2,3,4,13,14,15,16,17,18,19,23,24,27,30,31,32,33,109};
        for(unsigned i=0;i<sizeof(codes)/sizeof(codes[0]);i++){
            int ok=codes[i]==19||codes[i]==109;
            run(site,codes[i],0,"not exposed",1,1,0,ok?0:site,1+ok);
            if(site==13||!ok)run(site,codes[i],0,"not exposed",2,1,0,site,1+ok);
        }
        run(site,1,2,"ConnectionReset",1,1,-1,49,1);
    }
    run(0,0,0,NULL,0,1,1,49,0);
    run(0,0,0,NULL,0,1,12,49,1);
    run(0,0,0,NULL,0,1,13,49,1);
    run(13,1,15,"Socket(Custom { kind: UnexpectedEof, error: \"tls handshake eof\" })",1,1,0,13,1);
    run(13,1,16,"Socket(Custom { kind: UnexpectedEof, error: \"peer closed connection without sending TLS close_notify\" })",1,1,0,13,1);
    const char *early="Socket(Custom { kind: UnexpectedEof, error: \"early eof\" })";
    run(13,1,17,early,1,1,0,0,2);
    run(13,1,17,early,2,1,0,13,2);
    run(13,1,17,early,1,0,0,13,1);
    run(11,1,1,early,1,0,0,11,1);
    preflight(0,0,0,0);
    preflight(0,1,0,0);
    for(int i=75;i<=77;i++)preflight(i,0,0,109);
    preflight(12,0,0,5);
    preflight(13,0,0,18);
    preflight(13,0,0,23);
    preflight(13,0,0,3);
    preflight(0,0,76,0);
    preflight(0,0,13,0);
    printf("PASS %d simulated trusted-session, retry policy, cancellation and ownership cases\n",cases);
    return 0;
}
