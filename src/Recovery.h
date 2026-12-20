#pragma once
// Two-byte stamp: zero is clean, anything malformed disables automatic work.
static inline int pocketPack(int step,unsigned char out[2]){
    if(!out||step<0||step>99)return 0;
    out[0]=(unsigned char)step;out[1]=(unsigned char)(step^0x5a);
    return 1;
}
static inline int pocketUnpack(const unsigned char *p,unsigned long size){
    return p&&size==2&&p[0]<=99&&(p[0]^p[1])==0x5a?p[0]:99;
}
static inline int pocketResetAutomation(int step,int reviewed){
    return !!step||!reviewed;
}
static inline int pocketCurrent(unsigned long epoch,unsigned long start,double elapsed){
    return epoch==start&&elapsed>=0&&elapsed<65;
}

// Bind an explicit foreground opt-in to the selected, verified transport.
// 1 is the original classic record, 2 the composite RP and 3 a separate RP.
// A secondary classic record is always manual.
static inline int pocketRouteID(int rp,int external,int alternate){
    return alternate?0:rp?(external?3:2):1;
}
static inline int pocketApproved(long approved,int route,int hasLine){
    return hasLine && route>=1 && route<=3 && approved==route;
}
