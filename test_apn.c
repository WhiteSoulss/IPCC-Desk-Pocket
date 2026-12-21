#include <assert.h>
#include "src/APNPolicy.h"
int main(void){
    for(int actual=1;actual<=2;actual++){
        assert(apnPermitted(APN_STATUS,actual,0,1,1,0,0,0));
        assert(!apnPermitted(APN_STATUS,actual,actual,1,1,0,1,1));
        for(int origin=APN_MANUAL;origin<=APN_CONFIRMED;origin++){
            assert(apnPermitted(origin,actual,actual,1,1,0,1,119.9));
            assert(!apnPermitted(origin,actual,3-actual,1,1,0,1,10));
            assert(!apnPermitted(origin,actual,actual,0,1,0,1,10));
            assert(!apnPermitted(origin,actual,actual,1,0,0,1,10));
            assert(!apnPermitted(origin,actual,actual,1,1,1,1,10));
            assert(!apnPermitted(origin,actual,actual,1,1,0,0,10));
            assert(!apnPermitted(origin,actual,actual,1,1,0,1,120));
            assert(!apnPermitted(origin,actual,actual,1,1,0,1,-1));
        }
    }
    assert(!apnPermitted(3,1,1,1,1,0,1,10));
    assert(!apnPermitted(APN_CONFIRMED,0,0,1,1,0,1,10));
    assert(!apnIsManual(DESK_APN_CHECK)&&!apnIsManual(DESK_APN_AFTER));
    assert(apnIsManual(DESK_APN_HK)&&apnIsManual(DESK_APN_CN));
    assert(!apnWaiting(0,9)&&apnWaiting(10,9)&&apnWaiting(10,489)&&!apnWaiting(10,490));
    for(int bound=0;bound<=1;bound++){
        for(int carrier=1;carrier<=2;carrier++){
            assert(apnAfterAction(APN_RESIDENT,carrier,bound,0)==APN_INSPECT);
            assert(apnAfterAction(APN_FOLLOW,carrier,bound,0)==(bound?carrier:APN_SKIP));
            assert(apnAfterAction(APN_OFF,carrier,bound,0)==APN_SKIP);
            assert(apnAfterAction(APN_OFF,carrier,bound,1)==APN_SKIP);
            assert(apnAfterAction(APN_RESIDENT,carrier,bound,1)==(carrier==1?APN_REMOVE:APN_SKIP));
        }
    }
    assert(apnAfterAction(APN_RESIDENT,0,1,1)==APN_SKIP);
    assert(apnAfterAction(3,1,1,1)==APN_SKIP);
    assert(apnStatusFor(1,0)==APN_ABSENT&&apnStatusFor(1,1)==APN_WAITING);
    assert(apnStatusFor(2,0)==APN_PRESENT&&apnStatusFor(3,0)==APN_WAITING);
    assert(apnStatusFor(4,1)==APN_ABSENT&&apnStatusFor(5,0)==APN_CONFLICT);
    assert(apnStatusFor(6,0)==APN_OTHER&&apnStatusFor(7,1)==APN_FAILED);
    assert(apnStatusFor(0,0)==APN_FAILED&&apnStatusFor(10,1)==APN_WAITING);
    return 0;
}
