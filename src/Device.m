#include "APN.h"
#include "Intake.h"
#include "Ffi.h"
#include "Session.h"
#include "PairedRP.h"
#include "Readback.h"
#include "Recovery.h"
#include "Stage.h"
#include "Services.h"
#include "Pulse.h"
#include "Profiles.h"
#include "Carrier.h"
@implementation IPCCDeskReadStatus
@end
// Only the selected device's pairing record. Protected by this signed app's
// keychain access group and the local device passcode, never sent to a server.
extern NSString *const kSecClass,*const kSecClassGenericPassword,*const kSecAttrService,*const kSecAttrAccount;
extern NSString *const kSecValueData,*const kSecReturnData,*const kSecAttrAccessible,*const kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
extern int SecItemAdd(const void*,void**), SecItemCopyMatching(const void*,void**), SecItemDelete(const void*);
#define BASEITEM kSecClass:kSecClassGenericPassword,kSecAttrService:@"net.ipccdesk.pocket.hk",kSecAttrAccount:@"personal-local"
static NSData *readKey(void){
    NSDictionary *q=@{BASEITEM,kSecReturnData:@YES}; void *p=NULL;
    if(SecItemCopyMatching((__bridge const void*)q,&p)!=0||!p) return nil;
    return (__bridge_transfer NSData*)p;
}
BOOL keyExists(void){return readKey().length>0;}
BOOL deskDuplicate(NSData *d){return d && [readKey() isEqual:d];}
NSData *deskPrimaryRecord(void){return readKey();}
static id parse(NSData *d){return d?[NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL]:nil;}
// Only parse a local property list here. A paired session starts at the user's subsequent Read.
static BOOL textField(id v){return [v isKindOfClass:[NSString class]] && [(NSString*)v length]>0;}
static BOOL bytesField(id v){return [v isKindOfClass:[NSData class]] && [(NSData*)v length]>0;}
int savePair(NSData *d){
    if(!d || d.length<512 || d.length>131072) return 10;
    NSDictionary *p=parse(d);
    if(![p isKindOfClass:[NSDictionary class]])return 10;
    if(!textField(p[@"HostID"])||!textField(p[@"SystemBUID"])||
       !bytesField(p[@"HostCertificate"])||!bytesField(p[@"HostPrivateKey"]))return 11;
    // Validate before asking Keychain to add a primary record. An unreadable
    // item or a concurrent insert must never turn this into an overwrite.
    int guard=deskPairGuard(d);
    if(guard)return guard==1?41:guard==2?42:43;
    NSDictionary *item=@{BASEITEM,kSecValueData:d,kSecAttrAccessible:kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
    int rc=SecItemAdd((__bridge const void*)item,NULL);
    if(rc)return rc==-25299?13:rc;
    return [readKey() isEqual:d] ? 0 : 12;
}
BOOL forgetPair(void){
    NSDictionary *q=@{BASEITEM};
    int rc=SecItemDelete((__bridge const void*)q); return rc==0||rc==-25300;
}
typedef struct Ifs {struct Ifs*next;const char*name;unsigned int flags;Endpoint*address;void *mask,*dest,*data;} Ifs;
extern int getifaddrs(Ifs**);
extern void freeifaddrs(Ifs*);
extern int socket(int,int,int),connect(int,const void*,unsigned int),getsockname(int,void*,unsigned int*),close(int);
#include "Route.h"
static int tunnelAddr(Endpoint a){
    if(a.family!=2 || a.len!=16)return 0;
    return deskAddress(a.addr[0],a.addr[1],a.addr[2],a.addr[3]);
}
int localPath(void){
    Ifs *list=NULL;if(getifaddrs(&list)!=0)return -1;
    int legacy=0,wg=0; BOOL wifi=NO;
    for(Ifs *i=list;i;i=i->next){
        if(!i->address||!i->name||!(i->flags&1)||i->address->family!=2||i->address->len!=16)continue;
        if(!strncmp(i->name,"utun",4)){
            int tag=tunnelAddr(*i->address);
            if(tag==2)legacy++;
            if(tag==10)wg++;
        }else if(!strcmp(i->name,"en0"))wifi=YES;
    }
    freeifaddrs(list);
    if(legacy+wg>1)return -3;
    if(!legacy&&!wg)return deskRoute(wifi,legacy,wg,0);
    int fd=socket(2,2,0);if(fd<0)return -3;
    Endpoint local={0};unsigned int size=sizeof(local);int out=0;
    if(!connect(fd,&peer,sizeof(peer))&&!getsockname(fd,&local,&size)&&size==16)out=tunnelAddr(local);
    close(fd);return deskRoute(wifi,legacy,wg,out);
}
BOOL localTunnel(void){return localPath()>0;}
NSString *pathDescription(int mode){
    switch(mode){
        case 2:return @"已检测到 LocalDevVPN 路由";
        case 10:return @"Wi-Fi · WireGuard 路由，读取时核验本机回环";
        case 110:return @"未检测到 Wi-Fi IPv4 · Pocket03 测试";
        case -1:return @"W01  请打开 Pocket03，或连接 Wi-Fi 后使用原隧道。";
        case -2:return @"W02  请在 WireGuard 里打开 Pocket03 隧道。";
        default:return @"W03  路由未匹配。请检查是否有其他 VPN 正在运行。";
    }
}
static NSString *digest(NSData *data){
    if(!data||!data.length||data.length>262144)return nil;
    unsigned char bytes[32];char s[65];CC_SHA256(data.bytes,(unsigned int)data.length,bytes);
    static const char hex[]="0123456789abcdef";
    for(int i=0;i<32;i++){s[i*2]=hex[bytes[i]>>4];s[i*2+1]=hex[bytes[i]&15];}
    s[64]=0;return [NSString stringWithUTF8String:s];
}
static NSDictionary *files(int target,int profile){
    const PocketProfile *p=pocketProfile(profile);
    if(!p||(target!=1&&target!=2))return nil;
    NSString *stem=[NSString stringWithUTF8String:target==1?p->hkStem:p->cnStem];
    NSString *archive=[[NSBundle mainBundle] pathForResource:stem ofType:@"ipcc"];
    if(!archive||!eq(digest([NSData dataWithContentsOfFile:archive]),[NSString stringWithUTF8String:target==1?p->hkSHA:p->cnSHA]))return nil;
    NSString *file=[[NSBundle mainBundle] pathForResource:stem ofType:@"dat"];
    NSData *data=file?[NSData dataWithContentsOfFile:file]:nil;
    if(!eq(digest(data),[NSString stringWithUTF8String:target==1?p->hkCache:p->cnCache]))return nil;
    NSDictionary *d=parse(data);
    int count=target==1?p->hkCount:p->cnCount;
    if(![d isKindOfClass:[NSDictionary class]]||count<=0||count>9||d.count!=(U)count)return nil;
    return d;
}
BOOL deskPackagesReady(void){
    @try{
        for(int i=1;i<=POCKET_PROFILE_COUNT;i++){
            @autoreleasepool{if(!files(1,i)||!files(2,i))return NO;}
        }
        return YES;
    }@catch(...){return NO;}
}
static void recordStep(int code){(void)deskMark(code);}
static NSString *identity(Handle l,IPCCDeskReadStatus *s){
    PocketLine line={0};
    int rc=pocketCarrier(l,&line,recordStep);
    if(rc){
        switch(rc){
            case READ_MODEL:s.note=@"C01  设备、主板或系统构建不匹配。请核对 18 Pro、Pro Max 或 Duo 的构建号。";break;
            case READ_RESPONSE:s.note=@"C02  手机服务未返回运营商列表，已停止。";break;
            case READ_COUNT:s.note=@"C03  运营商列表为空或格式不支持。";break;
            case READ_ROW:s.note=@"C04  线路记录格式不支持。";break;
            case READ_LINE:s.note=@"C05  未能唯一识别 CMHK 454-12。";break;
            case READ_SLOT:s.note=@"C06  无法唯一核对卡槽。";break;
            case READ_BUNDLE:s.note=@"C07  运营商配置包名称或版本不在支持范围。";break;
            case READ_FIELDS:s.note=@"C08  线路信息不完整，已停止。请保留原 eSIM。";break;
            default:s.note=@"C09  线路信息冲突，已停止。";break;
        }
        return nil;
    }
    deskMark(28);
    NSString *finger=digest([NSData dataWithBytes:line.selector length:strlen(line.selector)]);
    NSString *sel=[NSString stringWithUTF8String:line.selector];
    if(!sel||finger.length!=64){s.note=@"C10  无法完成线路核对。";return nil;}
    deskMark(29);
    s.profile=line.profile;
    if(!pocketProfile(s.profile)){s.note=@"C01  无法匹配机型和系统。";return nil;}
    s.line=line.slot==2?@"SIM 2 · 454-12":@"SIM 1 · 454-12";
    s.finger=finger;s.carrier=line.carrier;s.note=@"已读回当前配置。";
    return sel;
}
int deskCurrentRoute(void){
    BOOL rp=[defs boolForKey:@"useRP"];
    return pocketRouteID(rp,rp&&deskRPExternal(),[defs boolForKey:@"useAlternate"]);
}
BOOL deskApprovedRoute(void){
    return [defs boolForKey:@"callsApproved14"]&&deskKnownRoute((int)[defs integerForKey:@"network14"])&&
           pocketApproved([defs integerForKey:@"approvedRoute"],deskCurrentRoute(),
                          [defs stringForKey:@"approved"].length==64);
}
static int keepProbing(void *context);
static NSString *stageMessage(StageError e){
    NSString *where=@"暂存";
    switch(e.step){
        case 32:where=@"包或线路格式";break;
        case 33:where=@"公共暂存目录";break;
        case 34:where=@"应用暂存目录";break;
        case 35:where=@"新建 IPCC 目录";break;
        case 36:where=@"新建 Payload";break;
        case 37:where=@"新建线路目录";break;
        case 38:where=@"新建签名目录";break;
        case 40:where=@"打开文件";break;
        case 41:where=@"分块写入";break;
        case 42:where=@"关闭写入";break;
        case 43:where=@"重开文件";break;
        case 44:where=@"读取副本";break;
        case 45:where=@"副本内容不符";break;
        case 46:where=@"关闭读取";break;
        case 47:where=@"核对文件大小和类型";break;
        case 49:where=@"前台、网络或时限变化";break;
        case 52:where=@"准备安装参数";break;
        case 53:where=@"复核设备或线路";break;
        case 50:where=@"请求文件服务";break;
        case 51:where=@"请求安装服务";break;
        case 54:where=@"连接文件端口";break;
        case 55:where=@"文件服务 TLS";break;
        case 56:where=@"创建文件客户端";break;
        case 57:where=@"AFC 未应答";break;
        case 86:where=@"RP 文件服务";break;
        case 87:where=@"RP 安装服务";break;
        case 58:where=@"连接安装端口";break;
        case 59:where=@"安装服务 TLS";break;
        case 60:where=@"创建安装客户端";break;
        case 61:where=@"创建公共暂存目录";break;
        case 62:where=@"复核公共暂存目录";break;
        case 63:where=@"创建应用暂存目录";break;
        case 64:where=@"复核应用暂存目录";break;
        case 65:where=@"请求心跳服务";break;
        case 66:where=@"连接心跳端口";break;
        case 67:where=@"心跳服务 TLS";break;
        case 68:where=@"建立心跳客户端";break;
        case 69:where=@"等待首次心跳";break;
        case 70:where=@"回复首次心跳";break;
        case 71:where=@"启动心跳线程";break;
        case 72:where=@"等待后续心跳";break;
        case 73:where=@"回复后续心跳";break;
        case 74:where=@"心跳间隔异常";break;
    }
    NSString *reason=@"";
    if(e.code==1)switch(e.io){
        case 1:reason=@"连接提前结束";break;
        case 2:reason=@"连接被重置";break;
        case 3:reason=@"连接已断开";break;
        case 4:reason=@"连接超时";break;
        case 5:reason=@"连接被拒绝";break;
        case 6:reason=@"尚未连接";break;
        case 7:reason=@"连接权限被拒绝";break;
        case 8:reason=@"响应格式异常";break;
        case 9:case 12:reason=@"网络不可达";break;
        case 10:reason=@"连接中止";break;
        case 11:reason=@"地址不可用";break;
        case 13:reason=@"连接忙";break;
        case 14:reason=@"连接未写入";break;
        default:reason=@"连接读写失败";break;
    }
    if(e.code==100&&e.sub==1)reason=@"设备进入休眠";
    if(e.code==100&&e.sub==2)reason=@"心跳超时";
    if(e.code==109)reason=@"连接超时";
    if(e.code==106)switch(e.sub){
        case 8:reason=@"路径不存在";break;
        case 10:reason=@"访问被拒绝";break;
        case 11:reason=@"连接中断";break;
        case 12:reason=@"连接超时";break;
        case 16:reason=@"目录已存在";break;
        case 18:reason=@"空间不足";break;
        case 20:reason=@"读写错误";break;
        case 30:reason=@"属性不完整";break;
    }
    NSString *index=e.index?fmt(@" #%d",e.index):@"";
    NSString *num=(e.code||e.sub)?fmt(@" · %d/%d",e.code,e.sub):@"";
    if(e.code==1)num=[num stringByAppendingString:fmt(@" E%02d",e.io)];
    return fmt(@"S%02d%@%@ · %@\n%@未提交，自动切换已停。",e.step,index,num,where,
               reason.length?[reason stringByAppendingString:@"，"]:@"");
}
// Accessed only from the caller thread. The pulse thread sees no Objective-C state.
typedef struct { void *foreground; PocketPulse *pulse; } SessionGuard;
static int sessionLive(void *ctx){
    SessionGuard *g=ctx;
    return g&&g->foreground&&!pocketPulseError(g->pulse).step&&keepProbing(g->foreground);
}
// Standalone diagnostic. No directory creation, installer, staging or automatic retry.
static void probeFiles(Handle l,Handle pair,IPCCDeskReadStatus *s,int mode,BOOL(^active)(void),DeskRP *rp){
    Handle a=NULL;
    SessionGuard guard={0};
    @try{
        BOOL (^ __attribute__((objc_precise_lifetime)) stillHere)(void)=^BOOL{return active()&&localPath()==mode;};
        guard.foreground=(__bridge void *)stillHere;
        PairedSession session={l,pair,sessionLive,&guard,recordStep};
        int missing=0;
        StageError e={0};
        if(rp)e=deskRPFiles(rp,&a,sessionLive,&guard,recordStep);
        else {
            e=pocketPulseStart(&session,&guard.pulse);
            if(!e.step)e=pocketFileService(&session,&a);
        }
        if(!e.step)e=pocketCheckFolder(&session,a,&missing);
        StageError lost=pocketPulseError(guard.pulse);
        if(lost.step)e=lost;
        if(!e.step&&!stillHere())e=(StageError){.step=49};
        if(e.step){s.note=stageMessage(e);s.finger=nil;return;}
        if(rp){
            s.note=missing?@"RP 文件服务已应答。暂存目录尚未创建。未写入。":
                           @"RP 文件服务正常，暂存目录可读。未写入。";
            return;
        }
        s.note=missing?@"心跳和 AFC 已应答，暂存目录尚未创建。未写入。":
                       @"心跳和 AFC 只读通过 · 暂存目录可读。未写入。";
    }@finally{
        if(a)afc_client_free(a);
        pocketPulseEnd(&guard.pulse);
    }
}
extern int usleep(unsigned int);
static void transfer(Handle pair,Handle l,IPCCDeskReadStatus *s,NSString *sel,int target,int mode,int checkedMode,BOOL automatic,BOOL voiceConfirmed,BOOL(^active)(void),DeskRP *rp,BOOL restore){
    if(!deskCanSubmit(mode,checkedMode,target,automatic,voiceConfirmed)||!active()||localPath()!=mode){
        s.finger=nil;s.note=@"W09  网络或授权发生变化，已停止。";return;
    }
    Handle a=NULL,client=NULL,opts=NULL;
    StageRun job={0};
    SessionGuard guard={0};
    @try {
        deskMark(32);
        NSDictionary * __attribute__((objc_precise_lifetime)) data=files(target,s.profile);
        if(!data||!files(3-target,s.profile)){s.note=@"S32 · 内置 IPCC 或缓存核验失败，未提交。";return;}
        NSArray * __attribute__((objc_precise_lifetime)) keys=[data allKeys];
        const PocketProfile *p=pocketProfile(s.profile);
        if(!p||keys.count>9||keys.count!=(U)(target==1?p->hkCount:p->cnCount)){s.note=stageMessage((StageError){32});return;}
        StageItem items[9]={0};
        for(U i=0;i<keys.count;i++){
            NSString *k=keys[i]; NSData *v=data[k];
            if(![k isKindOfClass:[NSString class]]||!bytesField(v)||!k.UTF8String){s.note=stageMessage((StageError){32});return;}
            StageItem item={k.UTF8String,v.bytes,v.length};
            U j=i;
            while(j&&strcmp(items[j-1].name,item.name)>0){items[j]=items[j-1];j--;}
            items[j]=item;
        }
        BOOL (^ __attribute__((objc_precise_lifetime)) stillHere)(void)=^BOOL{return active()&&localPath()==mode;};
        if(!stillHere()){s.note=stageMessage((StageError){49});return;}
        guard.foreground=(__bridge void *)stillHere;
        PairedSession session={l,pair,sessionLive,&guard,recordStep};
        StageError e={0};
        if(rp)e=deskRPFiles(rp,&a,sessionLive,&guard,recordStep);
        else {
            e=pocketPulseStart(&session,&guard.pulse);
            if(!e.step)e=pocketFileService(&session,&a);
        }
        if(e.step||!a){s.note=stageMessage(e.step?e:(StageError){50});return;}
        NSString *uuid=[[NSUUID UUID] UUIDString];
        if(!pocketStage(&job,a,uuid.UTF8String,sel.UTF8String,items,(int)keys.count,sessionLive,&guard,recordStep)){
            s.note=stageMessage(job.error);return;
        }
        if(!sessionLive(&guard)){s.note=stageMessage((StageError){49});return;}
        e=rp?deskRPInstaller(rp,&client,sessionLive,&guard,recordStep):pocketInstallService(&session,&client);
        if(e.step||!client){s.note=stageMessage(e.step?e:(StageError){51});return;}
        IPCCDeskReadStatus *again=[IPCCDeskReadStatus new];
        if(!eq(sel,identity(l,again))||again.profile!=s.profile||again.carrier!=s.carrier||!eq(s.line,again.line)||!eq(s.finger,again.finger)){
            s.note=stageMessage((StageError){53});s.carrier=0;return;
        }
        if(!sessionLive(&guard)){s.note=stageMessage((StageError){49});return;}
        deskMark(52);
        s.note=stageMessage((StageError){52});
        opts=plist_new_dict();if(!opts)return;
        Handle type=plist_new_string("CarrierBundle");if(!type)return;
        plist_dict_set_item(opts,"PackageType",type);
        double previous=[defs doubleForKey:@"lastTry"];
        apnArm(s,target,mode,restore);
        [defs setInteger:target forKey:@"pending"];
        [defs setDouble:now() forKey:@"lastTry"];
        [defs setObject:s.finger forKey:@"pendingLine"];
        [defs setInteger:s.profile forKey:@"pendingProfile"];
        [defs setBool:NO forKey:@"auto"];
        if(![defs synchronize]||!sessionLive(&guard)){
            [defs removeObjectForKey:@"pending"];[defs removeObjectForKey:@"pendingLine"];[defs removeObjectForKey:@"pendingProfile"];
            apnCancel();
            [defs setDouble:previous forKey:@"lastTry"];[defs setBool:NO forKey:@"resume"];
            [defs synchronize];s.note=@"切换已中止，未提交。请重新读取。";return;
        }
        deskMark(31);s.submitted=YES;
        e=stageError(installation_proxy_install(client,job.path,opts),31,0);
        s.note=e.step?fmt(@"I31 · %d/%d · 手机未确认安装。\n请读回核对，勿重复提交。",e.code,e.sub):
                       @"已核对暂存副本，安装服务已返回。请读回确认是否生效。";
        s.carrier=0;
        // Try a single read on this still-authenticated session. Do not
        // take an installer acknowledgement as evidence of an applied bundle.
        if(!e.step&&sessionLive(&guard)){
            deskMark(78);
            for(int i=0;i<8&&sessionLive(&guard);i++)(void)usleep(250000);
            IPCCDeskReadStatus *after=[IPCCDeskReadStatus new];
            if(sessionLive(&guard)&&eq(sel,identity(l,after))&&after.profile==s.profile&&
               deskCanConfirmHere(target,after.carrier,eq(s.line,after.line),
                                  eq(s.finger,after.finger),sessionLive(&guard))){
                s.carrier=target;
                s.note=target==1?@"已读回 CMHK，请检查通话和上网。":
                                  @"已读回内地移动，请检查通话和上网。";
            }
        }
    } @finally {
        StageError lost=pocketPulseError(guard.pulse);
        if(!s.submitted){
            if(lost.step)s.note=stageMessage(lost);
            s.finger=nil;
            [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
            [defs removeObjectForKey:@"approved"];
        }
        if(opts)plist_free(opts);
        if(client)installation_proxy_client_free(client);
        if(a){
            if(!pocketRemove(&job,a))s.note=[s.note stringByAppendingString:@" · S48 清理未确认"];
            afc_client_free(a);
        }
        if(s.submitted&&pocketPulseError(guard.pulse).step){
            s.carrier=0;
            [defs setBool:NO forKey:@"resume"];
            s.note=@"已提交后心跳中断。请读回核对，勿重复提交。";
        }
        pocketPulseEnd(&guard.pulse);
    }
}
// The probe only ever calls this while the block is alive on this thread.
typedef BOOL (^ForegroundGuard)(void);
static int keepProbing(void *context){
    ForegroundGuard guard=(__bridge ForegroundGuard)context;
    return guard();
}
// A separate route test, intentionally independent of Keychain, idevice and all installers.
static int checkNetwork(IPCCDeskReadStatus *s,ForegroundGuard active){
    deskMark(3);
    int mode=localPath();
    if(mode<1){s.note=pathDescription(mode);return 0;}
    if(!active()){s.note=@"应用已离开前台，请重新检查。";return 0;}
    if(!deskNetPrepare()){s.note=@"W08  网络初始化失败，本次已停止。";return 0;}
    if(deskUsesWG(mode)){
        deskMark(4);
        if(startLocalService()!=0){s.note=@"W04  本机端口未能启动，请关闭冲突的本机服务。";return 0;}
        deskMark(5);
        if(!deskCheckWG(keepProbing,(__bridge void *)active)){
            s.note=active()?@"W05  未收到回包。请重开 WireGuard 的 Pocket03 隧道，再检查一次。":@"检测已中止，请留在前台。";
            return 0;
        }
    }
    deskMark(6);
    if(!active()||mode!=localPath()){s.note=@"前台状态或网络已改变，本次停止。";return 0;}
    return mode;
}
IPCCDeskReadStatus *checkOnly(BOOL(^active)(void)){
    IPCCDeskReadStatus *s=[IPCCDeskReadStatus new];
    s.line=@"本机网络 · 仅检测";
    int mode=checkNetwork(s,active);
    if(mode==110)s.note=@"未检测到 Wi-Fi IPv4，Pocket03 本机回环通过。下一步点「读取本机配置」。";
    if(mode==10)s.note=@"WireGuard 回环通过。可以点「读取本机配置」，核对 CMHK 线路。";
    if(mode==2)s.note=@"已检测到 LocalDevVPN 路由。未测试 WireGuard，也未读取手机。";
    return s;
}
// Never surface the library's debug string. The numeric category is from
// idevice 0.1.68. A failed TLS negotiation is not proof of invalid pairing.
static void pauseBeforeRead(void){(void)usleep(800000);}
static NSString *loginHint(StageError e,int retried){
    if(e.step==49)return @"A49 · 网络、前台或时限变化。请留在前台重读。";
    NSString *why=@"会话未建立。请保留配对，只反馈首行编号。";
    if(e.step==80)why=@"未找到可解析的 Remote Pairing 记录。";
    else if(e.step==81){
        // Error categories only. Never show, retain or log the underlying error text.
        if(e.code==109||(e.code==1&&e.io==4))why=@"本机 RP 连接超时";
        else if(e.code==1&&e.io==5)why=@"本机 RP 连接被拒";
        else if(e.code==1&&e.io==7)why=@"本机 RP 访问被拒";
        else if(e.code==1&&(e.io==9||e.io==11||e.io==12))why=@"本机 RP 路由不可用";
        else if(e.code==1&&(e.io==2||e.io==10))why=@"本机 RP 连接中断";
        else why=@"本机 RP 未接通";
    }
    else if(e.step==82)why=@"本机 RP 服务未正常回应。未更改配对。";
    else if(e.step==83)why=@"未验证已有 RP 配对。保留文件，未改动 IPCC。";
    else if(e.step==84)why=@"RP 验证已通过，受信隧道未就绪。未写入。";
    else if(e.step==85)why=@"RP 隧道已建立，受信配置服务未能打开。";
    else if(e.step==9||e.step==12)why=@"无法解析本机配对。请保留原件。";
    else if(e.step==10)why=@"无法初始化本机连接，未请求配对。";
    else if(e.step==75)why=@"重连本机服务失败，请检查本机隧道。";
    else if(e.step==76)why=e.code==1?@"传统服务中断。可选用 Remote Pairing。":@"未确认本机配对服务，已停止。";
    else if(e.step==77)why=@"无法准备本机连接，未请求配对。";
    else switch(e.code){
        case 1:
            if(e.io==15)why=@"TLS 握手时连接关闭，未确认配对是否有效。";
            else if(e.io==16)why=@"加密连接意外结束。请保留原配对。";
            else if(e.io==17)why=@"会话回复未收完。保留原配对，见下方配对选项。";
            else if(e.io==7)why=@"访问被拒绝。请检查本地网络权限。";
            else if(e.io==8)why=@"连接收到异常数据。请保留配对。";
            else if(e.io==4)why=@"本机连接超时。请检查本机隧道。";
            else if(e.io==1||e.io==2||e.io==3||e.io==10)
                why=@"会话中断。保留原配对，可试 Remote Pairing。";
            else why=@"本机连接失败。检查本机隧道后重读。";
            break;
        case 2:why=@"配对材料编码不受支持。请保留原件。";break;
        case 3:case 4:why=@"TLS 加密连接失败。请保留配对，勿重复提交。";break;
        case 13:case 15:case 16:why=@"手机响应异常，未确认配对失效。请保留原件。";break;
        case 14:why=@"手机拒绝了读取请求，本次已停止。";break;
        case 17:why=@"会话未激活。保持解锁，稍后重读。";break;
        case 18:why=@"手机不认可配对主机。请用 Mac 核对这台手机的记录。";break;
        case 19:case 109:why=@"连接中断或超时。请检查本机隧道。";break;
        case 23:case 32:why=@"手机要求解锁。解锁后回到本应用重读。";break;
        case 24:why=@"手机提示开发者模式未启用，已停止。";break;
        case 30:why=@"信任确认尚未完成。请核对手机上的提示。";break;
        case 27:case 31:why=@"配对被拒绝或已取消，本次已停止。";break;
    }
    NSString *io=e.code==1?fmt(@" E%02d",e.io):@"";
    return fmt(@"A%02d · %d/%d%@%@\n%@",e.step,e.code,e.sub,io,retried?@" · 已尝试重连":@"",why);
}
static void syncAPN(Handle ld,Handle pair,DeskRP *rp,IPCCDeskReadStatus *s,int mode,
                    int origin,int wanted,BOOL(^active)(void)){
    NSString *binding=apnBinding(s);
    BOOL (^refresh)(void)=^BOOL{
        IPCCDeskReadStatus *fresh=[IPCCDeskReadStatus new];
        return identity(ld,fresh)!=nil&&eq(binding,apnBinding(fresh))&&fresh.carrier==s.carrier;
    };
    deskSyncAPN(ld,pair,rp?rp->adapter:NULL,rp?rp->handshake:NULL,s,mode,origin,wanted,active,refresh);
}
IPCCDeskReadStatus *runDesk(int target,NSString *expected,BOOL automatic,int expectedProfile,int checkedMode,BOOL voiceConfirmed,BOOL(^active)(void)){
    IPCCDeskReadStatus *s=[IPCCDeskReadStatus new];s.line=@"CMHK · 454-12";
    BOOL restore=target==DESK_RESTORE_HK;
    if(restore){
        if(automatic||apnPolicy()==APN_OFF||[defs integerForKey:@"pending"])return s;
        target=1;
    }
    BOOL apnAfter=target==DESK_APN_AFTER;
    BOOL onlyAPN=target==DESK_APN_CHECK||apnIsManual(target);
    if((onlyAPN&&apnPolicy()==APN_OFF)||(automatic&&(apnAfter||onlyAPN))||
       (target<0&&!onlyAPN&&!apnAfter&&target!=DESK_FILE_PROBE))return s;
    if(apnAfter){target=0;apnAfter=[defs stringForKey:@"apn.armed"].length>0;}
    DeskLogin login={0};
    DeskRP remote={0};
    BOOL useRP=[defs boolForKey:@"useRP"];
    DeskRP *rp=useRP?&remote:NULL;
    if(automatic&&(!deskApprovedRoute()||![defs boolForKey:@"auto"]||
                  [defs integerForKey:@"pending"]||!expected)){
        [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
        s.note=@"请重新核对连接方式和线路。未自动操作。";return s;
    }
    BOOL alternate=[defs boolForKey:@"useAlternate"];
    if(useRP&&alternate){s.note=@"配对选择冲突，请重新选择连接方式。";return s;}
    if(automatic&&alternate){s.note=@"备用配对仅限手动使用。";return s;}
    int mode=checkNetwork(s,active);
    if(!mode)return s;
    if(target>0&&(!deskCanSubmit(mode,checkedMode,target,automatic,voiceConfirmed)||
       (automatic&&(mode!=[defs integerForKey:@"network14"]||![defs boolForKey:@"callsApproved14"])))){
        [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
        s.note=@"W09  连接或授权已变化。请重新核对线路和文件服务。";return s;
    }
    deskMark(7);
    NSData * __attribute__((objc_precise_lifetime)) record=useRP?deskRPRecord():(alternate?deskAltRecord():readKey());
    if(useRP&&!record){s.note=loginHint((StageError){.step=80},0);return s;}
    if(!record){s.note=alternate?@"未找到备用配对，请切回原配对。":@"请先在这台 iPhone 上导入本机配对文件。";return s;}
    deskMark(8);
    // Independent record formats. RP proof of trust is mandatory in deskRPLogin.
    int rc=useRP?0:deskPairGuard(record);
    if(rc){
        s.note=rc==1?@"P41  配对记录格式不完整，已停止连接。":
               rc==2?@"P42  配对证书与密钥不匹配，已停止连接。":
                     @"P43  当前版本无法验证此证书格式。请保留配对原件。";
        return s;
    }
    if(!active()||mode!=localPath()){s.note=@"前台状态或网络已改变，本次停止。";return s;}
    @try {
        ForegroundGuard __attribute__((objc_precise_lifetime)) stillHere=^BOOL{return active()&&mode==localPath();};
        int retried=0;
        int readOnly=!automatic&&((target==0&&!apnAfter)||target==DESK_FILE_PROBE||target==DESK_APN_CHECK);
        const BOOL waiting=[defs integerForKey:@"pending"]!=0;
        StageError loginError=useRP?
                deskRPLogin(&remote,record.bytes,record.length,keepProbing,(__bridge void *)stillHere,recordStep):
                deskLogin(&login,record.bytes,record.length,readOnly,keepProbing,
                  (__bridge void*)stillHere,recordStep,pauseBeforeRead,&retried);
        if(loginError.step){
            [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
            [defs removeObjectForKey:@"approved"];
            s.note=loginHint(loginError,retried);
            if(loginError.step==81){
                NSString *outcome=waiting?@"上次提交待核对，勿重复切换。":
                    target>0?@"本次未提交，先只读核对。":@"本次只读，未验证配对。";
                NSString *route=mode==110?@"无 Wi-Fi IPv4":mode==10?@"Wi-Fi":@"LocalDevVPN";
                s.note=fmt(@"%@ · %@\n%@",s.note,route,outcome);
            }
            return s;
        }
        Handle ld=useRP?remote.ld:login.ld,pair=login.pair;
        if(!ld||!stillHere()){s.note=loginHint((StageError){49},0);return s;}
        NSString *sel=identity(ld,s);
        deskMark(18);
        if(!sel||!s.finger||!s.carrier){
            [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
            s.carrier=0;return s;
        }
        if(!stillHere()){s.carrier=0;s.finger=nil;s.note=loginHint((StageError){49},0);return s;}
        if(useRP)s.note=@"已通过 Remote Pairing 读取当前配置。";
        if(retried)s.note=@"已用原配对重新连接，读回成功。";
        if(onlyAPN){
            int wanted=target==DESK_APN_CN?2:target==DESK_APN_HK?1:0;
            if((wanted&&(!expected||!eq(expected,apnBinding(s))||expectedProfile!=s.profile))||
               [defs integerForKey:@"pending"]||!stillHere()||
               (wanted&&(checkedMode!=mode||wanted!=s.carrier))){
                s.note=@"线路、连接或配置已变化，请重新读取。未提交 APN。";
                apnResult(s,APN_FAILED,s.note);
                return s;
            }
            syncAPN(ld,pair,rp,s,mode,wanted?APN_MANUAL:APN_STATUS,wanted,stillHere);
            s.note=[defs stringForKey:@"apn.message"];
            return s;
        }
        if(target==DESK_FILE_PROBE){
            if(automatic||[defs boolForKey:@"auto"]||[defs integerForKey:@"pending"]){
                s.note=@"先关闭自动切换并核对待确认的操作。";s.finger=nil;return s;
            }
            probeFiles(ld,pair,s,mode,active,rp);
            return s;
        }
        I pending=[defs integerForKey:@"pending"];
        if(pending){
            // 0.12 and older could only submit from the original 18 Pro and build.
            I prior=[defs integerForKey:@"pendingProfile"];
            const PocketProfile *p=pocketProfile(s.profile);
            BOOL legacy=!prior&&p&&!strcmp(p->product,"iPhone19,2")&&!strcmp(p->build,"24D5036h");
            if(!legacy&&prior!=s.profile){
                [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
                s.finger=nil;s.note=@"上次记录的机型或系统与本次不同，已停止提交。";return s;
            }
            int state=deskReadback(pending,s.carrier,eq(s.finger,[defs stringForKey:@"pendingLine"]));
            if(state==CHECK_MATCHED){
                [defs removeObjectForKey:@"pending"];
                [defs removeObjectForKey:@"pendingLine"];[defs removeObjectForKey:@"pendingProfile"];
                [defs setBool:!alternate&&[defs boolForKey:@"resume"]&&deskApprovedRoute()&&eq([defs stringForKey:@"approved"],s.finger) forKey:@"auto"];
                [defs setBool:NO forKey:@"resume"];
                s.note=s.carrier==1?@"已读回 CMHK，等待已结束。请检查通话和上网。":
                                     @"已读回内地移动，等待已结束。请检查通话和上网。";
                if(apnAfter)syncAPN(ld,pair,rp,s,mode,APN_CONFIRMED,(int)pending,stillHere);
                else{
                    // A manual read may finish an IPCC wait but never grants
                    // permission to install or remove a profile.
                    BOOL restoring=[defs integerForKey:@"apn.restore"]!=0;
                    apnCancel();
                    if(apnPolicy()==APN_RESIDENT&&!restoring)
                        syncAPN(ld,pair,rp,s,mode,APN_STATUS,APN_INSPECT,stillHere);
                }
            }else{
                [defs setBool:NO forKey:@"resume"];
                [defs setBool:NO forKey:@"auto"];
                [defs removeObjectForKey:@"approved"];
                if(state==CHECK_LOCKED){
                    s.finger=nil;s.note=@"未能确认原线路和目标，已暂停切换。";
                }else{
                    s.note=@"仍是原配置。上次提交满 3 分钟后重读，可结束本地等待。";
                }
            }
            return s;
        }
        if(!target&&s.carrier==2)s.note=@"当前是内地包。若通话异常，请暂停自动切换，先核实 CMHK 的 IMS 状态。";
        if(!target&&mode==110&&s.carrier==1)s.note=@"已通过 Pocket03 读到 CMHK。若通话异常，请先核实 IMS，勿重复安装。";
        if(!target&&apnPolicy()==APN_RESIDENT){
            syncAPN(ld,pair,rp,s,mode,APN_STATUS,APN_INSPECT,stillHere);
            if(s.carrier==2&&apnCurrent(s,now())&&[defs integerForKey:@"apn.status"]==APN_ABSENT)
                s.note=@"未安装 cmhk。请先选中 CMHK 数据线路，再到下方点「安装 cmhk」。";
        }
        if(!target)return s;
        if(!pocketProfile(expectedProfile)||expectedProfile!=s.profile){
            [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
            s.finger=nil;s.note=@"与确认的设备或系统不匹配，已停止提交。";return s;
        }
        if(!expected||!eq(expected,restore?apnBinding(s):s.finger)){[defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];s.note=@"与首次核对的 SIM 不一致，未操作。";return s;}
        if(restore&&s.carrier==1){s.note=@"已是香港包，未写入。请重新读取，再确认恢复 APN。";return s;}
        if(s.carrier==target){s.note=@"当前配置与所选地区一致，无需切换。";return s;}
        if(automatic&&(!deskApprovedRoute()||![defs boolForKey:@"auto"]||!eq([defs stringForKey:@"approved"],s.finger))){s.note=@"自动切换未授权。";return s;}
        double recent=[defs doubleForKey:@"lastTry"];
        if(recent>0&&now()-recent<(automatic?1800:180)){s.note=@"距离上次提交过近，本次已跳过。";return s;}
        if((target!=1&&target!=2)||!active())return s;
        [defs setBool:automatic forKey:@"resume"];
        deskMark(30);
        transfer(pair,ld,s,sel,target,mode,checkedMode,automatic,voiceConfirmed,active,rp,restore);
        if(s.submitted&&s.carrier){
            if(stillHere()&&target==[defs integerForKey:@"pending"]&&
               deskReadback(target,s.carrier,eq(s.finger,[defs stringForKey:@"pendingLine"]))==CHECK_MATCHED){
                [defs removeObjectForKey:@"pending"];
                [defs removeObjectForKey:@"pendingLine"];[defs removeObjectForKey:@"pendingProfile"];
                [defs setBool:!alternate&&[defs boolForKey:@"resume"]&&deskApprovedRoute()&&eq([defs stringForKey:@"approved"],s.finger) forKey:@"auto"];
                [defs setBool:NO forKey:@"resume"];
                [defs synchronize];
                syncAPN(ld,pair,rp,s,mode,APN_CONFIRMED,target,stillHere);
            }else{
                s.carrier=0;s.finger=nil;
                s.note=@"读回条件已变化。请重新读取，不要重复提交。";
                [defs setBool:NO forKey:@"resume"];
            }
        }
    }@catch(...){
        int fault=deskLast();
        s.carrier=0;s.finger=nil;
        s.note=fmt(@"%@。操作中断，请勿重复提交。",deskEvent(fault));
        [defs setBool:NO forKey:@"auto"]; [defs setBool:NO forKey:@"resume"];
    }@finally{
        deskMark(19);
        deskRPLogout(&remote);
        deskLogout(&login);
    }
    return s;
}
