#pragma once
// Only the three explicit origins below may dispatch a request. A normal
// refresh, waiting record from an earlier launch or diagnostic is never one.
enum { APN_STATUS=0, APN_MANUAL=1, APN_CONFIRMED=2 };
enum { DESK_APN_CHECK=-3, DESK_APN_AFTER=-4, DESK_APN_HK=-11, DESK_APN_CN=-12, DESK_RESTORE_HK=-13 };
// Segment indices. Absent defaults map to resident; no implicit writes.
enum { APN_RESIDENT=0, APN_FOLLOW=1, APN_OFF=2 };
enum { APN_SKIP=-1, APN_INSPECT=0, APN_REMOVE=1, APN_INSTALL=2 };
static inline int apnAfterAction(int policy,int carrier,int sameLine,int restore){
    if(carrier!=1&&carrier!=2)return APN_SKIP;
    if(policy!=APN_RESIDENT&&policy!=APN_FOLLOW)return APN_SKIP;
    if(restore)return carrier==1?APN_REMOVE:APN_SKIP;
    if(policy==APN_RESIDENT)return APN_INSPECT;
    return sameLine?carrier:APN_SKIP;
}
// Status values are independent from the IPCC result and from the Rust ABI.
enum { APN_UNKNOWN=0,APN_ABSENT,APN_PRESENT,APN_WAITING,APN_FAILED,APN_OTHER,APN_CONFLICT };
static inline int apnStatusFor(int code,int waiting){
    switch(code){
        case 1:return waiting?APN_WAITING:APN_ABSENT;
        case 2:case 8:return APN_PRESENT;
        case 3:case 10:return APN_WAITING;
        case 4:return APN_ABSENT;
        case 5:return APN_CONFLICT;
        case 6:return APN_OTHER;
        default:return APN_FAILED;
    }
}
static inline int apnIsManual(int op){return op==DESK_APN_HK||op==DESK_APN_CN;}
static inline int apnPermitted(int origin,int actual,int wanted,int identityMatch,
                                int current,int pending,int consent,double age){
    if(!current||pending||!identityMatch||(actual!=1&&actual!=2))return 0;
    if(origin==APN_STATUS)return wanted==0;
    if(actual!=wanted||!consent||!(age>=0 && age<120))return 0;
    return origin==APN_MANUAL||origin==APN_CONFIRMED;
}
static inline int apnWaiting(double submitted,double current){
    // iOS may still be displaying a previous installation request.
    return submitted>0 && (!(current>=submitted) || current-submitted<480);
}
