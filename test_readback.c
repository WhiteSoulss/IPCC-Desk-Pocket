#include <assert.h>
#include <stdio.h>
#include "src/Readback.h"
int main(void){
    unsigned count=0;
    double now=1000000;
    for(int i=-1;i<=3;i++)for(int j=-1;j<=3;j++)
    for(int same=0;same<2;same++)for(int fresh=0;fresh<2;fresh++)
    for(int secs=0;secs<=181;secs++){
        int state=deskReadback(i,j,same);
        int matched=(i==1&&j==1)||(i==2&&j==2);
        int different=(i==1&&j==2)||(i==2&&j==1);
        if(!i)assert(state==CHECK_NONE);
        else if(!same||(!matched&&!different))assert(state==CHECK_LOCKED);
        else assert(state==(matched?CHECK_MATCHED:CHECK_WAITING));
        for(int slot=0;slot<2;slot++){
            assert(deskCanConfirmHere(i,j,slot,same,fresh)==(slot&&same&&matched&&fresh));
        }
        assert(deskCanFinish(i,j,same,fresh,now-secs,now)==(different&&same&&fresh&&secs>=180));
        assert(deskSecondsLeft(now-secs,now)==(secs>=180?0:180-secs));
        count++;
    }
    assert(!deskCanFinish(1,2,1,1,0,now));
    assert(deskSecondsLeft(now,now-120)==180);
    assert(deskSecondsLeft(now,now+179.999)==1);
    assert(deskSecondsLeft(now,now+180)==0);
    assert(deskSecondsLeft(0,now)==0);
    // A failed read after HK submission must neither resolve nor unlock.
    assert(deskReadback(1,0,0)==CHECK_LOCKED);
    assert(deskReadback(1,1,0)==CHECK_LOCKED);
    assert(deskReadback(1,1,1)==CHECK_MATCHED);
    assert(deskReadback(2,2,1)==CHECK_MATCHED);
    printf("PASS %u simulated pending-target, fresh-read and cooldown checks\n",count);
}
