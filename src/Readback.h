#pragma once
// A failed re-read never clears a pending request. UI and the core agree on
// the target, the need for the same line and when a fresh read is required.
enum { CHECK_NONE, CHECK_LOCKED, CHECK_MATCHED, CHECK_WAITING };
static inline int deskReadback(long pending,int carrier,int sameLine){
    if(!pending)return CHECK_NONE;
    if((pending!=1&&pending!=2)||(carrier!=1&&carrier!=2)||!sameLine)return CHECK_LOCKED;
    return pending==carrier?CHECK_MATCHED:CHECK_WAITING;
}
static inline int deskSecondsLeft(double last,double current){
    if(last<=0||current-last>=180)return 0;
    if(!(current>=last))return 180;
    double d=180-(current-last);
    int rounded=(int)d;
    return rounded+(d>rounded);
}
static inline int deskCanFinish(long pending,int carrier,int sameLine,int fresh,double last,double current){
    return fresh&&deskReadback(pending,carrier,sameLine)==CHECK_WAITING&&last>0&&deskSecondsLeft(last,current)==0;
}

// Same-session readback requires both the slot and selector to agree.
// The caller separately checks the authenticated selector, the persisted
// target and the live foreground generation after resource cleanup.
static inline int deskCanConfirmHere(int target,int actual,int slotOK,int keyOK,int stillActive){
    return stillActive && slotOK && deskReadback(target,actual,keyOK)==CHECK_MATCHED;
}
