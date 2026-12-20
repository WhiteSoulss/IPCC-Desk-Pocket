// No networking or phone access. Tests the same code called by Area.m.
#include <assert.h>
#include <stdio.h>
typedef struct {double latitude,longitude;} Coordinate;
#include "src/Zone.h"
int main(void){
    const Coordinate test[]={{22.517,114.064},{22.520,114.074},{22.531,114.113},{22.503,113.942},{22.304,114.165},{22.554,114.153},{22.549,114.223}};
    for (int i=0;i<7;i++)assert(!eligibleFix(test[i],10));
    Coordinate a={22.541,114.054}, b={22.382,114.188};
    assert(eligibleFix(a,25));assert(eligibleFix(b,45));
    assert(!eligibleFix(a,81));assert(!eligibleFix(a,-1));assert(!eligibleFix((Coordinate){23.13,113.26},5));
    assert(!stableFixes(3,10,20,30));assert(!stableFixes(34,10,20,30));assert(!stableFixes(10,950,25,25));
    assert(stableFixes(8,100,35,15));
    for (int i=0;i<=3;i++)for(int j=0;j<=3;j++){
        assert(!verifiedArea(i,j,0));
        assert(verifiedArea(i,j,1)==(i==j && (i==1||i==2)?i:0));
    }
    puts("48 area checks passed. Mock coordinates only. System location and geocoder untested.");
}
