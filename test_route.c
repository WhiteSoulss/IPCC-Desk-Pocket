#include <assert.h>
#include <stdio.h>
#include "src/Route.h"
int main(void){
    unsigned paths=0,submissions=0,granted=0;
    for(int i=0;i<256;i++){
        assert(deskAddress(10,7,0,i)==((i==2||i==10)?i:0));
        assert(!deskAddress(10,7,1,i));
        assert(!deskAddress(192,168,0,i));
        assert(!deskAddress(10,8,0,i));
    }
    for(int i=-4;i<=256;i++){
        // Rows: inventory error, no en0, en0. Columns: none, legacy, WG, both.
        const int expect[3][4]={
            {-1,-1,-1,-1},
            {-2,(i==0||i==2)?-1:-3,i==10?110:-3,-3},
            {-2,i==2?2:-3,i==10?10:-3,-3}
        };
        for(int wifi=-1;wifi<=1;wifi++){
            for(int mask=0;mask<4;mask++){
                assert(deskRoute(wifi,mask&1,(mask>>1)&1,i)==expect[wifi+1][mask]);
                paths++;
            }
        }
        const int known=i==2||i==10||i==110;
        assert(deskKnownRoute(i)==known);
        assert(deskUsesWG(i)==(i==10||i==110));
        for(int tested=-4;tested<=256;tested++){
            for(int t=-2;t<=3;t++)for(int automatic=0;automatic<=1;automatic++){
                for(int voice=0;voice<=1;voice++){
                    int allowed=0;
                    if(i==tested&&known){
                        if(t==1)allowed=automatic?voice:1;
                        if(t==2)allowed=voice;
                    }
                    int got=deskCanSubmit(i,tested,t,automatic,voice);
                    assert(got==allowed);
                    granted+=(unsigned)got;
                    submissions++;
                }
            }
        }
        assert(!deskCanSubmit(i,i,1,-1,1));
        assert(!deskCanSubmit(i,i,1,2,1));
        assert(!deskCanSubmit(i,i,2,0,2));
        assert(!deskCanSubmit(i,i,2,1,-1));
    }
    // Three modes, each allowing HK manual recovery plus four confirmed cases.
    assert(granted==15);
    printf("PASS %u route and %u test/target/voice combinations (%u allowed)\n",paths,submissions,granted);
    return 0;
}
