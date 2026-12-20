// Only transfer already-verified in-app carrier files using normal paired AFC.
// No file paths, line identifiers, packet contents or FFI error text in diagnostics.
#include <stdio.h>
#include <string.h>
#include "Stage.h"
#define ROOT "/PublicStaging"
#define APP ROOT "/IPCCDesk"
#define CHUNK 1024UL
_Static_assert(sizeof(StageFileInfo)==56 && sizeof(StageServiceError)==16,"arm64 idevice ABI");
typedef struct {
    StageRun *run;
    Handle client;
    int (*active)(void *);
    void *context;
    void (*mark)(int);
} Task;
// Only expose an enumerated kind, never the underlying Rust debug string.
static int socketKind(const char *msg){
    if(!msg)return 0;
    static const char *const tags[]={"UnexpectedEof","ConnectionReset","BrokenPipe","TimedOut","ConnectionRefused","NotConnected","PermissionDenied","InvalidData","NetworkUnreachable","ConnectionAborted","AddrNotAvailable","HostUnreachable","WouldBlock","WriteZero"};
    for(unsigned i=0;i<sizeof(tags)/sizeof(tags[0]);i++)
        if(strstr(msg,tags[i]))return (int)i+1;
    return 0;
}
StageError stageError(Failure e,int step,int index){
    StageError result={0};
    if(e){
        const StageServiceError *f=e;
        result=(StageError){step,index,f->code,f->sub,f->code==1?socketKind(f->message):0};
        // Only distinguish known transport phrases in memory. No raw debug strings escape.
        if(step==13 && result.code==1 && result.io==1 && f->message){
            if(strstr(f->message,"tls handshake eof"))result.io=15;
            else if(strstr(f->message,"peer closed connection without sending TLS close_notify"))result.io=16;
            else if(strstr(f->message,"early eof"))result.io=17;
        }
        idevice_error_free(e);
    }
    return result;
}
static int fail(Task *t,int step,int idx){
    if(!t->run->error.step)t->run->error=(StageError){step,idx,0,0,0};
    return 0;
}
static int check(Task *t,Failure failure,int step,int idx){
    if(!failure)return 1;
    StageError e=stageError(failure,step,idx);
    if(!t->run->error.step)t->run->error=e;
    return 0;
}
static int live(Task *t){
    if(t->active && t->active(t->context))return 1;
    return fail(t,49,0);
}
static void tag(Task *t,int n){if(t->mark)t->mark(n);}
static int directory(Task *t,const char *path,int step){
    if(!live(t))return 0;
    tag(t,step);
    for(int attempt=0;attempt<2;attempt++){
        int phase=attempt?(step==33?62:64):step;
        if(attempt){if(!live(t))return 0;tag(t,phase);}
        StageFileInfo info={0};
        Failure f=afc_get_file_info(t->client,path,&info);
        if(!f){
            int ok=info.type&&!strcmp(info.type,"S_IFDIR")&&!info.link;
            afc_file_info_free(&info);
            return ok?1:fail(t,phase,0);
        }
        StageError e=stageError(f,phase,0);
        if(attempt||e.code!=106||e.sub!=8){t->run->error=e;return 0;}
        if(!live(t))return 0;
        phase=step==33?61:63;tag(t,phase);
        f=afc_make_directory(t->client,path);
        if(f){
            e=stageError(f,phase,0);
            if(e.code!=106||e.sub!=16){t->run->error=e;return 0;}
        }
    }
    return fail(t,step,0);
}
static int create(Task *t,const char *path,int step){
    if(!live(t))return 0;
    tag(t,step);
    return check(t,afc_make_directory(t->client,path),step,0);
}
static int isUUID(const char *s){
    if(!s||strlen(s)!=36)return 0;
    for(int j=0;j<36;j++){
        char c=s[j];
        if(j==8||j==13||j==18||j==23){if(c!='-')return 0;}
        else if(!(c>='0'&&c<='9')&&!(c>='A'&&c<='F')&&!(c>='a'&&c<='f'))return 0;
    }
    return 1;
}
static int isSelector(const char *s){
    if(!s||strncmp(s,"45412",5))return 0;
    int n=0;
    while(*s>='0'&&*s<='9'){s++;n++;}
    if(n<14||n>16||strncmp(s,"_ID-",4))return 0;
    s+=4;n=0;
    while(*s>='0'&&*s<='9'){s++;n++;}
    return n>=18&&n<=22&&!strcmp(s,"_ID-.bundle");
}
static int safeName(const char *s){
    if(!s||!*s||strlen(s)>96)return 0;
    if(!strncmp(s,"signatures/",11))s+=11;
    if(!*s||*s=='.')return 0;
    for(;*s;s++){
        char c=*s;
        if(!(c>='a'&&c<='z')&&!(c>='A'&&c<='Z')&&!(c>='0'&&c<='9')&&c!='.'&&c!='_'&&c!='-')return 0;
    }
    return 1;
}
static int oneFile(Task *t,const char *path,const StageItem *item,int idx){
    Handle fd=NULL;
    if(!live(t))return 0;
    tag(t,40);
    if(!check(t,afc_file_open(t->client,path,3,&fd),40,idx)||!fd)return fail(t,40,idx);
    tag(t,41);
    unsigned long done=0;
    while(done<item->size&&live(t)){
        unsigned long n=item->size-done;
        if(n>CHUNK)n=CHUNK;
        if(!check(t,afc_file_write(fd,item->bytes+done,n),41,idx))break;
        done+=n;
    }
    tag(t,42);
    check(t,afc_file_close(fd),42,idx);
    if(t->run->error.step||!live(t))return 0;
    // Reject appended bytes and non-regular objects before opening for readback.
    tag(t,47);
    StageFileInfo info={0};
    if(!check(t,afc_get_file_info(t->client,path,&info),47,idx))return 0;
    int exact=info.size==item->size&&info.type&&!strcmp(info.type,"S_IFREG")&&!info.link;
    afc_file_info_free(&info);
    if(!exact)return fail(t,47,idx);
    if(!live(t))return 0;
    // Verify only our new file through a fresh read handle before installation.
    fd=NULL;tag(t,43);
    if(!check(t,afc_file_open(t->client,path,1,&fd),43,idx)||!fd)return fail(t,43,idx);
    tag(t,44);
    done=0;
    while(done<item->size&&live(t)){
        unsigned long n=item->size-done,actual=0;
        unsigned char *p=NULL;
        if(n>CHUNK)n=CHUNK;
        Failure f=afc_file_read(fd,&p,n,&actual);
        if(!check(t,f,44,idx))break;
        int match=p&&actual&&actual<=n&&!memcmp(p,item->bytes+done,actual);
        if(p)afc_file_read_data_free(p,actual);
        if(!match){fail(t,45,idx);break;}
        done+=actual;
    }
    tag(t,46);
    check(t,afc_file_close(fd),46,idx);
    return !t->run->error.step&&done==item->size;
}
int pocketStage(StageRun *run,Handle afc,const char *uuid,const char *selector,
                const StageItem *items,int count,int (*active)(void *),void *context,void (*mark)(int)){
    if(!run||run->created)return 0;
    *run=(StageRun){0};
    Task t={run,afc,active,context,mark};
    if(!afc||!isUUID(uuid)||!isSelector(selector)||!items||(count!=5&&count!=6&&count!=8&&count!=9))return fail(&t,32,0);
    for(int i=0;i<count;i++){
        if(!safeName(items[i].name)||!items[i].bytes||!items[i].size||items[i].size>262144)return fail(&t,32,i+1);
        for(int j=0;j<i;j++)if(!strcmp(items[i].name,items[j].name))return fail(&t,32,i+1);
    }
    char path[384],base[256];
    int n=snprintf(run->path,sizeof(run->path),APP "/%s.ipcc",uuid);
    if(n<1||(size_t)n>=sizeof(run->path))return fail(&t,32,0);
    if(!directory(&t,ROOT,33)||!directory(&t,APP,34))return 0;
    if(!create(&t,run->path,35))return 0;
    run->created=1;
    n=snprintf(path,sizeof(path),"%s/Payload",run->path);
    if(n<1||(size_t)n>=sizeof(path))return fail(&t,32,0);
    if(!create(&t,path,36))return 0;
    n=snprintf(base,sizeof(base),"%s/%s",path,selector);
    if(n<1||(size_t)n>=sizeof(base))return fail(&t,32,0);
    if(!create(&t,base,37))return 0;
    n=snprintf(path,sizeof(path),"%s/signatures",base);
    if(n<1||(size_t)n>=sizeof(path))return fail(&t,32,0);
    if(!create(&t,path,38))return 0;
    for(int i=0;i<count;i++){
        n=snprintf(path,sizeof(path),"%s/%s",base,items[i].name);
        if(n<1||(size_t)n>=sizeof(path))return fail(&t,32,i+1);
        if(!oneFile(&t,path,items+i,i+1))return 0;
    }
    return live(&t);
}
int pocketRemove(StageRun *run,Handle afc){
    if(!run||!run->created)return 1;
    const size_t prefix=sizeof(APP "/")-1;
    if(!afc||strncmp(run->path,APP "/",prefix)||strlen(run->path)!=prefix+41||
       strcmp(run->path+prefix+36,".ipcc"))return 0;
    char uuid[37]={0};memcpy(uuid,run->path+prefix,36);
    if(!isUUID(uuid))return 0;
    run->created=0;
    StageError e=stageError(afc_remove_path_and_contents(afc,run->path),48,0);
    if(!e.step||(e.code==106&&e.sub==8))return 1;
    if(!run->error.step)run->error=e;
    return 0;
}
