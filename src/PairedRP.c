// idevice-ffi 0.1.68. No record generation, persistence, logging, PIN
// handling, host selection or IPCC operations in this module.
#include "PairedRP.h"

extern Failure rp_pairing_file_from_bytes(const unsigned char *,unsigned long,Handle *);
extern void rp_pairing_file_free(Handle);
extern Failure pocket_verified_rp_tunnel(const void *,unsigned int,const char *,Handle,
                                         Handle *,Handle *,unsigned int *);
extern Failure lockdownd_connect_rsd(Handle,Handle,Handle *);
extern Failure afc_client_connect_rsd(Handle,Handle,Handle *);
extern Failure installation_proxy_connect_rsd(Handle,Handle,Handle *);
extern void rsd_handshake_free(Handle);
extern void adapter_free(Handle);

// Darwin sockaddr_in, fixed to the same local device route as the original
// transport. Network byte order 0xc000 = 49152. Never discover other peers.
_Alignas(16) static const Endpoint rpPeer={16,2,{192,0},{10,7,0,1},{0}};
_Static_assert(sizeof(Endpoint)==16 && sizeof(FileServiceInfo)==32,"iOS arm64 ABI");
static const char label[]="IPCC Desk";
static StageError stop(int step){return (StageError){.step=step};}
static StageError parse(const unsigned char *bytes,unsigned long n,Handle *out){
    if(!bytes||n<100||n>16384)return stop(80);
    StageError e=stageError(rp_pairing_file_from_bytes(bytes,n,out),80,0);
    return e.step||*out?e:stop(80);
}
int deskRPParse(const unsigned char *bytes,unsigned long n){
    Handle record=0;
    StageError e=parse(bytes,n,&record);
    if(record)rp_pairing_file_free(record);
    return !e.step;
}
void deskRPLogout(DeskRP *s){
    if(!s)return;
    if(s->ld)lockdownd_client_free(s->ld);
    if(s->handshake)rsd_handshake_free(s->handshake);
    if(s->adapter)adapter_free(s->adapter);
    *s=(DeskRP){0};
}
typedef struct {int (*active)(void *);void *ctx;void (*mark)(int);} Guard;
static int live(const Guard *g){return g->active&&g->active(g->ctx);}
static int begin(const Guard *g,int step){
    if(!live(g))return 0;
    if(g->mark)g->mark(step);
    return live(g);
}


StageError deskRPLogin(DeskRP *out,const unsigned char *bytes,unsigned long n,
                       int (*active)(void *),void *ctx,void (*mark)(int)){
    Guard g={active,ctx,mark};
    if(!out||out->adapter||out->handshake||out->ld||!begin(&g,80))return stop(49);
    Handle record=0;
    StageError e=parse(bytes,n,&record);
    // The pinned strict build returns an error on unsuccessful validation,
    // never starting pair-setup. The FFI borrows the supplied record.
    if(!e.step){
        if(!begin(&g,84))e=stop(49);
        else {
            unsigned int phase=81;
            Failure fail=pocket_verified_rp_tunnel(&rpPeer,sizeof rpPeer,label,record,
                                                    &out->adapter,&out->handshake,&phase);
            e=stageError(fail,phase>=81&&phase<=84?(int)phase:84,0);
            if(!e.step&&(phase!=84||!out->adapter||!out->handshake))e=stop(84);
        }
    }
    if(record)rp_pairing_file_free(record);
    if(!e.step){
        if(!begin(&g,85))e=stop(49);
        else {
            // Requests com.apple.mobile.lockdown.remote.trusted and performs
            // RSD check-in. No fallback to a non-trusted service.
            e=stageError(lockdownd_connect_rsd(out->adapter,out->handshake,&out->ld),85,0);
            if(!e.step&&!out->ld)e=stop(85);
        }
    }
    if(!live(&g))e=stop(49);
    if(e.step)deskRPLogout(out);
    return e;
}

static StageError service(DeskRP *s,Handle *out,const Guard *g,int installer){
    if(!s||!s->adapter||!s->handshake||!s->ld||!out||*out)return stop(49);
    int step=installer?87:86;
    if(!begin(g,step))return stop(49);
    Handle client=0;
    Failure f=installer?installation_proxy_connect_rsd(s->adapter,s->handshake,&client):
                        afc_client_connect_rsd(s->adapter,s->handshake,&client);
    StageError e=stageError(f,step,0);
    if(!e.step&&!client)e=stop(step);
    if(!e.step&&!installer){
        if(!begin(g,57))e=stop(49);
        else {
            FileServiceInfo info={0};
            e=stageError(afc_get_device_info(client,&info),57,0);
            if(!e.step)afc_device_info_free(&info);
            // Same as the original file service: absent optional volume fields
            // are an AFC reply. All directory and content checks remain required.
            else if(e.code==106&&e.sub==30)e=stop(0);
        }
    }
    if(!live(g))e=stop(49);
    if(e.step){
        if(client){
            if(installer)installation_proxy_client_free(client);
            else afc_client_free(client);
        }
    }else *out=client;
    return e;
}
StageError deskRPFiles(DeskRP *s,Handle *out,int (*active)(void*),void *ctx,void (*mark)(int)){
    return service(s,out,&(Guard){active,ctx,mark},0);
}
StageError deskRPInstaller(DeskRP *s,Handle *out,int (*active)(void*),void *ctx,void (*mark)(int)){
    return service(s,out,&(Guard){active,ctx,mark},1);
}
