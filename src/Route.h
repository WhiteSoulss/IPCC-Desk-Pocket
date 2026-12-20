#pragma once
// All transport choices are local. A recognised interface also has to be the actual route.
static inline int deskAddress(unsigned char b0,unsigned char b1,unsigned char b2,unsigned char b3) {
    return b0==10 && b1==7 && b2==0 && (b3==2||b3==10) ? b3 : 0;
}
static inline int deskRoute(int wifi,int legacy,int wg,int primary) {
    // Missing interface inventory is different from a successful scan with no en0.
    if(wifi<0)return -1;
    if(legacy&&wg)return -3;
    if(!legacy&&!wg)return -2;
    if(legacy){
        if(!wifi)return primary&&primary!=2?-3:-1;
        return primary==2?2:-3;
    }
    if(primary!=10)return -3;
    // 110 and 10 use the same local tunnel. Never carry a test across a change
    // in Wi-Fi availability. 110 makes no claim about cellular service or RAT.
    return wifi?10:110;
}
static inline int deskUsesWG(int mode){
    return mode==10||mode==110;
}
static inline int deskKnownRoute(int mode){
    return mode==2||deskUsesWG(mode);
}
// The caller supplies a fresh test of the same line and transport, including
// a successful file-service probe in mode 110. Voice confirmation is explicit.
static inline int deskCanSubmit(int mode,int testedMode,int target,int automatic,int voiceConfirmed){
    if(!deskKnownRoute(mode)||mode!=testedMode)return 0;
    if(target!=1&&target!=2)return 0;
    if((automatic!=0&&automatic!=1)||(voiceConfirmed!=0&&voiceConfirmed!=1))return 0;
    return voiceConfirmed||(target==1&&!automatic);
}
