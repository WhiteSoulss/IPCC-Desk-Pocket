// Simulated idevice 0.1.68 ownership and cancellation. No real credentials,
// network access, AFC writes or IPCC installation in this test executable.
#include "src/PairedRP.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

enum { Record,Socket,Control,Hello,Adapter,Handshake,LD,Files,Installer,Info,Count };
enum { Wrap=820, WithError=1, EmptySuccess, CancelAfter, PartialError, CancelBefore, NoVolume };
static int allocated[Count],last,stopped,cause,scenario,tests,verified;
static int opened[Count],actions[900];
static const unsigned char sample[439]={1};
static StageServiceError problem={1,0,"UnexpectedEof"};
static StageServiceError missing={106,30,""};
static Handle take(int id){
    assert(!allocated[id]);allocated[id]=1;opened[id]++;
    return allocated+id;
}
static void owns(Handle h,int id){assert(h==allocated+id&&allocated[id]);}
static void drop(Handle h,int id){owns(h,id);allocated[id]=0;}
static void clear(void){for(int i=0;i<Count;i++)assert(!allocated[i]);}
static void start(int step,int which){
    clear();tests++;cause=step;scenario=which;last=stopped=verified=0;
    memset(opened,0,sizeof opened);memset(actions,0,sizeof actions);
}
static int alive(void *p){assert(p==&stopped);return !stopped;}
static void stamp(int step){
    assert(!stopped);last=step;
    if(cause==step&&scenario==CancelBefore)stopped=1;
}
static int here(int step){
    assert(!stopped&&last==(step==Wrap?82:step));
    assert(++actions[step]==1);
    if(cause!=step)return 0;
    if(scenario==CancelAfter)stopped=1;
    return scenario;
}
static Failure create(int step,int id,Handle *out){
    int kind=here(step);
    assert(out&&!*out);
    if(kind==WithError)return &problem;
    if(kind==EmptySuccess)return 0;
    *out=take(id);
    return kind==PartialError?&problem:0;
}
static void peerCheck(const void *p,unsigned int len,const char *label){
    unsigned char expected[16]={16,2,0xc0,0,10,7,0,1};
    assert(len==sizeof expected&&memcmp(p,expected,len)==0);
    assert(!strcmp(label,"IPCC Desk"));
}
void idevice_error_free(Failure e){assert(e==&problem||e==&missing);}
Failure rp_pairing_file_from_bytes(const unsigned char *bytes,unsigned long n,Handle *out){
    assert(bytes==sample&&n==sizeof sample);
    return create(80,Record,out);
}
void rp_pairing_file_free(Handle record){drop(record,Record);}
Failure pocket_verified_rp_tunnel(const void *p,unsigned int n,const char *label,Handle record,
                                  Handle *ad,Handle *hs,unsigned int *phase){
    peerCheck(p,n,label);owns(record,Record);
    assert(phase&&!*ad&&!*hs&&!verified&&!opened[Socket]);
    assert(!allocated[Control]&&!allocated[Hello]&&!allocated[Socket]);
    if(cause>=81&&cause<=83){
        *phase=(unsigned)cause;
        if(scenario==WithError)return &problem;
        if(scenario==CancelAfter)stopped=1;
        if(scenario==PartialError){*ad=take(Adapter);return &problem;}
        return 0;
    }
    *phase=84;
    int kind=here(84);
    if(kind==WithError)return &problem;
    verified=1;
    *ad=take(Adapter);
    if(kind==EmptySuccess)return 0;
    *hs=take(Handshake);
    return kind==PartialError?&problem:0;
}
static void auth(Handle ad,Handle hs){
    assert(verified&&!allocated[Record]);owns(ad,Adapter);owns(hs,Handshake);
}
void adapter_free(Handle ad){assert(!allocated[Handshake]);drop(ad,Adapter);}
void rsd_handshake_free(Handle hs){assert(!allocated[LD]);drop(hs,Handshake);}
Failure lockdownd_connect_rsd(Handle ad,Handle hs,Handle *out){
    auth(ad,hs);return create(85,LD,out);
}
void lockdownd_client_free(Handle ld){
    assert(!allocated[Files]&&!allocated[Installer]);drop(ld,LD);
}
Failure afc_client_connect_rsd(Handle ad,Handle hs,Handle *out){
    auth(ad,hs);assert(allocated[LD]);return create(86,Files,out);
}
void afc_client_free(Handle f){assert(!allocated[Info]);drop(f,Files);}
Failure afc_get_device_info(Handle client,FileServiceInfo *info){
    owns(client,Files);
    int kind=here(57);
    if(kind==WithError)return &problem;
    if(kind==NoVolume)return &missing;
    info->model=take(Info);return 0;
}
void afc_device_info_free(FileServiceInfo *info){drop(info->model,Info);}
Failure installation_proxy_connect_rsd(Handle ad,Handle hs,Handle *out){
    auth(ad,hs);assert(allocated[LD]);return create(87,Installer,out);
}
void installation_proxy_client_free(Handle client){drop(client,Installer);}
static StageError login(DeskRP *s){return deskRPLogin(s,sample,sizeof sample,alive,&stopped,stamp);}
static StageError files(DeskRP *s,Handle *out){return deskRPFiles(s,out,alive,&stopped,stamp);}
static StageError installer(DeskRP *s,Handle *out){return deskRPInstaller(s,out,alive,&stopped,stamp);}
static void refused(int step,int kind){
    start(step,kind);
    DeskRP state={0};Handle out=0;
    StageError e=login(&state);
    int expected=kind==CancelBefore||kind==CancelAfter?49:step==Wrap?82:step;
    assert(e.step==expected);
    if(kind==WithError||kind==PartialError)assert(e.code==1&&e.io==1);
    if(step==80||step==81||step==82||step==83||step==Wrap)assert(!actions[84]);
    if(step==84)assert(!actions[85]);
    assert(!state.adapter&&!state.handshake&&!state.ld);clear();
    assert(files(&state,&out).step==49&&installer(&state,&out).step==49);
    assert(!out&&!actions[86]&&!actions[87]);deskRPLogout(&state);clear();
}
static void deniedService(int step,int kind){
    start(step,kind);
    DeskRP state={0};Handle out=0;
    assert(!login(&state).step);
    StageError e=step==87?installer(&state,&out):files(&state,&out);
    assert(e.step==(kind==CancelBefore||kind==CancelAfter?49:step));
    assert(!out&&!allocated[Files]&&!allocated[Installer]);
    assert(step==87?!actions[86]:!actions[87]);
    if(step==86)assert(!actions[57]);
    deskRPLogout(&state);clear();
}
int main(void){
    start(0,0);
    assert(!deskRPParse(0,439)&&!deskRPParse(sample,0));
    assert(!deskRPParse(sample,99)&&!deskRPParse(sample,16385));
    assert(!actions[80]);last=80;
    assert(deskRPParse(sample,sizeof sample));clear();assert(!actions[84]);
    start(80,WithError);last=80;assert(!deskRPParse(sample,sizeof sample));clear();
    start(0,0);
    DeskRP state={0};Handle a=0,c=0;
    assert(login(0).step==49&&!actions[80]);
    assert(deskRPLogin(&state,sample,sizeof sample,0,&stopped,stamp).step==49);
    assert(deskRPLogin(&state,0,0,alive,&stopped,stamp).step==80);
    assert(!login(&state).step&&!actions[86]&&!actions[87]&&!actions[57]);
    assert(login(&state).step==49);
    assert(!files(&state,&a).step&&a&&!actions[87]);
    assert(installer(&state,&a).step==49);
    assert(!installer(&state,&c).step&&c);
    installation_proxy_client_free(c);afc_client_free(a);
    deskRPLogout(&state);deskRPLogout(&state);deskRPLogout(0);clear();
    start(57,NoVolume);a=0;
    assert(!login(&state).step&&!files(&state,&a).step&&a&&!actions[87]);
    afc_client_free(a);deskRPLogout(&state);clear();
    // A81: refuse before trust verification or any device service, keep the typed cause.
    const StageServiceError causes[]={
        {109,0,"Timeout"},{1,0,"Socket(Os { code: 60, kind: TimedOut })"},
        {1,0,"Socket(Os { code: 61, kind: ConnectionRefused })"},
        {1,0,"Socket(Os { code: 13, kind: PermissionDenied })"},
        {1,0,"Socket(Os { code: 51, kind: NetworkUnreachable })"},
        {1,0,"Socket(Os { code: 65, kind: HostUnreachable })"},
        {1,0,"Socket(Os { code: 49, kind: AddrNotAvailable })"},
        {1,0,"Socket(ConnectionReset)"},{1,0,"Socket(ConnectionAborted)"},
        {16,0,"InternalError"},{1,0,"unknown"}
    };
    const int detail[]={0,4,5,7,9,12,11,2,10,0,0};
    StageServiceError saveProblem=problem;
    for(unsigned i=0;i<sizeof causes/sizeof *causes;i++){
        start(81,WithError);
        problem=causes[i];
        DeskRP stoppedRP={0};Handle noClient=0;
        StageError refusedRP=login(&stoppedRP);
        assert(refusedRP.step==81&&refusedRP.code==problem.code&&!refusedRP.sub);
        assert(refusedRP.io==detail[i]&&!verified&&!actions[84]&&!actions[85]);
        assert(files(&stoppedRP,&noClient).step==49&&installer(&stoppedRP,&noClient).step==49);
        assert(!noClient&&!actions[86]&&!actions[87]);clear();
    }
    problem=saveProblem;
    puts("PASS 11 simulated A81 causes, no verification/service/installer after a failed connection");
    int steps[]={80,81,82,83,84,85};
    for(unsigned i=0;i<sizeof steps/sizeof *steps;i++){
        int step=steps[i];
        for(int kind=WithError;kind<=CancelBefore;kind++){
            if(step>=81&&step<=83&&(kind==CancelBefore||kind==EmptySuccess))continue;
            refused(step,kind);
        }
    }
    for(int kind=WithError;kind<=CancelBefore;kind++){
        deniedService(86,kind);deniedService(87,kind);
        if(kind!=EmptySuccess&&kind!=PartialError)deniedService(57,kind);
    }
    const char *route="verified-only";
    printf("PASS %d simulated RP %s cases, authorization, service isolation, cancellation and ownership\n",tests,route);
    return 0;
}
