"""Exercise the actual service setup and read-only checks via an isolated C test double.

No live pairing records, sockets, directory writes or installation requests are used.
Unsupported device operations have no mock implementation and fail at link time.
"""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
MOCK = r"""
#include "src/Services.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
_Static_assert(sizeof(Endpoint)==16 && sizeof(FileServiceInfo)==32,"FFI sizes");
_Static_assert(sizeof(StageError)==5*sizeof(int),"no text or pointers in result");


enum {
    TLS_OK, PLAIN_OK, REFUSE, ZERO_PORT, LOCK_PORT, STOP_WRAP, NO_TCP, NO_TLS, BAD_WRAP, STOP_START, STOP_SOCKET,
    NO_INFO, SHORT_INFO, NO_PERMISSION, DIR_OK, DIR_MISSING, DIR_DENIED,
    DIR_LINK, DIR_LINK_ALSO_DIR, DIR_FILE, DIR_CLOSED, DIR_CANCEL
};
static int scenario,install,tests;
static int session,pair,context,socketValue,service,errLive,socketLive,clientLive,attrsLive;
static int opened,transport,tls,wrapped,info,folder,closed,rawClosed,lastMark;
static StageServiceError err;
static unsigned short servicePort(void){return install ? 0xde74 : 0xceb2;}
static Failure fault(int code,int sub,const char *message){
    assert(!errLive);
    err=(StageServiceError){code,sub,message};errLive=1;return &err;
}
void idevice_error_free(Failure e){
    assert(e==&err&&errLive);
    errLive=0;err=(StageServiceError){0};
}
static void mark(int step){lastMark=step;}
static int active(void *p){
    assert(p==&context);
    return scenario!=STOP_START&&!(scenario==STOP_SOCKET&&socketLive)
           &&!(scenario==STOP_WRAP&&clientLive)
           &&!(scenario==DIR_CANCEL&&info);
}
static PairedSession current={&session,&pair,active,&context,mark};
Failure lockdownd_start_service(Handle ld,const char *name,unsigned short *port,_Bool *ssl){
    assert(ld==&session&&port&&ssl&&!opened&&!transport&&!clientLive);
    assert(!strcmp(name,install?"com.apple.mobile.installation_proxy":"com.apple.afc"));
    opened++;
    if(scenario==REFUSE)return fault(17,0,"rejected");
    *port=scenario==ZERO_PORT?0:scenario==LOCK_PORT?62078:servicePort();*ssl=scenario!=PLAIN_OK;
    return NULL;
}
Failure idevice_new_tcp_socket(const void *raw,unsigned int len,const char *label,Handle *out){
    const Endpoint *dst=raw;
    assert(dst&&len==16&&label&&*label&&out&&opened==1&&!transport&&!socketLive);
    assert(dst->len==16&&dst->family==2&&dst->port[0]==(servicePort()>>8));
    assert(dst->port[1]==(servicePort()&255));
    assert(!memcmp(dst->addr,(const unsigned char[]){10,7,0,1},4));
    assert(!memcmp(dst->pad,(const unsigned char[8]){0},8));
    assert(peer.port[0]==242&&peer.port[1]==126);
    transport++;
    if(scenario==NO_TCP)return fault(1,0,"Socket(Os { code: 60, kind: TimedOut, message: fakeSensitive })");
    *out=&socketValue;socketLive=1;
    return NULL;
}
Failure idevice_start_session(Handle sd,Handle pairing,_Bool legacy){
    assert(sd==&socketValue&&socketLive&&pairing==&pair&&!legacy&&!tls&&scenario!=PLAIN_OK);
    tls++;
    if(scenario==NO_TLS)return fault(1,0,"Socket(Os { code: 54, kind: ConnectionReset })");
    return NULL;
}
void idevice_free(Handle sd){
    assert(socketLive&&sd==&socketValue&&!rawClosed&&!clientLive);
    socketLive=0;rawClosed++;
}
static Failure wrap(Handle sd,Handle *out,int useInstaller){
    assert(sd==&socketValue&&socketLive&&out&&!clientLive&&!wrapped&&useInstaller==install);
    assert(tls==(scenario!=PLAIN_OK));wrapped++;
    // With non-null arguments the v0.1.68 constructors consume the raw socket.
    socketLive=0;clientLive=1;*out=&service;
    if(scenario==BAD_WRAP)return fault(1,0,"Socket(Kind(BrokenPipe))");
    return NULL;
}
Failure heartbeat_new(Handle sd,Handle *out){(void)sd;(void)out;assert(0);return NULL;}
void heartbeat_client_free(Handle client){(void)client;assert(0);}
Failure afc_client_new(Handle sd,Handle *out){return wrap(sd,out,0);}
Failure installation_proxy_new(Handle sd,Handle *out){return wrap(sd,out,1);}
static void closeService(Handle client,int useInstaller){
    assert(client==&service&&clientLive&&useInstaller==install&&!closed&&!attrsLive&&!socketLive);
    clientLive=0;closed++;
}
void afc_client_free(Handle client){closeService(client,0);}
void installation_proxy_client_free(Handle client){closeService(client,1);}
Failure afc_get_device_info(Handle client,FileServiceInfo *out){
    assert(!install&&clientLive&&client==&service&&out&&!info&&!attrsLive&&!folder);info++;
    if(scenario==NO_INFO)return fault(1,0,"Socket(Custom { kind: UnexpectedEof, error: fakeSensitive })");
    if(scenario==SHORT_INFO)return fault(106,30,"missing attribute");
    if(scenario==NO_PERMISSION)return fault(106,10,"permission denied");
    *out=(FileServiceInfo){"simulated",100000000,90000000,4096};
    attrsLive=1;return NULL;
}
void afc_device_info_free(FileServiceInfo *out){
    assert(out&&attrsLive==1&&out->model);attrsLive=0;
}
Failure afc_get_file_info(Handle client,const char *path,StageFileInfo *out){
    assert(scenario>=DIR_OK&&!install&&clientLive&&client==&service&&out&&info==1);
    assert(!folder&&!attrsLive&&!strcmp(path,"/PublicStaging"));folder++;
    if(scenario==DIR_MISSING)return fault(106,8,"missing");
    if(scenario==DIR_DENIED)return fault(106,10,"denied");
    if(scenario==DIR_CLOSED)return fault(1,0,"Socket(Kind(ConnectionReset))");
    *out=(StageFileInfo){.type=scenario==DIR_FILE?"S_IFREG":scenario==DIR_LINK?"S_IFLNK":"S_IFDIR",
                         .link=scenario==DIR_LINK_ALSO_DIR?"fakeSensitive":NULL};
    attrsLive=2;return NULL;
}
void afc_file_info_free(StageFileInfo *out){
    assert(out&&attrsLive==2);attrsLive=0;
}
static void run(int inst,int mode,int expected,int io){
    assert(!errLive&&!attrsLive&&!clientLive&&!socketLive);
    install=inst;scenario=mode;
    opened=transport=tls=wrapped=info=folder=closed=rawClosed=lastMark=0;
    Handle client=NULL;
    StageError result=inst?pocketInstallService(&current,&client):pocketFileService(&current,&client);
    assert(folder==0); // the first pathless probe must not query any directory
    if(mode>=DIR_OK){
        assert(!result.step&&info==1&&clientLive&&client==&service);
        int missing=0;
        result=pocketCheckFolder(&current,client,&missing);
        assert(missing==(mode==DIR_MISSING));
        assert(folder==(mode!=DIR_CANCEL));
    }
    if(expected!=result.step||result.io!=io)
        fprintf(stderr,"service %d case %d: got step %d io %d (mark %d), wanted %d io %d\n",
                inst,mode,result.step,result.io,lastMark,expected,io);
    assert(expected==result.step&&result.io==io);
    if(mode==DIR_DENIED||mode==NO_PERMISSION)assert(result.code==106&&result.sub==10);
    if(io)assert(result.code==1&&result.sub==0);
    if(mode==STOP_START)assert(!opened);
    if(mode==STOP_SOCKET)assert(transport&&!wrapped&&rawClosed==1);
    if(mode==NO_TLS)assert(rawClosed==1);
    if(mode==BAD_WRAP||mode==STOP_WRAP)assert(!rawClosed&&closed==1);
    if(mode==ZERO_PORT||mode==LOCK_PORT||mode==REFUSE)assert(!transport);
    if(mode==NO_INFO||mode==NO_PERMISSION)assert(closed==1);
    if(!expected||mode>=DIR_OK){
        assert(client==&service&&clientLive&&wrapped==1&&!closed&&!rawClosed);
        assert(info==!inst);
        if(inst)installation_proxy_client_free(client);else afc_client_free(client);
    }else assert(client==NULL);
    assert(!errLive&&!attrsLive&&!clientLive&&!socketLive);
    tests++;
}
int main(void){
    for(int i=0;i<2;i++){
        run(i,TLS_OK,0,0);run(i,PLAIN_OK,0,0);
        run(i,ZERO_PORT,i?51:50,0);run(i,LOCK_PORT,i?51:50,0);
        run(i,REFUSE,i?51:50,0);run(i,NO_TCP,i?58:54,4);
        run(i,NO_TLS,i?59:55,2);run(i,BAD_WRAP,i?60:56,3);
        run(i,STOP_START,49,0);run(i,STOP_SOCKET,49,0);
    }
    run(0,STOP_WRAP,49,0);run(0,NO_INFO,57,1);run(0,SHORT_INFO,0,0);run(0,NO_PERMISSION,57,0);
    run(0,DIR_OK,0,0);run(0,DIR_MISSING,0,0);run(0,DIR_DENIED,33,0);
    run(0,DIR_LINK,33,0);run(0,DIR_LINK_ALSO_DIR,33,0);run(0,DIR_FILE,33,0);
    run(0,DIR_CLOSED,33,2);run(0,DIR_CANCEL,49,0);
    StageError unknown=stageError(fault(1,0,"Socket(Unknown(fakeSensitive))"),57,0);
    assert(!errLive&&unknown.code==1&&unknown.step==57&&unknown.io==0);tests++;
    static const char *types[]={"UnexpectedEof","ConnectionReset","BrokenPipe","TimedOut",
        "ConnectionRefused","NotConnected","PermissionDenied","InvalidData","NetworkUnreachable",
        "ConnectionAborted","AddrNotAvailable","HostUnreachable","WouldBlock","WriteZero"};
    for(int i=0;i<(int)(sizeof(types)/sizeof(types[0]));i++){
        StageError kind=stageError(fault(1,0,types[i]),33,1);
        assert(!errLive&&kind.io==i+1&&kind.step==33&&kind.index==1);
        tests++;
    }
    printf("PASS %d simulated connection, TLS, ownership, socket error and read-only AFC cases\n",tests);
}
"""

with tempfile.TemporaryDirectory() as tmp:
    mock = Path(tmp) / "mock.c"
    exe = Path(tmp) / "services"
    mock.write_text(MOCK)
    subprocess.run([os.environ.get("CC", "gcc"), "-std=gnu17", "-O2", "-Wall", "-Werror",
                    "-ffunction-sections", "-fdata-sections", ("-Wl,-dead_strip" if os.uname().sysname=="Darwin" else "-Wl,--gc-sections"),
                    "-I", str(ROOT), str(ROOT / "src/Services.c"), str(ROOT / "src/Stage.c"),
                    str(mock), "-o", str(exe)], check=True)
    result = subprocess.run([str(exe)], capture_output=True, text=True, timeout=10)
    assert "fakeSensitive" not in (result.stdout + result.stderr), "unfiltered error text"
    if result.returncode:
        raise SystemExit(result.stderr or f"failed with status {result.returncode}")
    print(result.stdout, end="")
