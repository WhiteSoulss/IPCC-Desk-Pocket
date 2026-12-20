// One heartbeat per service operation. All blocking work runs off the UI thread.
// Use only the already authenticated lockdown connection. Never keep pairing
// credentials, Objective-C blocks or a reference to the session in the worker.
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <time.h>
#include "Pulse.h"

struct PocketPulse {
    Handle client;
    pthread_t thread;
    unsigned long long interval;
    _Atomic int stop,failed;
    StageError error;
};
static StageError fault(int n){return (StageError){.step=n};}
static int current(const PairedSession *s,int step){
    if(!s||!s->active||!s->active(s->context))return 0;
    if(s->mark)s->mark(step);
    return 1;
}
static StageError exchange(PocketPulse *p,const PairedSession *first){
    if(first&&!current(first,69))return fault(49);
    unsigned long long next=0;
    // A single continuous read. Retrying short timed-out reads could discard part of a plist.
    StageError e=stageError(heartbeat_get_marco(p->client,15,&next),first?69:72,0);
    if(e.step)return e;
    if(!next||next>60)return fault(74);
    if(atomic_load_explicit(&p->stop,memory_order_acquire))return (StageError){0};
    if(first&&!current(first,70))return fault(49);
    e=stageError(heartbeat_send_polo(p->client),first?70:73,0);
    if(!e.step)p->interval=next;
    return e;
}
static void *respond(void *arg){
    PocketPulse *p=arg;
    for(;;){
        // Wake one second before the next advertised Marco. A common short
        // operation can then finish without waiting ten seconds on a socket.
        unsigned ticks=(unsigned)(p->interval*10);
        ticks=ticks>10?ticks-10:5;
        const struct timespec delay={0,100000000L};
        for(unsigned i=0;i<ticks;i++){
            if(atomic_load_explicit(&p->stop,memory_order_acquire))return NULL;
            (void)nanosleep(&delay,NULL);
        }
        if(atomic_load_explicit(&p->stop,memory_order_acquire))return NULL;
        StageError e=exchange(p,NULL);
        if(e.step){
            p->error=e;
            atomic_store_explicit(&p->failed,1,memory_order_release);
            return NULL;
        }
    }
}
StageError pocketPulseStart(const PairedSession *s,PocketPulse **out){
    if(!s||!out||*out)return fault(65);
    PocketPulse *p=calloc(1,sizeof(*p));
    if(!p)return fault(71);
    atomic_init(&p->stop,0);
    atomic_init(&p->failed,0);
    StageError e=pocketHeartbeatService(s,&p->client);
    if(!e.step)e=exchange(p,s);
    if(!e.step&&!current(s,71))e=fault(49);
    if(!e.step){
        pthread_attr_t attr;
        if(pthread_attr_init(&attr))e=fault(71);
        else {
            if(pthread_attr_setstacksize(&attr,2UL*1024*1024)||pthread_create(&p->thread,&attr,respond,p))e=fault(71);
            pthread_attr_destroy(&attr);
        }
    }
    if(e.step){
        if(p->client)heartbeat_client_free(p->client);
        free(p);
        return e;
    }
    *out=p;
    return (StageError){0};
}
StageError pocketPulseError(const PocketPulse *p){
    if(p&&atomic_load_explicit(&p->failed,memory_order_acquire))return p->error;
    return (StageError){0};
}
void pocketPulseEnd(PocketPulse **owner){
    if(!owner||!*owner)return;
    PocketPulse *p=*owner;
    *owner=NULL;
    atomic_store_explicit(&p->stop,1,memory_order_release);
    // A heartbeat reader may still own the socket. Do not close under it.
    if(pthread_join(p->thread,NULL))return;
    heartbeat_client_free(p->client);
    free(p);
}
