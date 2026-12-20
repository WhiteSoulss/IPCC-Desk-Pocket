#include "Session.h"
#include <stdatomic.h>
#include <string.h>
// Remember only a successful query-first recovery, never the pairing data,
// service socket or session. All subsequent logins authenticate from scratch.
static _Atomic int preferQuery=0;
#ifdef DESK_TEST_LOGIN
void deskLoginResetForTest(void){atomic_store(&preferQuery,0);}
#endif
// Match idevice-ffi 0.1.68. The provider consumes the first copy of the
// pairing record on creation. StartSession only borrows the second one.
void deskLogout(DeskLogin *s){
    if(!s)return;
    if(s->ld)lockdownd_client_free(s->ld);
    if(s->provider)idevice_provider_free(s->provider);
    if(s->pair)idevice_pairing_file_free(s->pair);
    *s=(DeskLogin){0};
}
static StageError stop(int step){return (StageError){.step=step};}
static StageError providerConnection(DeskLogin *s,const unsigned char *data,unsigned long n,
                                     int (*active)(void*),void *ctx,void (*mark)(int)){
    if(!active(ctx))return stop(49);
    Handle p=0;
    if(mark)mark(9);
    StageError e=stageError(idevice_pairing_file_from_bytes(data,n,&p),9,0);
    if(e.step||!p){
        if(p)idevice_pairing_file_free(p);
        return e.step?e:stop(9);
    }
    if(mark)mark(10);
    e=stageError(idevice_tcp_provider_new(&peer,p,"IPCC Desk",&s->provider),10,0);
    if(e.step){idevice_pairing_file_free(p);return e;}
    if(!s->provider)return stop(10);
    if(!active(ctx))return stop(49);
    if(mark)mark(11);
    e=stageError(lockdownd_connect(s->provider,&s->ld),11,0);
    // In v0.1.68 a failed connect drops the provider, unlike a successful one.
    if(e.step){s->provider=0;return e;}
    if(!s->ld)return stop(11);
    return (StageError){0};
}
// QueryType identifies the expected protocol on the original, fixed peer.
// It is only a preflight. Never treat this answer as proof of trust.
static StageError queryConnection(DeskLogin *s,int (*active)(void*),void *ctx,void (*mark)(int)){
    if(!active(ctx))return stop(49);
    Handle dev=0;
    if(mark)mark(75);
    StageError e=stageError(idevice_new_tcp_socket(&peer,sizeof peer,"IPCC Desk",&dev),75,0);
    if(e.step||!dev){
        if(dev)idevice_free(dev);
        return e.step?e:stop(75);
    }
    if(!active(ctx)){idevice_free(dev);return stop(49);}
    char *type=0;
    if(mark)mark(76);
    e=stageError(idevice_get_type(dev,&type),76,0);
    int ok=!e.step&&type&&!strcmp(type,"com.apple.mobile.lockdown");
    if(type)idevice_string_free(type);
    if(!ok){
        idevice_free(dev);
        return e.step?e:(StageError){.step=76,.code=13};
    }
    if(!active(ctx)){idevice_free(dev);return stop(49);}
    if(mark)mark(77);
    // lockdownd_new takes ownership of dev for valid non-null arguments.
    e=stageError(lockdownd_new(dev,&s->ld),77,0);
    if(e.step||!s->ld)return e.step?e:stop(77);
    return (StageError){0};
}
static StageError attempt(DeskLogin *s,const unsigned char *data,unsigned long n,
                          int (*active)(void*),void *ctx,void (*mark)(int),int queryFirst){
    StageError e=queryFirst?queryConnection(s,active,ctx,mark):
                            providerConnection(s,data,n,active,ctx,mark);
    if(e.step)return e;
    if(!active(ctx))return stop(49);
    if(mark)mark(12);
    e=stageError(idevice_pairing_file_from_bytes(data,n,&s->pair),12,0);
    if(e.step||!s->pair)return e.step?e:stop(12);
    if(!active(ctx))return stop(49);
    if(mark)mark(13);
    e=stageError(lockdownd_start_session(s->ld,s->pair),13,0);
    if(e.step)return e;
    return active(ctx)?(StageError){0}:stop(49);
}
static int transient(StageError e){
    if(e.step!=11&&e.step!=13)return 0;
    if(e.code==109||e.code==19)return 1;
    if(e.code!=1)return 0;
    switch(e.io){
        case 1:case 2:case 3:case 4:case 6:case 10:case 17:return 1;
        default:return 0;
    }
}
// At most one fresh login on a read-only action before any device reads.
// Never resend a carrier install or retry a trust, certificate or lock error.
StageError deskLogin(DeskLogin *out,const unsigned char *data,unsigned long n,
                     int allowRetry,int (*active)(void*),void *ctx,void (*mark)(int),
                     void (*delay)(void),int *retried){
    if(retried)*retried=0;
    if(!out||out->provider||out->ld||out->pair||!active||!data||!n)return stop(49);
    StageError e=attempt(out,data,n,active,ctx,mark,atomic_load(&preferQuery));
    if(!e.step)return e;
    deskLogout(out);
    if(!allowRetry||!delay||!transient(e)||!active(ctx))return e;
    delay();
    if(!active(ctx))return stop(49);
    if(retried)*retried=1;
    e=attempt(out,data,n,active,ctx,mark,1);
    if(e.step)deskLogout(out);
    else atomic_store(&preferQuery,1);
    return e;
}
