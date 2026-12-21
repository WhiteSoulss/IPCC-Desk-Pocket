#include "APN.h"
#include "Services.h"

// The Rust side accepts no external plist, profile ID, path or network address.
// A local install always uses the interactive InstallProfile request.
extern int pocket_apn_run(Handle,Handle,Handle,int,int,int,int(*)(void*,int),void*);
static int guardCallback(void *ctx,int action){
    BOOL (^guard)(int)=(__bridge BOOL(^)(int))ctx;
    return guard(action);
}
static BOOL succeeded(Failure failure){
    if(!failure)return YES;
    idevice_error_free(failure);
    return NO;
}
static Handle classicService(Handle ld,Handle pair,BOOL(^active)(void)){
    if(!ld||!pair||!active())return NULL;
    unsigned short port=0;
    _Bool tls=0;
    if(!succeeded(lockdownd_start_service(ld,"com.apple.mobile.MCInstall",&port,&tls))
        ||!port||port==62078||!active())return NULL;
    _Alignas(16) Endpoint addr=peer;
    addr.port[0]=(unsigned char)(port>>8);
    addr.port[1]=(unsigned char)port;
    Handle dev=NULL;
    if(!succeeded(idevice_new_tcp_socket(&addr,sizeof(addr),"IPCC Desk",&dev))||!dev||
       !active()||(tls&&!succeeded(idevice_start_session(dev,pair,0)))){
        if(dev)idevice_free(dev);
        return NULL;
    }
    return dev;
}
static NSString *summary(int code,int target,int current,BOOL waiting){
    switch(code){
        case 1:
            if(waiting)return current==1?@"请取消设置中未完成的 cmhk 安装，已安装的描述文件不受影响。":
                @"请核对设置里的安装提示，完成后点「检查状态」。";
            if(current==1)return @"未发现本版 APN。香港包可先测试通话和流动数据。";
            return @"未安装本版 APN。请选中 CMHK 数据线路，再点「安装 cmhk」。";
        case 2:
            if(apnPolicy()==APN_RESIDENT)return @"已找到 cmhk，换包后继续保留。请用 CMHK 测试上网。";
            return current==1?@"香港包仍有本版 APN。确认后可点「恢复香港原厂配置」。":
                @"已核对本版 cmhk 描述文件。请用 CMHK 测试上网。";
        case 3:return @"已请求安装，请在 iOS 设置中确认，再点「检查状态」。仅当数据线路是 CMHK 时安装。";
        case 4:return @"已核对本版 APN 已移除。请测试香港配置下的通话及上网。";
        case 5:return @"同名描述文件不匹配或列表有冲突，未改动。请在设置中核对。";
        case 6:return @"原有 CMHK APN (cmhk) 仍在，已保留。未安装或移除其他描述文件。";
        case 7:return @"未确认 APN 操作结果。请到设置查看描述文件，再检查状态。不要重复提交。";
        case 8:return @"未找到对应线路的安装记录，已保留现有描述文件。请在设置中核对。";
        case 9:return @"线路、前台或连接已变化。未提交 APN，请重新读取。";
        case 10:return @"刚请求过安装，未重复发送。请查看设置，若已取消，8 分钟后可再试。";
        default:return target?@"无法访问描述文件服务。请检查状态或使用随附的手动方案，无需再换包。":@"未能核对 APN。请查看「设置 → 通用 → VPN 与设备管理」。";
    }
}
static void deskAPN(Handle ld,Handle pair,Handle adapter,Handle handshake,
             IPCCDeskReadStatus *s,int origin,int target,
             BOOL(^check)(void),BOOL(^verifyLine)(void)){
    NSString *binding=apnBinding(s);
    int policy=apnPolicy();
    if(policy==APN_OFF)return;
    if(!binding||!check()||((origin==APN_STATUS)!=(target==0))||
       (target&&target!=s.carrier)||
       (origin==APN_CONFIRMED&&target!=apnArmedAction(s))){
        apnResult(s,APN_FAILED,summary(9,target,s.carrier,NO));return;
    }
    BOOL owned=eq(binding,[defs stringForKey:@"apn.owner"]);
    BOOL waiting=apnWaiting([defs doubleForKey:@"apn.prompt"],now());
    BOOL (^ __attribute__((objc_precise_lifetime)) guard)(int)=^BOOL(int action){
        if(policy!=apnPolicy()||!check()||[defs integerForKey:@"pending"]||(action&&action!=target))return NO;
        if(action&&origin==APN_CONFIRMED&&action!=apnArmedAction(s))return NO;
        if(action==1&&!owned)return NO;
        if(action==2){
            // Record the request time even if iOS suspends this app for Settings.
            [defs setDouble:now() forKey:@"apn.prompt"];
            apnResult(s,APN_WAITING,@"正在请求安装。请到设置确认后检查状态。");
            if(![defs synchronize])return NO;
        }
        return check();
    };
    Handle dev=NULL;
    int code=0;
    @try{
        if(!adapter)dev=classicService(ld,pair,check);
        if((dev||(adapter&&handshake))&&check()){
            // Re-read the line after opening the connection, before inventory.
            if(!verifyLine()||!check())code=9;
            else code=pocket_apn_run(dev,adapter,handshake,target,owned,waiting,
                                     guardCallback,(__bridge void*)guard);
        }
    }@finally{if(dev)idevice_free(dev);}
    if(code==3&&target==2){
        // Only an acknowledged request is eligible for later automatic removal.
        // The service must independently match its exact installed metadata.
        [defs setObject:binding forKey:@"apn.owner"];
    }else if(code==4||code==2){
        [defs removeObjectForKey:@"apn.prompt"];
        if(code==4)[defs removeObjectForKey:@"apn.owner"];
    }else if(code==1&&!waiting&&owned){
        [defs removeObjectForKey:@"apn.owner"];
    }
    apnResult(s,apnStatusFor(code,waiting),summary(code,target,s.carrier,waiting));
    [defs synchronize];
}

