// Start each standard service on the already-authenticated, verified device session.
// No new pairing, alternate hosts, trust changes or automatic retries.
#include <string.h>
#include "Pulse.h"
_Alignas(16) const Endpoint peer={16,2,{242,126},{10,7,0,1},{0}};
_Static_assert(sizeof(Endpoint)==16 && sizeof(FileServiceInfo)==32,"iOS arm64 ABI");
static StageError stop(int step){return (StageError){.step=step};}
static int current(const PairedSession *s,int step){
    if(!s||!s->lockdown||!s->pair||!s->active||!s->active(s->context))return 0;
    if(s->mark)s->mark(step);
    return 1;
}
static StageError openService(const PairedSession *s,int kind,Handle *out){
    const int pulse=kind==2, install=kind==1;
    const int request=pulse?65:install?51:50, dial=pulse?66:install?58:54,
              secure=pulse?67:install?59:55, wrap=pulse?68:install?60:56;
    if(!out||*out)return stop(request);
    if(!current(s,request))return stop(49);
    unsigned short port=0;
    _Bool tls=0;
    const char *name=pulse?"com.apple.mobile.heartbeat":install?"com.apple.mobile.installation_proxy":"com.apple.afc";
    StageError e=stageError(lockdownd_start_service(s->lockdown,name,&port,&tls),request,0);
    if(e.step)return e;
    if(!port||port==62078)return stop(request);
    if(!current(s,dial))return stop(49);
    _Alignas(16) Endpoint addr=peer;
    addr.port[0]=(unsigned char)(port>>8);
    addr.port[1]=(unsigned char)port;
    Handle dev=NULL;
    e=stageError(idevice_new_tcp_socket(&addr,sizeof(addr),"IPCC Desk",&dev),dial,0);
    if(e.step||!dev){
        if(dev)idevice_free(dev);
        return e.step?e:stop(dial);
    }
    if(tls){
        if(!current(s,secure)){idevice_free(dev);return stop(49);}
        // StartService explicitly requested TLS. Never retry this in plaintext.
        e=stageError(idevice_start_session(dev,s->pair,0),secure,0);
        if(e.step){idevice_free(dev);return e;}
    }
    if(!current(s,wrap)){idevice_free(dev);return stop(49);}
    // With non-null arguments, all three v0.1.68 constructors consume the socket.
    Failure f=pulse?heartbeat_new(dev,out):install?installation_proxy_new(dev,out):afc_client_new(dev,out);
    e=stageError(f,wrap,0);
    if(e.step||!*out){
        if(*out){
            if(pulse)heartbeat_client_free(*out);
            else if(install)installation_proxy_client_free(*out);
            else afc_client_free(*out);
            *out=NULL;
        }
        return e.step?e:stop(wrap);
    }
    return (StageError){0};
}
StageError pocketFileService(const PairedSession *s,Handle *out){
    StageError e=openService(s,0,out);
    if(e.step)return e;
    if(current(s,57)){
        FileServiceInfo info={0};
        e=stageError(afc_get_device_info(*out,&info),57,0);
        if(!e.step)afc_device_info_free(&info);
        // An AFC reply missing optional volume statistics still reached the service.
        // All actual directory and file checks remain mandatory.
        else if(e.code==106&&e.sub==30)e=(StageError){0};
    }else e=stop(49);
    if(e.step){afc_client_free(*out);*out=NULL;}
    return e;
}
StageError pocketCheckFolder(const PairedSession *s,Handle a,int *missing){
    if(!a||!missing)return stop(33);
    *missing=0;
    if(!current(s,33))return stop(49);
    StageFileInfo info={0};
    StageError e=stageError(afc_get_file_info(a,"/PublicStaging",&info),33,0);
    if(e.step){
        if(e.code==106&&e.sub==8){*missing=1;return (StageError){0};}
        return e;
    }
    int ok=info.type&&!strcmp(info.type,"S_IFDIR")&&!info.link;
    afc_file_info_free(&info);
    return ok?(StageError){0}:stop(33);
}
StageError pocketInstallService(const PairedSession *s,Handle *out){
    return openService(s,1,out);
}
StageError pocketHeartbeatService(const PairedSession *s,Handle *out){
    return openService(s,2,out);
}
