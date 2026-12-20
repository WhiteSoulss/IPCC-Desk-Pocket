#include "src/Recovery.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
int main(void){
    unsigned char b[2],again[2];
    assert(!pocketPack(-1,b)&&!pocketPack(100,b));
    for(int i=0;i<100;i++){
        assert(pocketPack(i,b));
        FILE *f=tmpfile();assert(f);
        assert(fwrite(b,1,2,f)==2);rewind(f);assert(fread(again,1,2,f)==2);fclose(f);
        int step=pocketUnpack(again,2);
        assert(step==i);
        assert(pocketResetAutomation(step,0));
        assert(pocketResetAutomation(step,1)==!!i);
        assert(pocketUnpack(again,1)==99);
        for(int bit=0;bit<16;bit++){
            again[bit/8]^=1<<(bit%8);
            assert(pocketUnpack(again,2)==99);
            again[bit/8]^=1<<(bit%8);
        }
    }
    assert(pocketUnpack(NULL,2)==99);
    assert(pocketCurrent(1,1,0));assert(pocketCurrent(1,1,64.9));
    assert(!pocketCurrent(2,1,0));assert(!pocketCurrent(2,1,6));
    assert(!pocketCurrent(3,3,-1));assert(!pocketCurrent(1,1,65));assert(!pocketCurrent(0,0,NAN));
    for(int rp=0;rp<2;++rp)for(int ext=0;ext<2;++ext)
    for(int alt=0;alt<2;++alt)for(int line=0;line<2;++line)
    for(int approved=-1;approved<=4;++approved){
        int route=pocketRouteID(rp,ext,alt);
        assert(route==(alt?0:rp?(ext?3:2):1));
        int good=line&&!alt&&approved==(rp?2+ext:1);
        assert(pocketApproved(approved,route,line)==good);
    }
    assert(!pocketApproved(4,4,1));
    puts("PASS 97 foreground pairing-mode opt-in cases");
    puts("Recovery markers, corruption, upgrade, background cancellation and deadline passed.");
}
