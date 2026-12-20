// A random, credential-free echo to our own UDP port over the single local WireGuard route.
// This checks reachability only. The actual session must still use the device's own trust record.
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <poll.h>
#include <stdint.h>
#include <signal.h>
#include <errno.h>
#include <time.h>

// Install once, before starting any network workers. A disconnected TCP peer
// should return EPIPE to the client library instead of terminating the app.
int deskNetPrepare(void) {
    struct sigaction sa={0};
    sa.sa_handler=SIG_IGN;
    if(sigemptyset(&sa.sa_mask)!=0)return 0;
    return sigaction(SIGPIPE,&sa,NULL)==0;
}

static int64_t millis(void) {
    struct timespec t;
    if(clock_gettime(CLOCK_MONOTONIC,&t)!=0)return -1;
    return (int64_t)t.tv_sec*1000+t.tv_nsec/1000000;
}
static int transient(int code) {
    return code==ECONNREFUSED || code==EAGAIN || code==EWOULDBLOCK;
}
static int localProbe(uint32_t source, uint32_t target, int (*keepGoing)(void *), void *context) {
    if(keepGoing&&!keepGoing(context))return 0;
    int s=socket(AF_INET, SOCK_DGRAM, 0);
    if(s<0)return 0;
    struct sockaddr_in here={0};
    here.sin_family=AF_INET;
#ifdef __APPLE__
    here.sin_len=sizeof(here);
#endif
    here.sin_addr.s_addr=htonl(source);
    socklen_t len=sizeof(here);
    int ok=0;
    if(bind(s,(struct sockaddr *)&here,len)!=0||getsockname(s,(struct sockaddr *)&here,&len)!=0||!here.sin_port)goto done;
    struct sockaddr_in there=here;
    there.sin_addr.s_addr=htonl(target);
    if(connect(s,(struct sockaddr *)&there,sizeof(there))!=0)goto done;
    unsigned char random[24],rx[25];
    arc4random_buf(random,sizeof(random));
    // Allow the client to renegotiate after a stale session (~15s) and
    // retry a lost handshake (~5s). Never spin through the budget on ICMP.
    int64_t start=millis();
    if(start<0)goto done;
    for(int i=0;i<34;i++){
        int64_t deadline=start+(i+1)*650;
        int sent=0, pauseOnly=0;
        for(;;){
            if(keepGoing&&!keepGoing(context))goto done;
            int64_t now=millis();
            if(now<0)goto done;
            if(now>=deadline)break;
            if(!sent){
                ssize_t n=send(s,random,sizeof(random),MSG_DONTWAIT);
                if(n<0&&errno==EINTR)continue;
                if(n!=(ssize_t)sizeof(random)){
                    if(n>=0||!transient(errno))goto done;
                    pauseOnly=1;
                }
                sent=1;
            }
            struct pollfd p={s,POLLIN,0};
            int r=poll(pauseOnly?NULL:&p,pauseOnly?0:1,(int)(deadline-now));
            if(r<0&&errno==EINTR)continue;
            if(r<0||(p.revents&(POLLHUP|POLLNVAL)))goto done;
            if(!r)break;
            ssize_t n=recv(s,rx,sizeof(rx),MSG_DONTWAIT);
            if(n<0){
                if(errno==EINTR)continue;
                if(!transient(errno))goto done;
                pauseOnly=1;
                continue;
            }
            if(n==(ssize_t)sizeof(random)&&!memcmp(random,rx,sizeof(random))){
                ok=!keepGoing||keepGoing(context);
                goto done;
            }
        }
    }
done:
    close(s);return ok;
}
int deskCheckWG(int (*keepGoing)(void *),void *context){
    return localProbe(0x0A07000A,0x0A070001,keepGoing,context);
}
#ifdef DESK_TEST_PROBE
#include <assert.h>
static int allowChecks(void *ctx){return (*(int*)ctx)-- > 0;}
int main(void){
    assert(deskNetPrepare());
    assert(raise(SIGPIPE)==0);
    for(int i=0;i<20;i++)assert(localProbe(0x7f000001,0x7f000001,NULL,NULL));
    int checks=0;
    assert(!deskCheckWG(allowChecks,&checks)&&checks==-1);
    checks=2;
    assert(!localProbe(0x7f000001,0x7f000001,allowChecks,&checks)&&checks==-1);
    checks=8;
    assert(localProbe(0x7f000001,0x7f000001,allowChecks,&checks));
    return 0;
}
#endif
