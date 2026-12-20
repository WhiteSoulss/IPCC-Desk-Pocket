// Use a mock monotonic clock. No network traffic or Apple credentials.
#include <assert.h>
#include <time.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <stdint.h>
#include <poll.h>
#include <errno.h>
#include <string.h>
static int64_t ms;
static int count,errMode;
static unsigned char sentBytes[24];
static int fakeClock(clockid_t clock,struct timespec *out){
    assert(clock==CLOCK_MONOTONIC);out->tv_sec=ms/1000;out->tv_nsec=(ms%1000)*1000000;return 0;
}
static ssize_t fakeSend(int fd,const void *data,size_t size,int flags){
    (void)fd;(void)flags;assert(size==24);
    count++;
    if(count==1){errno=EINTR;return -1;}
    if(count==2){errno=ECONNREFUSED;return -1;}
    memcpy(sentBytes,data,size);return (ssize_t)size;
}
static int fakePoll(struct pollfd *p,nfds_t n,int timeout){
    assert(timeout>0&&timeout<=650);
    if(n==1&&ms>=15600&&errMode!=1){p->revents=POLLIN;ms+=10;return 1;}
    ms+=timeout;return 0;
}
static ssize_t fakeReceive(int fd,void *buf,size_t len,int flags){
    (void)fd;(void)flags;assert(len==25);memcpy(buf,sentBytes,24);
    if(errMode==2)((unsigned char*)buf)[3]^=1;
    return 24;
}
#define clock_gettime fakeClock
#define send fakeSend
#define poll fakePoll
#define recv fakeReceive
#include "src/Probe.c"
int main(void){
    for(errMode=0;errMode<3;errMode++){
        ms=0;count=0;int ok=localProbe(0x7f000001,0x7f000001,NULL,NULL);
        assert(ok==(errMode==0));
        if(!errMode)assert(ms==15610);else assert(ms==22100);
        assert(count<=35);
    }
    return 0;
}