// APN has its own outcome. A failure here must never make a verified
// carrier bundle look pending, or cause another IPCC submission.
void deskSyncAPN(Handle ld,Handle pair,Handle adapter,Handle handshake,IPCCDeskReadStatus *s,
                 int mode,int origin,int wanted,BOOL(^active)(void),BOOL(^refresh)(void)){
    int policy=apnPolicy();
    BOOL after=origin==APN_CONFIRMED;
    if(after&&(!apnArmed(s,mode)||wanted!=s.carrier)){apnCancel();return;}
    if(policy==APN_OFF)return;
    // A normal resident switch can only request an inventory, even if the
    // IPCC was applied automatically. Restore has its own explicit receipt.
    if(after&&apnArmedAction(s)==APN_INSPECT){origin=APN_STATUS;wanted=APN_INSPECT;}
    NSString *binding=apnBinding(s);
    double stamp=after?[defs doubleForKey:@"lastTry"]:now();
    int route=deskCurrentRoute();
    BOOL (^check)(void)=^BOOL{
        return apnPermitted(origin,s.carrier,wanted,binding!=nil,
            active()&&route==deskCurrentRoute()&&policy==apnPolicy()&&(!after||apnArmed(s,mode)),
            [defs integerForKey:@"pending"]!=0,
            origin==APN_MANUAL||apnArmed(s,mode),now()-stamp);
    };
    @try{
        deskAPN(ld,pair,adapter,handshake,s,origin,wanted,check,refresh);
    }@catch(...){
        apnResult(s,APN_FAILED,@"APN 结果未确认，请到设置核对。不要重复换包。");
    }@finally{
        apnDisarm();
        if(after)s.note=fmt(@"已读回目标 IPCC。%@",[defs stringForKey:@"apn.message"]);
    }
}
