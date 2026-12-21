#pragma once
#include "Desk.h"
#include "APNPolicy.h"
static inline NSString *apnBinding(IPCCDeskReadStatus *s){
    if(s.finger.length!=64||!s.line.length||s.profile<=0)return nil;
    return fmt(@"%@/%@/%d",s.finger,s.line,s.profile);
}
static inline int apnPolicy(void){
    I v=[defs integerForKey:@"apn.policy17"];
    return v==APN_RESIDENT||v==APN_FOLLOW?(int)v:APN_OFF;
}
static inline BOOL apnFollows(IPCCDeskReadStatus *s){
    return apnPolicy()==APN_FOLLOW&&eq(apnBinding(s),[defs stringForKey:@"apn.line"]);
}
static inline void apnDisarm(void){
    [defs removeObjectForKey:@"apn.armed"];
    [defs removeObjectForKey:@"apn.restore"];
    [defs removeObjectForKey:@"apn.armedPolicy"];
}
static inline void apnMessage(NSString *text){
    [defs removeObjectForKey:@"apn.statusLine"];
    [defs removeObjectForKey:@"apn.status"];
    [defs setObject:text forKey:@"apn.message"];
}
static inline void apnResult(IPCCDeskReadStatus *s,int status,NSString *text){
    apnMessage(text);
    NSString *binding=apnBinding(s);
    if(binding)[defs setObject:binding forKey:@"apn.statusLine"];
    [defs setInteger:s.carrier forKey:@"apn.statusCarrier"];
    [defs setDouble:now() forKey:@"apn.checked"];
    [defs setInteger:status forKey:@"apn.status"];
}
static inline BOOL apnCurrent(IPCCDeskReadStatus *s,double stamp){
    double age=stamp-[defs doubleForKey:@"apn.checked"];
    return age>=0&&age<120&&s.carrier==[defs integerForKey:@"apn.statusCarrier"]&&
        eq(apnBinding(s),[defs stringForKey:@"apn.statusLine"]);
}
static inline void apnChoose(int policy,IPCCDeskReadStatus *s){
    apnDisarm();
    [defs removeObjectForKey:@"apn.line"];
    [defs removeObjectForKey:@"apn.message"];
    [defs removeObjectForKey:@"apn.status"];
    [defs removeObjectForKey:@"apn.statusLine"];
    if(policy==APN_FOLLOW&&apnBinding(s)){
        [defs setObject:apnBinding(s) forKey:@"apn.line"];
    }else if(policy!=APN_RESIDENT)policy=APN_OFF;
    [defs setInteger:policy forKey:@"apn.policy17"];
}
static inline void apnDisable(void){
    // A lost pairing invalidates follow consent. Resident is always read-only.
    apnChoose(apnPolicy()==APN_RESIDENT?APN_RESIDENT:APN_OFF,nil);
}
static inline void apnCancel(void){
    if([defs stringForKey:@"apn.armed"])
        apnMessage([defs integerForKey:@"apn.restore"]?
            @"恢复尚未完成。先重新读取香港配置，再确认恢复 APN。":
            @"APN 未处理。请核对 IPCC 后检查状态。");
    apnDisarm();
}
static inline void apnInitialize(void){
    // Never inherit a legacy permission to remove a profile. Preserve the
    // previous install receipt, prompt cooldown and pending IPCC journal.
    if(![defs integerForKey:@"apn.initialized17"]){
        apnChoose(APN_RESIDENT,nil);
        [defs setInteger:1 forKey:@"apn.initialized17"];
    }else apnCancel();
}
static inline void apnArm(IPCCDeskReadStatus *s,int target,int mode,BOOL restore){
    apnDisarm();
    int policy=apnPolicy();
    if(!apnBinding(s)||apnAfterAction(policy,target,apnFollows(s),restore)==APN_SKIP)return;
    [defs setObject:apnBinding(s) forKey:@"apn.armed"];
    [defs setInteger:policy forKey:@"apn.armedPolicy"];
    [defs setInteger:restore forKey:@"apn.restore"];
    [defs setInteger:target forKey:@"apn.target"];
    [defs setInteger:mode forKey:@"apn.mode"];
    [defs setInteger:deskCurrentRoute() forKey:@"apn.route"];
    apnMessage(@"等待核对 IPCC，尚未操作 APN。");
}
static inline int apnArmedAction(IPCCDeskReadStatus *s){
    return apnAfterAction(apnPolicy(),s.carrier,apnFollows(s),[defs integerForKey:@"apn.restore"]!=0);
}
static inline BOOL apnArmed(IPCCDeskReadStatus *s,int mode){
    return apnPolicy()==[defs integerForKey:@"apn.armedPolicy"]&&
           eq(apnBinding(s),[defs stringForKey:@"apn.armed"])&&
           s.carrier==[defs integerForKey:@"apn.target"]&&mode==[defs integerForKey:@"apn.mode"]&&
           deskCurrentRoute()==[defs integerForKey:@"apn.route"]&&apnArmedAction(s)!=APN_SKIP;
}

extern void deskSyncAPN(void *ld,void *pair,void *adapter,void *handshake,
                        IPCCDeskReadStatus *s,int mode,int origin,int wanted,
                        BOOL(^active)(void),BOOL(^refresh)(void));
