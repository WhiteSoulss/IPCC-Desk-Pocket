"""Test the real service and heartbeat lifetimes with in-memory FFI replacements.

The EOF fixture *models* a peer that needs heartbeat. It does not establish the cause
of EOF on an actual iPhone. This binary has no connection to a device or paired records.
"""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
MOCK = r"""
#include "src/Pulse.h"
#include <assert.h>
#include <limits.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum Case { OFF, LIVE, PLAIN, CANCEL_BEFORE, CANCEL_AFTER_TCP, REQUEST, DIAL,
    TLS, WRAP, FIRST_MARCO, FIRST_POLO, ZERO, HUGE, NEXT_MARCO, NEXT_POLO,
    NEXT_BAD_INTERVAL, END_IN_CALL, LONG_INTERVAL };
static enum Case scenario;
static int ld,pair,ctx,raw,beat,afc,heartbeat,owned,tlsCalls,requests,probe,folder;
static int heartbeatWraps,fileCloses,stats,rawFrees,runs;
static _Atomic int beatLive,inCall,beatFrees,marcos,polos,failures,lastStep;
static pthread_t initial;
static void delay(int ms) {
    struct timespec t={ms/1000,(long)(ms%1000)*1000000L};
    while(nanosleep(&t,&t)){}
}
static int caller(void){return pthread_equal(initial,pthread_self());}
static Failure fault(const char *kind){
    StageServiceError *e=malloc(sizeof(*e));assert(e);
    *e=(StageServiceError){1,0,kind};failures++;return e;
}
void idevice_error_free(Failure f){
    assert(f&&failures>0);failures--;free(f);
}
static int active(void *data){
    assert(data==&ctx);
    return scenario!=CANCEL_BEFORE&&!(scenario==CANCEL_AFTER_TCP&&owned);
}
static void mark(int step){lastStep=step;}
static PairedSession session={&ld,&pair,active,&ctx,mark};
Failure lockdownd_start_service(Handle h,const char *name,unsigned short *port,_Bool *ssl){
    assert(caller()&&h==&ld&&name&&port&&ssl&&!owned);
    heartbeat=!strcmp(name,"com.apple.mobile.heartbeat");
    assert(heartbeat||!strcmp(name,"com.apple.afc"));requests++;
    if(heartbeat&&scenario==REQUEST)return fault("Socket(Kind(ConnectionRefused))");
    *port=heartbeat?0xda47:0xc713;*ssl=scenario!=PLAIN;
    return NULL;
}
Failure idevice_new_tcp_socket(const void *addr,unsigned int n,const char *label,Handle *out){
    const Endpoint *p=addr;
    assert(caller()&&p&&n==16&&p->family==2&&p->len==16&&out&&label&&!owned);
    assert(!memcmp(p->addr,(const unsigned char[]){10,7,0,1},4));
    assert((p->port[0]*256+p->port[1])==(heartbeat?0xda47:0xc713));
    if(scenario==DIAL)return fault("Socket(Kind(TimedOut))");
    *out=&raw;owned=1;return NULL;
}
Failure idevice_start_session(Handle h,Handle key,_Bool legacy){
    assert(caller()&&h==&raw&&owned==1&&key==&pair&&!legacy&&scenario!=PLAIN);
    tlsCalls++;
    if(scenario==TLS)return fault("Socket(Kind(ConnectionReset))");
    owned=2;return NULL;
}
void idevice_free(Handle h){
    assert(caller()&&h==&raw&&owned);owned=0;rawFrees++;
}
static void consume(Handle h){
    assert(caller()&&h==&raw&&owned==(scenario==PLAIN?1:2));
    owned=0; // Non-null constructors take ownership per idevice-ffi.
}
Failure heartbeat_new(Handle h,Handle *out){
    consume(h);
    assert(heartbeat&&out&&!beatLive&&!heartbeatWraps);
    heartbeatWraps++;beatLive=1;*out=&beat;
    if(scenario==WRAP)return fault("Socket(Kind(BrokenPipe))");
    return NULL;
}
Failure heartbeat_get_marco(Handle h,unsigned long long timeout,unsigned long long *out){
    assert(h==&beat&&beatLive&&out&&timeout>0&&atomic_exchange(&inCall,1)==0);
    int pass=++marcos;
    assert((pass==1)==!!caller());
    if(pass==1)assert(timeout==15);
    if(pass>1)delay(scenario==END_IN_CALL?160:10);
    assert(beatLive&&pass==polos+1);
    if((pass==1&&scenario==FIRST_MARCO)||(pass==2&&scenario==NEXT_MARCO)){
        inCall=0;return fault("Socket(Kind(UnexpectedEof))");
    }
    *out=1;
    if(scenario==ZERO)*out=0;
    if(scenario==HUGE)*out=ULLONG_MAX;
    if(scenario==LONG_INTERVAL)*out=60;
    if(scenario==NEXT_BAD_INTERVAL&&pass==2)*out=61;
    inCall=0;return NULL;
}
Failure heartbeat_send_polo(Handle h){
    assert(h==&beat&&beatLive&&atomic_exchange(&inCall,1)==0&&marcos==polos+1);
    int pass=++polos;
    assert((pass==1)==!!caller());
    inCall=0;
    if((pass==1&&scenario==FIRST_POLO)||(pass==2&&scenario==NEXT_POLO))
        return fault("Socket(Kind(BrokenPipe))");
    return NULL;
}
void heartbeat_client_free(Handle h){
    assert(h==&beat&&!inCall&&beatLive&&!beatFrees);
    beatLive=0;beatFrees++;
}
Failure installation_proxy_new(Handle a,Handle *b){abort();}
void installation_proxy_client_free(Handle a){abort();}
Failure afc_client_new(Handle h,Handle *out){
    assert(!heartbeat&&out&&!probe);consume(h);*out=&afc;return NULL;
}
Failure afc_get_device_info(Handle h,FileServiceInfo *out){
    assert(h==&afc&&out&&!probe&&!folder);probe++;
    if(!beatLive||polos<1)return fault("Socket(Custom { kind: UnexpectedEof })");
    *out=(FileServiceInfo){"mock",50000000,40000000,4096};stats++;return NULL;
}
void afc_device_info_free(FileServiceInfo *out){assert(out&&stats==1);stats--;}
Failure afc_get_file_info(Handle h,const char *path,StageFileInfo *out){
    assert(h==&afc&&beatLive&&polos&&probe==1&&!folder&&!stats);
    assert(!strcmp(path,"/PublicStaging"));folder++;
    *out=(StageFileInfo){.type="S_IFDIR"};stats++;return NULL;
}
void afc_file_info_free(StageFileInfo *out){assert(out&&stats==1);stats--;}
void afc_client_free(Handle h){assert(h==&afc&&!fileCloses&&!stats);fileCloses++;}
static void readOnly(int expectEOF){
    Handle a=NULL;int missing=0;
    StageError e=pocketFileService(&session,&a);
    if(expectEOF){
        assert(e.step==57&&e.code==1&&e.sub==0&&e.io==1&&!a&&!folder);
    }else{
        assert(!e.step&&a==&afc);
        e=pocketCheckFolder(&session,a,&missing);
        assert(!e.step&&folder==1&&!missing);
        afc_client_free(a);
    }
    assert(fileCloses==1&&probe==1&&!stats);
}
static void waitFor(PocketPulse *p,int step){
    for(int i=0;i<380;i++){
        StageError e=pocketPulseError(p);
        if(step){
            if(e.step){
                assert(e.step==step);
                if(step==72)assert(e.code==1&&e.io==1);
                if(step==73)assert(e.code==1&&e.io==3);
                assert(pocketPulseError(p).step==step);return;
            }
        }else{
            assert(!e.step);
            if(scenario==END_IN_CALL ? (marcos==2&&inCall) : polos>=2)return;
        }
        delay(10);
    }
    fprintf(stderr,"timeout in case %d at %d (%d marco, %d polo)\n",scenario,lastStep,marcos,polos);
    abort();
}
static void test(enum Case mode,int first,int later){
    assert(!owned&&!beatLive&&!inCall&&!failures&&!stats);
    scenario=mode;
    heartbeat=tlsCalls=requests=probe=folder=heartbeatWraps=fileCloses=rawFrees=0;
    marcos=polos=beatFrees=lastStep=0;
    PocketPulse *p=NULL;
    if(mode==OFF){
        assert(!pocketPulseError(NULL).step);readOnly(1);
    }else{
        StageError e=pocketPulseStart(&session,&p);
        if(e.step!=first)fprintf(stderr,"case %d: expected S%d, got S%d\n",mode,first,e.step);
        assert(e.step==first);
        if(first){
            assert(!p);
            if(mode==CANCEL_BEFORE)assert(!requests);
            if(mode==TLS||mode==CANCEL_AFTER_TCP)assert(rawFrees==1);
            if(mode==FIRST_MARCO)assert(!polos&&e.io==1);
            if(mode==FIRST_POLO)assert(polos==1&&e.io==3);
        }else{
            assert(p&&polos>=1&&heartbeatWraps==1&&tlsCalls==(mode!=PLAIN));
            if(mode==LIVE){readOnly(0);waitFor(p,0);}
            if(later||mode==END_IN_CALL)waitFor(p,later);
        }
    }
    pocketPulseEnd(&p);assert(!p);
    assert(!beatLive&&!owned&&!stats&&!inCall&&!failures&&beatFrees==heartbeatWraps);
    int before=polos;
    pocketPulseEnd(&p);delay(2);assert(!p&&before==polos);
    runs++;
}
int main(void){
    initial=pthread_self();
    test(OFF,0,0);test(CANCEL_BEFORE,49,0);test(CANCEL_AFTER_TCP,49,0);
    test(REQUEST,65,0);test(DIAL,66,0);test(TLS,67,0);test(WRAP,68,0);
    test(FIRST_MARCO,69,0);test(FIRST_POLO,70,0);
    test(ZERO,74,0);test(HUGE,74,0);test(PLAIN,0,0);test(LONG_INTERVAL,0,0);
    test(LIVE,0,0);test(NEXT_MARCO,0,72);test(NEXT_POLO,0,73);
    test(NEXT_BAD_INTERVAL,0,74);test(END_IN_CALL,0,0);
    printf("PASS %d simulated heartbeat, teardown and conditional AFC read-only cases\n",runs);
}
"""
with tempfile.TemporaryDirectory() as folder:
    mock = Path(folder) / "pulse_mock.c"
    run = Path(folder) / "pulse_test"
    mock.write_text(MOCK)
    sources = [ROOT / "src" / f"{name}.c" for name in ("Pulse", "Services", "Stage")]
    subprocess.run([os.environ.get("CC", "gcc"), "-std=gnu17", "-Wall", "-Werror", "-O2",
                    "-pthread", "-ffunction-sections", "-fdata-sections", ("-Wl,-dead_strip" if os.uname().sysname=="Darwin" else "-Wl,--gc-sections"),
                    "-I", str(ROOT), *map(str, sources), str(mock), "-o", str(run)], check=True)
    subprocess.run([str(run)], check=True, timeout=22)
