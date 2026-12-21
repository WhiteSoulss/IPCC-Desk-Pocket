#include "UI.h"
#include "APN.h"
#include "Profiles.h"
#include "Recovery.h"
#include "Readback.h"
#include "Route.h"
#include "Area.h"
#include "Intake.h"
#define C UIColor
#define actionTint [UIColor systemBlueColor]
#define muted [UIColor secondaryLabelColor]
#define ink [UIColor labelColor]
#define bg [UIColor systemGroupedBackgroundColor]
#define dark [UIColor colorWithRed:0.044 green:0.12 blue:0.244 alpha:1]
#define white [UIColor whiteColor]
#define place(v,x,y,w,h) (v).frame=(Rect){{(x),(y)},{(w),(h)}}
static UILabel *label(UIView *parent,double size,double weight,UIColor *color,NSString *text,I lines){
    UILabel *v=[UILabel new]; v.font=[UIFont systemFontOfSize:size weight:weight];
    v.textColor=color; v.text=text;v.numberOfLines=lines;
    if(lines==1){v.adjustsFontSizeToFitWidth=YES;v.minimumScaleFactor=0.73;}
    [parent addSubview:v];return v;
}
static UIView *panel(UIView *p,UIColor *c){
    UIView *v=[UIView new];v.layer.cornerRadius=21;v.backgroundColor=c;[p addSubview:v];return v;
}
static UIButton *action(UIView *p,id owner,SEL sel,NSString *text,UIColor *t,UIColor *b){
    UIButton *v=[UIButton buttonWithType:1];v.backgroundColor=b;
    [v setTitle:text forState:0]; [v setTitleColor:t forState:0];
    v.titleLabel.font=[UIFont systemFontOfSize:15 weight:.26];
    v.layer.cornerRadius=13;
    [v addTarget:owner action:sel forControlEvents:64]; [p addSubview:v];return v;
}
static void allow(UIControl *v,BOOL enabled){v.enabled=enabled;v.alpha=enabled?1:.42;}
static BOOL front(void){return [UIApplication sharedApplication].applicationState==0;}
static NSString *nameOf(int target,int profile){
    const PocketProfile *p=pocketProfile(profile);
    if(!p||(target!=1&&target!=2))return @"暂未确认";
    return fmt(@"%@  %@",target==1?@"CMCC_hk":@"CMCC_cn",[NSString stringWithUTF8String:target==1?p->hkVersion:p->cnVersion]);
}
static NSString *modelOf(int profile){
    const PocketProfile *p=pocketProfile(profile);
    return p?fmt(@"%@ · %@",[NSString stringWithUTF8String:p->device],[NSString stringWithUTF8String:p->build]):@"18 Pro · Pro Max · Duo";
}
@interface Screen:UIViewController {
    UIScrollView *scroll;
    UIView *hero,*mode,*manual,*settings;
    UILabel *top,*strap,*carrier,*line,*msg,*autoTitle,*region,*guide,*switchTitle,*subtitle,*status,*foot,*hid;
    UIButton *rpBtn,*rpManage,*fileProbe,*probe,*refresh,*switchHK,*switchCN,*pairBtn,*forget,*alternateBtn,*help,*retry;
    UISwitch *autoToggle;
    UISegmentedControl *apnMode;
    UIView *apnPanel;
    UILabel *apnTitle,*apnStatus,*apnGuide,*apnInfo;
    UIButton *apnSync,*apnCheck,*apnRestore;
    TripArea *area;
    NSTimer *timer;
    IPCCDeskReadStatus *result;
    BOOL busy,locating,ready,importing,configOK,packagesOK;
    _Atomic(U) epoch;
    int interrupted, testedMode, apnReadMode;
    BOOL testing,altReady,rpReady,rpExternal,primaryReady;
    double lastRead,lastCheck;
}
- (void)foreground;
- (void)resign;
- (void)run:(int)t automatic:(BOOL)automatic probe:(BOOL)probeOnly;
- (void)run:(int)t automatic:(BOOL)automatic probe:(BOOL)probeOnly confirmed:(BOOL)voiceConfirmed;
- (void)background;
@end
@implementation Screen
- (void)inventory{
    primaryReady=keyExists();altReady=deskAltExists();
    rpExternal=deskRPExternal();rpReady=deskRPExists();
    ready=primaryReady||rpReady;
    if(!rpReady||!primaryReady)[defs setBool:rpReady&&!primaryReady forKey:@"useRP"];
    if(!primaryReady||!altReady||[defs boolForKey:@"useRP"])[defs setBool:NO forKey:@"useAlternate"];
}
- (void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=bg;area=[TripArea new];
    scroll=[UIScrollView new];scroll.contentInsetAdjustmentBehavior=2;[self.view addSubview:scroll];
    top=label(scroll,30,.39,ink,@"IPCC Desk",1);
    strap=label(scroll,13,.1,muted,@"Pocket 0.15.3   /   CMHK APN",1);
    help=action(scroll,self,@selector(help),@"说明",actionTint,[actionTint colorWithAlphaComponent:.09]);
    hero=panel(scroll,dark);
    line=label(hero,13,.22,[C colorWithRed:.58 green:.85 blue:1 alpha:1],@"CMHK   ·   454-12",1);
    carrier=label(hero,26,.35,white,@"未读取配置",1);
    msg=label(hero,14,0,[white colorWithAlphaComponent:.87],@"",3);
    refresh=action(hero,self,@selector(read),@"读取本机配置",dark,white);
    probe=action(hero,self,@selector(probeTapped:),@"只测隧道",white,[white colorWithAlphaComponent:.18]);
    rpBtn=action(hero,self,@selector(rpTapped:),@"Remote Pairing",white,[white colorWithAlphaComponent:.16]);
    mode=panel(scroll,[C secondarySystemGroupedBackgroundColor]);
    autoTitle=label(mode,18,.28,ink,@"过关自动切换",1);
    region=label(mode,14,.15,actionTint,@"仅在 App 前台检查",1);
    guide=label(mode,13,0,muted,@"香港使用 CMHK，深圳使用中国移动。\n读取后显示这台手机对应的配置版本。\n无 Wi-Fi 时可用 Pocket03 做本机测试。",3);
    autoToggle=[UISwitch new];[autoToggle addTarget:self action:@selector(changeAuto) forControlEvents:4096];[mode addSubview:autoToggle];
    manual=panel(scroll,[C secondarySystemGroupedBackgroundColor]);
    switchTitle=label(manual,17,.28,ink,@"手动切换",1);
    subtitle=label(manual,12,0,muted,@"18 Pro · Pro Max · Duo",1);subtitle.textAlignment=2;
    switchHK=action(manual,self,@selector(toHK),@"香港 · CMHK",actionTint,[actionTint colorWithAlphaComponent:.1]);
    switchCN=action(manual,self,@selector(toCN),@"深圳 · 中国移动",actionTint,[actionTint colorWithAlphaComponent:.1]);
    retry=action(manual,self,@selector(clear),@"核对未确认的提交", [C systemOrangeColor],[[C systemOrangeColor] colorWithAlphaComponent:.1]);
    apnPanel=panel(scroll,[C secondarySystemGroupedBackgroundColor]);
    apnTitle=label(apnPanel,17,.28,ink,@"CMHK APN",1);
    apnStatus=label(apnPanel,13,.23,muted,@"未检查",1);apnStatus.textAlignment=2;
    apnMode=[[UISegmentedControl alloc] initWithItems:@[@"常驻",@"跟随",@"关闭"]];
    [apnMode addTarget:self action:@selector(changeAPN) forControlEvents:4096];
    [apnPanel addSubview:apnMode];
    apnGuide=label(apnPanel,13,.1,ink,@"",2);
    apnInfo=label(apnPanel,13,0,muted,@"",4);
    apnCheck=action(apnPanel,self,@selector(checkAPN),@"检查状态",actionTint,[actionTint colorWithAlphaComponent:.09]);
    apnSync=action(apnPanel,self,@selector(syncCurrentAPN),@"安装 cmhk",white,actionTint);
    apnRestore=action(apnPanel,self,@selector(restoreHK),@"恢复香港原厂配置",ink,bg);
    settings=panel(scroll,[C secondarySystemGroupedBackgroundColor]);
    fileProbe=action(settings,self,@selector(testFiles:),@"检测文件服务（只读）",actionTint,[actionTint colorWithAlphaComponent:.09]);
    rpManage=action(settings,self,@selector(rpTapped:),@"管理 RP",actionTint,[actionTint colorWithAlphaComponent:.09]);
    status=label(settings,16,.27,ink,@"",1);
    hid=label(settings,13,0,muted,@"",4);
    pairBtn=action(settings,self,@selector(ipccImportLocal:),@"导入并清除副本",actionTint,[actionTint colorWithAlphaComponent:.09]);
    alternateBtn=action(settings,self,@selector(alternateTapped:),@"导入备用配对",actionTint,[actionTint colorWithAlphaComponent:.09]);
    forget=action(settings,self,@selector(forget),@"移除",muted,bg);
    foot=label(scroll,12,0,muted,@"仅连接本机。提交可能导致数据和语音服务中断，不能保证开启 SA 或跨重启保留。",3);
    [self inventory];
    if(!altReady||!ready)[defs setBool:NO forKey:@"useAlternate"];
    configOK=deskPrepareProfile();
    packagesOK=deskPackagesReady();
    BOOL upgraded=![defs boolForKey:@"reviewed15"];
    BOOL first18=![defs boolForKey:@"reviewed18"];
    interrupted=deskLast();
    apnInitialize();
    if(interrupted)apnDisable();
    if(pocketResetAutomation(interrupted,[defs boolForKey:@"reviewed15"])||first18){
        // Updating from a previous build must not trigger an unattended switch.
        [defs setBool:YES forKey:@"reviewed18"];
        [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
        [defs removeObjectForKey:@"approved"];[defs setBool:YES forKey:@"reviewed15"];
        [defs removeObjectForKey:@"approvedRoute"];[defs removeObjectForKey:@"approvedProfile"];
        [defs removeObjectForKey:@"callsApproved14"];[defs removeObjectForKey:@"network14"];[defs synchronize];
    }
    BOOL local=deskPrepareInbox();
    if(!ready||!packagesOK||!deskApprovedRoute()){[defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];}
    msg.text=ready?@"打开 Pocket03，先点「只测隧道」，再点「读取本机配置」。不会提交安装。":local?@"已准备好本机导入目录。请按下方步骤复制配对文件，保留电脑上的原件。":deskImportMessage(1);
    if(ready&&[defs integerForKey:@"pending"]){
        carrier.text=@"上次提交待确认";
        msg.text=@"点「读取本机配置」核对上次操作，不会重复安装。";
    }
    if(upgraded&&ready&&![defs boolForKey:@"useRP"]&&![defs integerForKey:@"pending"]){
        msg.text=rpReady?@"检测到已有 RP。之前出现 A76 时，可点下方「启用 Remote Pairing」。":@"若之前出现 A76，可导入本机 Remote Pairing。原配对和上次提交记录保留。";
    }
    if(first18&&ready&&![defs integerForKey:@"pending"]){
        msg.text=rpReady&&!primaryReady?
            @"已保留 RP，过关自动切换已暂停。遇到 A81 可导入本机传统配对，再手动切换。":
            @"已暂停过关自动切换，原有配置保留。请先打开 Pocket03，再读取本机配置。";
    }
    if(interrupted){
        if(upgraded&&(interrupted==29||interrupted==15)){
            carrier.text=interrupted==29?@"旧版记录 · R29":@"旧版记录 · R15";
            msg.text=@"已更新至 0.15.3，自动切换已关闭。点「读取本机配置」只会核对当前线路。";
            if(deskMark(0))interrupted=0;
        }else{
            carrier.text=deskEvent(interrupted);
            msg.text=@"上次操作中断，自动切换已关闭。请记下 R 编号，不要重复提交。";
        }
    }
    [self paint];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];
    Rect r=self.view.bounds;Insets insets=self.view.safeAreaInsets;
    double W=r.size.width-insets.left-insets.right, w=W-36, v=w-36,u=(v-10)/2;
    place(scroll,insets.left,insets.top,W,r.size.height-insets.top);
    place(top,21,9,W-130,38);place(strap,22,47,W-115,20);place(help,W-84,17,64,39);
    place(hero,18,83,w,261);place(line,19,15,v,22);place(carrier,19,41,v,36);
    place(msg,19,80,v,58);double probeW=v*.39;
    place(probe,18,146,probeW,44);
    place(refresh,28+probeW,146,v-probeW-10,44);
    place(rpBtn,18,200,v,44);
    double shift=ready?54:266;
    place(mode,18,304+shift,w,143);place(autoTitle,18,14,v-58,29);
    place(autoToggle,w-69,14,51,31);place(region,18,49,v,24);place(guide,18,73,v,58);
    BOOL show=!retry.hidden;double end=show?173:118;
    place(manual,18,461+shift,w,end);place(switchTitle,18,12,101,25);place(subtitle,115,13,w-133,24);
    place(switchHK,18,53,u,46);place(switchCN,28+u,53,u,46);place(retry,18,109,v,45);
    double apnY=475+end+shift;
    double apnBottom=apnY+322;
    place(apnPanel,18,apnY,w,308);
    place(apnTitle,18,12,v*.46,28);place(apnStatus,18+v*.46,12,v*.54,28);
    place(apnMode,18,48,v,34);place(apnGuide,18,90,v,36);
    place(apnInfo,18,128,v,62);
    place(apnCheck,18,196,u,44);place(apnSync,28+u,196,u,44);
    place(apnRestore,18,250,v,44);
    double y=ready?apnBottom:358;
    double next=83;
    place(status,18,12,v,26);place(hid,18,39,v,ready||!rpManage.hidden?39:82);
    if(!ready)place(pairBtn,18,134,v,46);
    else if(!pairBtn.hidden){place(pairBtn,18,next,v,44);next+=54;}
    if(!fileProbe.hidden){place(fileProbe,18,next,v,44);next+=54;}
    if(!rpManage.hidden){place(rpManage,18,ready?next:83,v,44);next+=54;}
    if(!alternateBtn.hidden){place(alternateBtn,18,next,v,44);next+=54;}
    if(!forget.hidden){place(forget,18,next,v,44);next+=54;}
    double settingsH=ready?next+6:198;
    place(settings,18,y,w,settingsH);
    double bottom=ready?y+settingsH+10:apnBottom;
    place(foot,23,bottom,w-10,58);scroll.contentSize=(Size){W,bottom+74+insets.bottom};

}
- (void)paint{
    I pending=[defs integerForKey:@"pending"];
    BOOL hasPending=pending!=0;
    double stamp=now(),last=[defs doubleForKey:@"lastTry"];
    int left=deskSecondsLeft(last,stamp);
    BOOL can=ready&&!busy&&!locating;
    BOOL live=result.finger.length>0&&result.carrier&&stamp>=lastRead&&stamp-lastRead<120;
    int path=ready?localPath():0;
    if(!busy&&testedMode&&path!=testedMode)testedMode=0;
    BOOL matched=live&&deskKnownRoute(path)&&testedMode==path;
    if(!busy&&apnReadMode&&path!=apnReadMode)apnReadMode=0;
    BOOL apnMatch=live&&deskKnownRoute(path)&&apnReadMode==path;
    BOOL sameLine=live&&eq(result.finger,[defs stringForKey:@"pendingLine"]);
    BOOL canFinish=deskCanFinish(pending,result.carrier,sameLine,live,last,stamp);
    BOOL alt=[defs boolForKey:@"useAlternate"],rp=[defs boolForKey:@"useRP"];
    status.text=rp?@"Remote Pairing · 本机":ready?(alt?@"备用配对 · 仅手动":@"原配对 · 已保存"):@"首次设置 · 从本机文件夹导入";
    hid.text=ready?pathDescription(path):@"打开「文件」→ 我的 iPhone → IPCC Desk → Import。只放一份配对文件副本。导入成功后会清除该副本，请保留原件。";
    subtitle.text=packagesOK?modelOf(result.profile):@"S32 · 内置包核验失败";
    if(!packagesOK)guide.text=@"核验失败，已禁用安装。保留配对文件并检查 IPA。";
    else if(!configOK)guide.text=@"W07  配置文件缺失或内容不同。请将旧 Pocket03.conf 移出 App 文件夹再重新打开。";
    else guide.text=@"香港使用 CMHK，深圳使用中国移动。\n读取后显示这台手机对应的配置版本。\n无 Wi-Fi 时可用 Pocket03 做本机测试。";
    if(packagesOK&&configOK&&live&&pocketProfile(result.profile)){
        guide.text=fmt(@"香港  %@\n深圳  %@\n已按机型和当前构建匹配。",nameOf(1,result.profile),nameOf(2,result.profile));
    }
    if(ready&&configOK&&packagesOK&&hasPending){
        NSString *dest=pending==1?@"香港 CMHK":pending==2?@"深圳 中国移动":@"上次配置";
        if(canFinish)guide.text=fmt(@"上次目标 · %@\n同一线路仍是原配置。可结束本地等待。",dest);
        else if(sameLine&&left)guide.text=fmt(@"上次目标 · %@\n仍是原配置。约 %d 秒后重读。",dest,left);
        else if([result.note hasPrefix:@"A"])guide.text=fmt(@"上次目标 · %@ · 待读回\n可在「设置 → 通用 → 关于本机」查看 CMHK 线路的运营商版本。",dest);
        else guide.text=fmt(@"上次目标 · %@\n点白色「读取本机配置」。只读，不会再次安装。",dest);
    }else if(ready&&configOK&&packagesOK&&left){
        guide.text=fmt(@"距下次手动切换还需约 %d 秒。\n时间到后如读数过期，请重新读取。",left);
    }else if(ready&&configOK&&packagesOK&&result.carrier&&!live&&!busy){
        guide.text=@"读数已过期。请点「读取本机配置」后再选择地区。";
    }
    BOOL rpOnly=rp&&rpReady&&!primaryReady;
    pairBtn.hidden=primaryReady;
    if(rpOnly)hid.text=@"仅有 RP。可另存传统配对，确认后手动切换。无需移除 RP。";
    forget.hidden=!primaryReady||rp;alternateBtn.hidden=!primaryReady||rp;
    rpManage.hidden=!rpExternal&&!rpReady;
    [rpManage setTitle:rpExternal?@"移除独立的 RP 副本":@"导入独立的 RP 副本" forState:0];
    [rpBtn setTitle:rpOnly?@"导入传统配对 · 保留 RP":
        rp?@"RP 已启用 · 切回传统配对":rpReady?@"启用 Remote Pairing":@"导入 Remote Pairing" forState:0];
    allow(rpBtn,!busy&&!locating&&(!rp||primaryReady||rpOnly));
    allow(rpManage,!busy&&!locating);
    if(!ready&&rpExternal)hid.text=@"独立 RP 记录无法读取。原配对副本保留。";
    if(rp){
        if(![defs boolForKey:@"auto"])region.text=@"RP 已选用 · 自动模式关闭";
        if(hasPending&&!live&&configOK&&packagesOK)guide.text=@"上次提交待确认。请点白色「读取本机配置」，只读，不重复安装。";
    }

    [alternateBtn setTitle:!altReady?@"导入备用传统配对":alt?@"切回原配对":@"改用备用传统配对" forState:0];
    allow(alternateBtn,can);
    [pairBtn setTitle:importing?@"正在核验副本…":rpOnly?@"导入传统配对 · 保留 RP":@"导入并清除副本" forState:0];
    [forget setTitle:altReady?@"移除备用配对":@"移除 App 内的配对记录" forState:0];
    if(!busy&&!locating&&ready&&packagesOK&&configOK&&!hasPending&&![defs boolForKey:@"auto"]){
        if(path==110){
            region.text=matched?@"Pocket03 · 文件服务已核对":@"Pocket03 · 未检测到 Wi-Fi IPv4";
            if(!matched)guide.text=@"先读取本机配置。单独同步 APN 可用下方按钮。换包还需「检测文件服务（只读）」。通话异常请勿换包。";
        }else if(path>0){
            region.text=@"Wi-Fi · 自动切换关闭";
            if(live&&!matched)guide.text=@"连接已变化，请重新读取本机配置。";
        }else region.text=@"等待本机隧道";
        if(matched&&result.carrier==2)guide.text=@"当前使用内地包。通话异常时请先检查 IMS。如需恢复原配置，请核对线路和下方香港选项。";
    }
    // Offer guidance only. A switch to another saved record is always a separate user action.
    if(!busy&&!locating&&rp&&[result.note hasPrefix:@"A81"]){
        region.text=hasPending?@"等待核对上次提交":@"连接失败 · 尚未验证配对";
        guide.text=path==110?@"保留配对。连可信 Wi-Fi，打开 Pocket03，只点一次「读取本机配置」。":
            primaryReady?@"可点「切回传统配对」使用原记录，再只读一次。两种配对和上次提交记录都会保留。":
            @"上方「导入传统配对」可另存本机记录。无需删除 RP。再切回传统配对，只读一次。";
    }
    autoToggle.on=[defs boolForKey:@"auto"];
    allow(autoToggle,!alt&&packagesOK&&!busy&&(autoToggle.on||(ready&&matched&&!hasPending&&!locating)));
    fileProbe.hidden=!ready;
    allow(fileProbe,can&&!hasPending&&!autoToggle.on);
    allow(probe,!busy&&!locating);allow(refresh,can);allow(pairBtn,!busy&&!locating);
    allow(forget,can);allow(switchHK,packagesOK&&can&&!left&&matched&&result.carrier==2&&!hasPending);
    allow(switchCN,packagesOK&&can&&!left&&matched&&result.carrier==1&&!hasPending);
    retry.hidden=!hasPending;
    [retry setTitle:canFinish?@"结束本地等待（不写入）":sameLine&&left?@"请等待后重读":@"请先读取本机配置" forState:0];
    allow(retry,can&&canFinish);
    int policy=apnPolicy();
    BOOL off=policy==APN_OFF;
    BOOL followBlocked=policy==APN_FOLLOW&&live&&!apnFollows(result);
    BOOL canSync=!off&&can&&apnMatch&&packagesOK&&!hasPending&&!interrupted&&apnBinding(result);
    BOOL current=live&&apnCurrent(result,stamp);
    int state=current?(int)[defs integerForKey:@"apn.status"]:APN_UNKNOWN;
    if(!live&&![defs stringForKey:@"apn.statusLine"]&&[defs integerForKey:@"apn.status"]==APN_FAILED)state=APN_FAILED;
    BOOL waiting=apnWaiting([defs doubleForKey:@"apn.prompt"],stamp);
    BOOL confirmed=state==APN_PRESENT||state==APN_OTHER;
    NSString *detail=[defs stringForKey:@"apn.message"];
    apnMode.selectedSegmentIndex=policy;
    allow(apnMode,!busy&&!locating);
    allow(apnCheck,!off&&can&&!interrupted&&!hasPending);
    allow(apnSync,canSync&&!followBlocked&&result.carrier==2&&!confirmed&&!waiting&&state!=APN_CONFLICT);
    [apnSync setTitle:!off&&confirmed?@"已安装":!off&&waiting?@"待确认":
        live&&result.carrier==1?@"内地包可安装":@"安装 cmhk" forState:0];
    BOOL hk=live&&result.carrier==1;
    BOOL needsProbe=live&&!hk&&!matched&&path==110;
    allow(apnRestore,canSync&&!followBlocked&&(hk||(matched&&!left)));
    [apnRestore setTitle:needsProbe?@"恢复前请检测文件服务":live&&!hk&&!matched?
        @"恢复前请读取本机配置":live&&!hk&&left?
        fmt(@"恢复香港配置 · %d 秒",left):@"恢复香港原厂配置" forState:0];
    apnGuide.text=off?@"不检查、不安装、不移除 APN。已装的描述文件会保留。":
        policy==APN_RESIDENT?@"两地共用 cmhk。换包后只检查，缺少时提示安装。":
        @"切内地请求安装 cmhk，切香港尝试移除本版 APN。";
    apnStatus.textColor=muted;
    switch(state){
        case APN_PRESENT:apnStatus.text=@"已安装";apnStatus.textColor=[C systemGreenColor];break;
        case APN_OTHER:apnStatus.text=@"已检测到旧版";break;
        case APN_ABSENT:apnStatus.text=@"未安装";break;
        case APN_WAITING:apnStatus.text=@"待确认";apnStatus.textColor=[C systemOrangeColor];break;
        case APN_CONFLICT:apnStatus.text=@"描述文件冲突";apnStatus.textColor=[C systemOrangeColor];break;
        case APN_FAILED:apnStatus.text=@"检查失败";apnStatus.textColor=[C systemOrangeColor];break;
        default:apnStatus.text=waiting?@"待确认":@"未检查";break;
    }
    apnInfo.text=current&&detail.length?detail:waiting?
        @"已发出安装请求。请先在设置核对，再点「检查状态」。":
        live?@"点「检查状态」核对描述文件。安装前请选中 CMHK 数据线路。":
        @"请打开 Pocket03，读取本机配置。检查状态不会重写 IPCC。";
    if(off){apnStatus.text=@"已关闭";apnInfo.text=@"可照常切换 IPCC。要管理 APN，请先选择常驻或跟随。";}
    else if(hasPending){apnStatus.text=@"等待 IPCC";apnInfo.text=@"先读回上次换包结果，请勿重复提交。";}
    else if(followBlocked){apnStatus.text=@"跟随已暂停";apnInfo.text=@"线路或机型已变。请核对后重新切换到跟随。";}
    else if(!current&&detail.length&&!waiting&&![defs stringForKey:@"apn.statusLine"])apnInfo.text=detail;
    [probe setTitle:testing?@"检测中…":@"只测隧道" forState:0];
    [refresh setTitle:testing?@"读取本机配置":importing?@"正在导入…":busy?@"正在连接本机…":locating?@"正在核对位置…":@"读取本机配置" forState:0];
    [self.view setNeedsLayout];
}
- (void)dialog:(NSString*)heading body:(NSString*)body accept:(NSString*)ok next:(void(^)(void))next{
    if(self.presentedViewController||!front())return;
    UIAlertController *pop=[UIAlertController alertControllerWithTitle:heading message:body preferredStyle:1];
    [pop addAction:[UIAlertAction actionWithTitle:next?@"取消":@"好" style:1 handler:nil]];
    if(next)[pop addAction:[UIAlertAction actionWithTitle:ok style:0 handler:^(UIAlertAction*action){next();}]];
    [self presentViewController:pop animated:YES completion:nil];
}
- (void)help{
    [self dialog:@"连接本机 · Pocket 0.15.3" body:@"A81 表示未能接通 RP。先在可信 Wi-Fi 下用 Pocket03 只读核对。若仍为 E05 且只有 RP，点「导入传统配对 · 保留 RP」。将本机传统配对副本单独放入 Import，导入后点「切回传统配对」，再点「读取本机配置」。不要重复换包。A76 时可选择 Remote Pairing。若看到「启用」，可直接选用已保存记录。如果看到「导入」，在 Mac 用 idevice_pair 选这台手机，选 Remote pairing → Create → Save to file，将配对副本放在 Import。不要分享文件。启用后须点白色按钮读取，确认线路后才能自行开启前台自动模式。\n\n1  在「我的 iPhone → IPCC Desk → Import」只放一份自己的配对文件副本，回到本应用导入。请保留原件，切勿分享。\n\n2  也可在关闭 Wi-Fi 后，用原来的 Pocket03 测试。首次使用时打开 WireGuard，点 + 从文件导入「我的 iPhone → IPCC Desk → Pocket03.conf」，启用后返回。先点「只测隧道」，最长约 22 秒。旧版 LocalDevVPN 仍需 Wi-Fi。\n\n3  「读取本机配置」只读取。若有待确认记录，读取时也会核对上次提交。读回同一线路的目标配置后自动结束等待。手动切换至少间隔 3 分钟，读数超过 2 分钟需要刷新。\n\n4  无 Wi-Fi 时，须先通过「检测文件服务（只读）」才会开放手动换包和自动模式。检测不代表可以写入。通话异常时请暂停自动切换，勿切内地包。支持指定构建的 18 Pro、18 Pro Max 和 Duo。两地配置按机型、主板和构建号自动匹配。请使用自己设备的配对文件。先读取并核对 454-12。自动模式需要前台精确定位，地理编码可能联网。安装由 iOS 决定，可能中断服务。不会自动重启。\n\n5  APN 默认常驻。普通换包只检查并保留 cmhk。内地包下若缺少，请选中 CMHK 数据线路，点「安装 cmhk」，在设置确认。跟随模式在切内地时请求安装，切香港时尝试移除本版 APN。关闭后不处理。单独的「恢复香港原厂配置」需确认，只在读回香港包后尝试移除本版 APN。\n\n本应用使用 SideStore EMProxy，按 AGPLv3 分发。完整源码与许可随安装包另附。" accept:nil next:nil];
}
- (void)stopAuto{
    [defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"];
    [defs removeObjectForKey:@"callsApproved14"];[defs removeObjectForKey:@"network14"];
    [defs removeObjectForKey:@"approvedRoute"];[defs removeObjectForKey:@"approvedProfile"];[defs removeObjectForKey:@"approved"];[area cancel];locating=NO;
    region.text=@"自动模式已关闭";[self paint];
}
// Importing a second connection option is local only. Never switch
// transports, create a new trust relationship, or resume a previous write.
- (void)importClassicKeepingRP:(BOOL)keepRP{
    if(!front()||busy||locating||primaryReady||importing)return;
    if(keepRP&&(!rpReady||![defs boolForKey:@"useRP"]))return;
    if(!keepRP&&ready)return;
    [self stopAuto];
    busy=YES;importing=YES;result=nil;lastRead=0;testedMode=0;apnReadMode=0;
    msg.text=@"正在核验本机 Import 副本。不会连接设备服务或改动手机配置。";
    [self paint];
    dispatch_async(dispatch_get_global_queue(0,0),^{
        @autoreleasepool{
            int code=deskImportConfirmed();
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                self->busy=NO;self->importing=NO;
                [self inventory];
                if(keepRP)[defs setBool:YES forKey:@"useRP"];
                BOOL saved=(code==0||code==20)&&self->primaryReady;
                self->carrier.text=[defs integerForKey:@"pending"]?@"上次提交待确认":
                    saved?@"传统配对已保存":@"请核对导入结果";
                if(keepRP&&saved){
                    self->msg.text=code==20?@"RP 仍启用。请手动清理 Import 副本，再点「切回传统配对」。":
                        @"RP 已保留并仍在使用。点「切回传统配对」，再点「读取本机配置」。";
                }else self->msg.text=deskImportMessage(!saved&&(code==0||code==20)?12:code);
                [self paint];
            }];
        }
    });
}
- (void)ipccImportLocal:(id)sender{
    if((sender!=pairBtn&&sender!=rpBtn)||!front()||busy||locating||primaryReady||importing)return;
    if(!ready){if(sender==pairBtn)[self importClassicKeepingRP:NO];return;}
    if(!rpReady||![defs boolForKey:@"useRP"])return;
    U start=epoch;
    [self dialog:@"另存传统配对，保留 RP？"
        body:@"请在「文件 → 我的 iPhone → IPCC Desk → Import」只放一份这台 iPhone 的传统配对副本。保留原件，切勿分享。单独的 RP 文件不能代替传统配对。\n\n成功后仅清除导入副本，继续使用 RP。过关自动切换将关闭。不会改动 IPCC 或 APN。"
        accept:@"导入传统配对" next:^{
            if(self->epoch==start)[self importClassicKeepingRP:YES];
        }];
}
// Switching between the user's two existing local records only changes which
// record the next explicit Read will use. Never infer trust from a successful import.
- (void)selectAlternate:(BOOL)use message:(NSString*)message{
    [self stopAuto];apnDisable();
    result=nil;lastRead=0;altReady=deskAltExists();
    [defs setBool:use&&primaryReady&&altReady&&![defs boolForKey:@"useRP"] forKey:@"useAlternate"];
    [defs synchronize];
    carrier.text=[defs integerForKey:@"pending"]?@"上次提交待确认":@"请重新读取";
    line.text=@"CMHK   ·   454-12";
    msg.text=message;
    [self paint];
}
// This action never touches the network. Switching mode invalidates all
// in-memory authorization, but preserves the persistent pending-line check.
- (void)selectRP:(BOOL)enable message:(NSString*)message{
    [self stopAuto];apnDisable();result=nil;lastRead=0;
    [self inventory];
    [defs setBool:NO forKey:@"useAlternate"];
    [defs setBool:rpReady&&(enable||!primaryReady) forKey:@"useRP"];
    [defs synchronize];
    carrier.text=[defs integerForKey:@"pending"]?@"上次提交待确认":@"请读取本机配置";
    line.text=@"CMHK   ·   454-12";msg.text=message;
    [self paint];
}
- (void)rpTapped:(id)sender{
    if(!front()||busy||importing||locating||(sender!=rpBtn&&sender!=rpManage))return;
    if(sender==rpBtn&&[defs boolForKey:@"useRP"]){
        if(primaryReady)[self selectRP:NO message:@"已选用传统配对，原有 RP 保留。请点「读取本机配置」。"];
        else if(rpReady)[self ipccImportLocal:sender];
        return;
    }
    if(sender==rpManage&&rpExternal){
        [self dialog:@"移除单独导入的 RP？" body:@"只删除 App 单独保存的 RP 副本。原配对文件、上一次提交记录和运营商配置都会保留。" accept:@"移除独立副本" next:^{
            if(!front()||self->busy||self->locating)return;
            BOOL ok=deskRemoveRP();
            [self selectRP:!ok message:ok?@"已移除独立 RP 副本。请核对连接方式。":@"移除失败，请检查钥匙串权限。"];
        }];
        return;
    }
    BOOL needImport=sender==rpManage||!rpReady;
    if(needImport&&rpExternal){msg.text=@"请先在下方检查独立 RP 副本。";return;}
    NSString *intro=needImport?@"将本机 RP 或 iLoader 组合文件的副本单独放入「文件 → 我的 iPhone → IPCC Desk → Import」。保存成功后会清除导入副本。请保留原件，切勿分享。":@"已在本机记录中找到 RP 字段，连接时还会验证。保留原配对和上次提交记录。";
    NSString *details=@"\n\n切换连接方式会关闭自动模式。先点「读取本机配置」核对。仅在你另行授权后才会按前台定位自动切换。";
    details=[details stringByAppendingString:@"只验证已有的受信配对，失败即停止。"];
    [self dialog:needImport?@"导入 Remote Pairing？":@"启用 Remote Pairing？" body:[intro stringByAppendingString:details] accept:needImport?@"导入并选用":@"启用" next:^{
        if(!front()||self->busy||self->locating)return;
        if(!needImport){[self selectRP:YES message:@"已选择 RP。请点「读取本机配置」核对当前线路。"];return;}
        BOOL restore=[defs boolForKey:@"useRP"];
        [self stopAuto];
        self->busy=YES;self->importing=YES;self->result=nil;
        self->msg.text=@"正在检查本机 RP 副本。未连接设备服务。";
        [self paint];
        dispatch_async(dispatch_get_global_queue(0,0),^{
            @autoreleasepool{
                int code=deskImportRP();
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                    self->busy=NO;self->importing=NO;
                    [self selectRP:(code==0||code==20||restore) message:deskRPMessage(code)];
                }];
            }
        });
    }];
}
- (void)alternateTapped:(id)sender{
    if([defs boolForKey:@"useRP"]||sender!=alternateBtn||!front()||busy||locating||!ready||importing)return;
    if(altReady){
        BOOL use=![defs boolForKey:@"useAlternate"];
        [self selectAlternate:use message:use?@"备用配对已选。请手动读取本机配置，不会自动切换。":@"已切回原配对。请读取本机配置，自动模式仍关闭。"];
        return;
    }
    [self dialog:@"导入这台手机的备用配对？" body:@"仅在原配对持续无法连接，且已有另一份可信的本机 Lockdown 配对时使用。请将副本放进「我的 iPhone → IPCC Desk → Import」，只放一个文件。请勿分享文件。\n\n本操作保留原配对和上次提交记录，关闭自动模式。成功后清除导入副本，选用备用配对。需要你手动读取，不会自动连接或写入 IPCC。" accept:@"导入备用配对" next:^{
        if(!front()||self->busy||self->locating||!self->ready||self->altReady)return;
        [self stopAuto];
        self->busy=YES;self->importing=YES;self->result=nil;
        self->msg.text=@"正在检查本机副本。不会写入运营商配置。";
        [self paint];
        dispatch_async(dispatch_get_global_queue(0,0),^{
            @autoreleasepool{
                int code=deskImportAlt();
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                    self->busy=NO;self->importing=NO;
                    [self selectAlternate:(code==0||code==20) message:deskAltMessage(code)];
                }];
            }
        });
    }];
}
- (void)forget{
    if([defs boolForKey:@"useRP"]||!primaryReady||busy||locating||!front())return;
    if(altReady){
        [self dialog:@"移除备用配对？" body:@"只会删除此 App 的备用配对，保留原配对和上次提交记录。自动模式会关闭。" accept:@"移除备用配对" next:^{
            if(!front()||self->busy||self->locating)return;
            BOOL ok=deskRemoveAlt();
            [self selectAlternate:NO message:ok?@"已移除备用配对，原配对已保留。":@"移除失败，已切回原配对。"];
        }];
        return;
    }
    [self dialog:@"移除本机配对记录？" body:@"自动模式会关闭。只删除本 App 保存的配对记录，不更改手机配置或其他 App。" accept:@"移除" next:^{
        [self stopAuto];apnDisable();BOOL ok=forgetPair();endLocalService();[self inventory];self->result=nil;
        self->carrier.text=@"未读取配置";self->msg.text=ok?@"已移除此 App 的配对记录。":@"未能移除，请检查钥匙串权限。";[self paint];
    }];
}
- (void)clear{
    if(![defs integerForKey:@"pending"]||!result.carrier||!eq(result.finger,[defs stringForKey:@"pendingLine"])||now()-lastRead>120){
        msg.text=@"请先用同一张卡重新读取。";return;
    }
    if(!deskCanFinish([defs integerForKey:@"pending"],result.carrier,YES,now()>=lastRead,[defs doubleForKey:@"lastTry"],now())){
        msg.text=@"请等满三分钟再复读。不能连续写入。";return;
    }
    [self dialog:@"结束这次待确认记录？" body:@"当前读数仍未匹配目标。只结束本地等待，不会回退、重试或重新启用自动模式。请先核实电话与上网服务。" accept:@"结束等待" next:^{
        double stamp=now();
        if(!front()||self->busy||self->locating||!self->result.finger||
           !deskCanFinish([defs integerForKey:@"pending"],self->result.carrier,
             eq(self->result.finger,[defs stringForKey:@"pendingLine"]),
             stamp>=self->lastRead&&stamp-self->lastRead<120,[defs doubleForKey:@"lastTry"],stamp)){
            self->msg.text=@"读数已变，请重读。";[self paint];return;
        }
        [self stopAuto];apnCancel();[defs removeObjectForKey:@"pending"];[defs removeObjectForKey:@"pendingLine"];[defs removeObjectForKey:@"pendingProfile"];
        self->msg.text=@"等待已结束，没有写入手机。";[self paint];
    }];
}
- (void)changeAuto{
    if(!autoToggle.on||[defs boolForKey:@"useAlternate"]){[self stopAuto];return;}
    autoToggle.on=NO;
    int route=deskCurrentRoute(), net=testedMode;
    if(!deskKnownRoute(net)||net!=localPath()){msg.text=@"请先在当前网络核对文件服务。";return;}
    if(!route||busy||locating||interrupted||!packagesOK||[defs integerForKey:@"pending"]||
       !result.finger||!result.carrier||now()<lastRead||now()-lastRead>=120){
        msg.text=@"请先重新读取，确认线路。";return;
    }
    NSString *fp=result.finger;
    int confirmedProfile=result.profile;
    U foregroundID=epoch;
    [self dialog:@"启用前台自动换包？" body:fmt(@"%@\n只在相同连接方式下按前台定位给 454-12 切换配置，不再逐次询问。请先手动验证两地配置均能拨出和接听电话。仍有呼叫失败时请取消。\n\n香港 → %@\n深圳 → %@\n\n应用核对内置文件指纹。换包可能中断上网、通话和短信。定位有误差，口岸附近可能暂不动作。请准备备用通信方式。",modelOf(confirmedProfile),nameOf(1,confirmedProfile),nameOf(2,confirmedProfile)) accept:@"已验证通话，启用自动切换" next:^{
        if(!front()||self->epoch!=foregroundID||self->busy||self->locating||
           !pocketProfile(confirmedProfile)||self->result.profile!=confirmedProfile||!eq(self->result.finger,fp)||now()<self->lastRead||now()-self->lastRead>=120||
           [defs integerForKey:@"pending"]||deskCurrentRoute()!=route||self->testedMode!=net||localPath()!=net){
            [self stopAuto];self->msg.text=@"读数或连接方式已变。请重新读取。";return;
        }
        [defs setInteger:net forKey:@"network14"];[defs setBool:YES forKey:@"callsApproved14"];
        [defs setInteger:route forKey:@"approvedRoute"];[defs setInteger:confirmedProfile forKey:@"approvedProfile"];
        [defs setObject:fp forKey:@"approved"];[defs setBool:YES forKey:@"auto"];
        self->lastCheck=0;[self paint];[self autoCheck];
    }];
}
- (BOOL)apnReady{
    double age=now()-lastRead;
    return front()&&ready&&!busy&&!locating&&!interrupted&&packagesOK&&
        ![defs integerForKey:@"pending"]&&age>=0&&age<120&&apnBinding(result)&&
        (result.carrier==1||result.carrier==2)&&deskKnownRoute(apnReadMode)&&apnReadMode==localPath();
}
- (void)changeAPN{
    I chosen=apnMode.selectedSegmentIndex;
    apnMode.selectedSegmentIndex=apnPolicy();
    if(!front()||busy||locating||chosen<0||chosen>APN_OFF)return;
    if(chosen!=APN_FOLLOW){
        apnChoose((int)chosen,nil);
        [self paint];return;
    }
    if(![self apnReady]){
        [self dialog:@"请先读取本机配置" body:@"跟随需要确认当前 CMHK 线路和连接方式。请完成上一次操作后再读。" accept:nil next:nil];return;
    }
    IPCCDeskReadStatus *seen=result;
    U start=epoch;
    [self dialog:@"启用 APN 跟随切换？"
        body:fmt(@"%@\n换包确认后，切内地会请求安装 cmhk，请在设置确认。切香港会尝试移除本版为这条线路请求的描述文件。\n\n无法判断默认数据卡，装错可能影响另一张卡。每次安装前请选中 CMHK。",seen.line)
        accept:@"开启跟随" next:^{
            if(self->epoch!=start||self->result!=seen||![self apnReady])return;
            apnChoose(APN_FOLLOW,seen);
            [self paint];
        }];
}
- (void)checkAPN{
    if(apnPolicy()!=APN_OFF)[self run:DESK_APN_CHECK automatic:NO probe:NO];
}
- (void)syncCurrentAPN{
    if(![self apnReady]||result.carrier!=2||apnPolicy()==APN_OFF||
       apnWaiting([defs doubleForKey:@"apn.prompt"],now())){[self paint];return;}
    IPCCDeskReadStatus *seen=result;
    int policy=apnPolicy();
    if(policy==APN_FOLLOW&&!apnFollows(seen))return;
    U start=epoch;
    [self dialog:@"请求安装 cmhk？"
        body:fmt(@"%@ · %@\n请确认流动数据已选中 CMHK，描述文件可能影响另一张卡。只在缺少时请求安装，请在 iOS 设置中核对并确认。不会重写 IPCC。",seen.line,nameOf(seen.carrier,seen.profile))
        accept:@"已选 CMHK，继续" next:^{
            [NSTimer scheduledTimerWithTimeInterval:.45 repeats:NO block:^(NSTimer *tm){
                if(self->epoch!=start||self->result!=seen||policy!=apnPolicy()||![self apnReady])return;
                [self run:DESK_APN_CN automatic:NO probe:NO];
            }];
        }];
}
- (void)restoreHK{
    if(![self apnReady]||apnPolicy()==APN_OFF)return;
    IPCCDeskReadStatus *seen=result;
    BOOL change=seen.carrier==2;
    int net=apnReadMode,policy=apnPolicy(),route=deskCurrentRoute();
    if(change&&(testedMode!=net||deskSecondsLeft([defs doubleForKey:@"lastTry"],now())))return;
    U start=epoch;
    NSString *step=change?@"会先切回香港 IPCC。读回成功后才会尝试移除本版 APN。":
        @"已是香港 IPCC。本次仅尝试移除本版 APN，不会重复换包。";
    [self dialog:@"恢复香港原厂配置？"
        body:fmt(@"%@ · %@\n%@\n只处理本版为此线路请求的 cmhk 描述文件，保留旧版和其他描述文件。过关自动切换会关闭。可能中断电话及上网，请保留备用通信。",seen.line,nameOf(1,seen.profile),step)
        accept:@"确认恢复" next:^{
            [NSTimer scheduledTimerWithTimeInterval:.45 repeats:NO block:^(NSTimer *tm){
                if(self->epoch!=start||self->result!=seen||policy!=apnPolicy()||route!=deskCurrentRoute()||
                   net!=self->apnReadMode||![self apnReady]||self.presentedViewController||
                   (change&&(self->testedMode!=net||deskSecondsLeft([defs doubleForKey:@"lastTry"],now()))))return;
                [self stopAuto];
                [self run:(change?DESK_RESTORE_HK:DESK_APN_HK) automatic:NO probe:NO];
            }];
        }];
}
- (void)read{[self run:0 automatic:NO probe:NO];}
- (void)probeTapped:(id)sender{if(sender==probe)[self run:0 automatic:NO probe:YES];}
- (void)testFiles:(id)sender{
    if(sender==fileProbe&&!autoToggle.on&&![defs integerForKey:@"pending"])
        [self run:DESK_FILE_PROBE automatic:NO probe:NO];
}
- (void)toHK{[self ask:1];}
- (void)toCN{[self ask:2];}
- (void)ask:(int)t{
    if(busy||locating||!result.finger||now()-lastRead>120){msg.text=@"请重新读取本机配置。";return;}
    int confirmedProfile=result.profile;
    NSString *confirmedLine=result.finger;
    int net=testedMode;
    if(!deskKnownRoute(net)||net!=localPath()||(t!=1&&t!=2)){msg.text=@"请先在当前网络核对文件服务。";return;}
    NSString *warn=t==1?@"仅尝试恢复这张卡的香港配置，不能保证恢复通话。请保留另一条可用线路。":@"切换后可能无法拨出、接听或上网。若通话仍有故障，请取消。请先确认 CMHK 能正常通话，且已有备用通信方式。";
    if(apnPolicy()==APN_RESIDENT)warn=[warn stringByAppendingString:@"\n常驻模式只检查 APN，保留现有描述文件。"];
    if(apnFollows(result))warn=[warn stringByAppendingString:t==1?
        @"\n读回后会尝试移除本版 APN。":@"\n读回后会请求安装 cmhk。确认数据线路为 CMHK 才可安装。"];
    [self dialog:t==1?@"恢复 CMHK 配置？":@"确认 CMHK 通话已正常？" body:fmt(@"%@ · %@\n%@ → %@\n\n%@\n仅操作当前线路，并关闭自动模式。",modelOf(confirmedProfile),result.line,nameOf(result.carrier,result.profile),nameOf(t,result.profile),warn) accept:t==1?@"确认恢复香港配置":@"已验证通话，确认切换" next:^{
        if(!front()||self->busy||self->locating||!pocketProfile(confirmedProfile)||
           self->testedMode!=net||localPath()!=net||self->result.profile!=confirmedProfile||!eq(confirmedLine,self->result.finger)||
           now()<self->lastRead||now()-self->lastRead>=120||[defs integerForKey:@"pending"]){
            self->msg.text=@"读数已变，请重新读取。";return;
        }
        [self stopAuto];[self run:t automatic:NO probe:NO confirmed:(t==2)];
    }];
}
- (void)process:(int)t automatic:(BOOL)automatic{
    if(automatic)[self run:t automatic:YES probe:NO confirmed:[defs boolForKey:@"callsApproved14"]];
}
- (void)interruption:(int)code{
    busy=NO; testing=NO; result=nil; interrupted=code?:99;
    [defs setBool:NO forKey:@"auto"]; [defs setBool:NO forKey:@"resume"];
    [defs removeObjectForKey:@"approved"];
    carrier.text=deskEvent(interrupted);
    msg.text=@"操作已中断，自动切换已关闭。请记下 R 编号，不要重复提交。";
    [self paint];
}
- (void)run:(int)t automatic:(BOOL)automatic probe:(BOOL)probeOnly{
    [self run:t automatic:automatic probe:probeOnly confirmed:NO];
}
- (void)run:(int)t automatic:(BOOL)automatic probe:(BOOL)probeOnly confirmed:(BOOL)voiceConfirmed{
    if(!front()||busy||locating||(!ready&&!probeOnly)||self.presentedViewController)return;
    if(probeOnly&&(t||automatic))return;
    if(automatic&&!deskApprovedRoute()){[self stopAuto];return;}
    BOOL restore=t==DESK_RESTORE_HK;
    if(restore){
        if(automatic||apnPolicy()==APN_OFF||![self apnReady]||result.carrier!=2)return;
        t=1;
    }
    BOOL fileOnly=t==DESK_FILE_PROBE;
    BOOL onlyAPN=t==DESK_APN_CHECK||apnIsManual(t);
    if(onlyAPN&&(apnPolicy()==APN_OFF||automatic||[defs integerForKey:@"pending"]||(apnIsManual(t)&&![self apnReady])))return;
    if(fileOnly&&(automatic||[defs boolForKey:@"auto"]||[defs integerForKey:@"pending"]))return;
    if(interrupted&&(automatic||(t&&!fileOnly)))return;
    @try {
        if(!deskMark(1)){[self interruption:99];return;}
        int modeID=localPath();
        if(modeID<1||(!configOK&&deskUsesWG(modeID))){
            msg.text=modeID<1?pathDescription(modeID):@"W07  请检查 Pocket03.conf 文件是否与本版本一致。";
            [self paint];deskMark(interrupted);return;
        }
        int checkedMode=automatic?(int)[defs integerForKey:@"network14"]:testedMode;
        if(onlyAPN)checkedMode=apnReadMode;
        if(t>0&&!deskCanSubmit(modeID,checkedMode,t,automatic,voiceConfirmed)){
            msg.text=@"W09  连接或授权已变化，请重新检测。";deskMark(interrupted);
            if(automatic)[self stopAuto];
            return;
        }
        NSString *expected=automatic?[defs stringForKey:@"approved"]:result.finger;
        if(onlyAPN||restore)expected=apnBinding(result);
        int expectedProfile=automatic?(int)[defs integerForKey:@"approvedProfile"]:result.profile;
        U start=epoch;
        double began=now();
        busy=YES;testing=probeOnly;result=nil;testedMode=0;apnReadMode=0;interrupted=0;
        carrier.text=probeOnly?@"正在检测隧道…":fileOnly?@"正在检测文件服务…":@"正在读取…";
        msg.text=probeOnly?@"只测本机回环，最多约 22 秒。请留在前台。":fileOnly?@"核对心跳和文件服务。首次心跳最多等 15 秒，请保持解锁并留在前台。":t?@"正在核对线路并保持心跳。请留在前台，不要切换网络。":@"只读检查，不安装任何配置。请留在前台。";
        if(!probeOnly&&[defs boolForKey:@"useRP"]){
            msg.text=fileOnly?@"正在核对 RP 文件服务，只读。请保持前台。":t?@"正在验证 RP 和当前线路。请保持前台。":@"正在验证 RP 并读取配置。不会提交安装。";
        }
        if(onlyAPN){
            carrier.text=@"正在核对 APN…";
            msg.text=t==DESK_APN_CHECK?@"只读检查描述文件。请留在前台。":@"正在核对当前 IPCC 和描述文件。不会重新换包。";
        }
        [self paint];
        deskMark(2);
        NSThread *worker=[[NSThread alloc] initWithBlock:^{
            @autoreleasepool{
                @try {
                    BOOL (^active)(void)=^BOOL{
                        // No synchronous main-queue call or UIKit access on this worker.
                        double elapsed=now()-began;
                        return pocketCurrent(self->epoch,start,elapsed)&&modeID==localPath();
                    };
                    IPCCDeskReadStatus *reply=probeOnly?checkOnly(active):runDesk(restore?DESK_RESTORE_HK:t,expected,automatic,expectedProfile,checkedMode,voiceConfirmed,active);
                    deskMark(20);
                    [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                        @try{
                            deskMark(21);
                            self->busy=NO;self->testing=NO;
                            if(!front()||self->epoch!=start){
                                self->result=nil;self->carrier.text=@"请重新读取";
                                self->msg.text=@"前台状态已变化。请核对当前配置，不要重复提交。";
                            }else{
                                self->result=probeOnly?nil:reply;self->lastRead=now();
                                // Only a new read or a successful, read-only file-service test can arm the UI.
                                if(!probeOnly&&!automatic&&reply.finger&&reply.carrier&&modeID==localPath()&&
                                   (fileOnly||(t==0&&modeID!=110)))self->testedMode=modeID;
                                // MCInstall uses its own service. A read in mode 110 may
                                // permit APN sync, never IPCC staging or automatic switching.
                                if(!probeOnly&&reply.finger&&reply.carrier&&modeID==localPath()&&
                                   (fileOnly||t==0||onlyAPN||t==DESK_APN_AFTER||reply.submitted))self->apnReadMode=modeID;
                                if(onlyAPN&&(!reply.finger||!reply.carrier))
                                    apnResult(nil,APN_FAILED,@"检查失败。请核对连接方式和顶部提示，未确认 APN。");
                                self->line.text=reply.profile?fmt(@"%@ · %@",reply.line,modelOf(reply.profile)):reply.line;
                                self->carrier.text=probeOnly?@"隧道检测结果":
                                   (!reply.carrier&&[defs integerForKey:@"pending"])?@"上次提交待确认":nameOf(reply.carrier,reply.profile);
                                if([reply.note hasPrefix:@"A"])self->region.text=@"已暂停自动切换";
                                self->msg.text=reply.note;
                                if(reply.submitted&&[defs integerForKey:@"pending"]&&![defs boolForKey:@"useAlternate"]){
                                    [NSTimer scheduledTimerWithTimeInterval:16 repeats:NO block:^(NSTimer *tm){
                                        if(front()&&self->epoch==start&&self->result==reply&&!self->busy&&!self->locating&&!self->interrupted&&
                                           ![defs boolForKey:@"useAlternate"]&&
                                           !self.presentedViewController&&[defs integerForKey:@"pending"])[self run:DESK_APN_AFTER automatic:NO probe:NO];
                                    }];
                                }
                            }
                            [self paint];
                            if(!deskMark(0))[self interruption:99];
                        }@catch(...){[self interruption:21];}
                    }];
                }@catch(...){
                    int code=deskLast();
                    [[NSOperationQueue mainQueue] addOperationWithBlock:^{[self interruption:code];}];
                }
            }
        }];
        if(!worker){[self interruption:2];return;}
        worker.stackSize=8UL*1024*1024;
        [worker start];
    }@catch(...){[self interruption:deskLast()];}
}
- (void)autoCheck{
    if([defs boolForKey:@"useAlternate"]||!packagesOK||interrupted||!front()||!ready||busy||locating||self.presentedViewController||![defs boolForKey:@"auto"]||[defs integerForKey:@"pending"])return;
    if(!deskApprovedRoute()){[self stopAuto];return;}
    if(now()-lastCheck<88)return;
    int path=localPath();
    if(!deskKnownRoute(path)||path!=[defs integerForKey:@"network14"]){
        region.text=@"等待已授权的本机连接方式";[self paint];return;
    }
    lastCheck=now();locating=YES;region.text=@"正在核对两次定位…";[self paint];
    [area check:^(int t){
        self->locating=NO;
        self->region.text=t==1?@"当前位置 · 香港":t==2?@"当前位置 · 深圳":@"位置未确认或接近口岸，已跳过";
        [self paint];
        if(t&&front()&&[defs boolForKey:@"auto"]&&!self.presentedViewController)[self process:t automatic:YES];
    }];
}
- (void)foreground{
    if(!primaryReady&&!busy)deskPrepareInbox();
    if(!busy)configOK=deskPrepareProfile();
    [self paint];
    [timer invalidate];
    timer=[NSTimer scheduledTimerWithTimeInterval:3 repeats:YES block:^(NSTimer *t){
        if(front()&&!self->busy){[self paint];[self autoCheck];}
    }];
    if(!interrupted)[self autoCheck];
}
- (void)resign{epoch++;}
- (void)background{
    epoch++;if(locating)[area cancel];locating=NO;[timer invalidate];timer=nil;lastCheck=0;
    if(!busy&&ready&&!interrupted){
        result=nil;
        // Keep the anonymous status visible if the user switches apps to report it.
        // Never reuse the previous reading to authorize a transfer.
        BOOL failure=[msg.text hasPrefix:@"S"]||[msg.text hasPrefix:@"I31"]||
                     [msg.text hasPrefix:@"A"]||[msg.text hasPrefix:@"W"]||
                     [msg.text hasPrefix:@"D"]||[msg.text hasPrefix:@"P"]||[msg.text hasPrefix:@"B"]||[msg.text hasPrefix:@"C"];
        carrier.text=failure?@"上次操作提示":@"未读取配置";
        if(!failure)msg.text=@"请重新读取，确认当前配置。";
    }
    region.text=[defs boolForKey:@"useRP"]?@"RP · 仅在前台检查":@"仅在 App 前台检查";
}
@end
@interface DeskScene:UIResponder <UIWindowSceneDelegate>
@property(strong)UIWindow *window;
@property(strong)Screen *screen;
@end
@implementation DeskScene
- (void)scene:(UIWindowScene*)scene willConnectToSession:(id)session options:(id)options{
    self.window=[[UIWindow alloc] initWithWindowScene:scene];
    self.screen=[Screen new];self.window.rootViewController=self.screen;[self.window makeKeyAndVisible];
}
- (void)sceneDidBecomeActive:(id)scene{[self.screen foreground];}
- (void)sceneWillResignActive:(id)scene{[self.screen resign];}
- (void)sceneDidEnterBackground:(id)scene{[self.screen background];}
- (void)sceneDidDisconnect:(id)scene{[self.screen background];}
@end
@interface DeskApp:UIResponder <UIApplicationDelegate> @end
@implementation DeskApp
- (BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{return YES;}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,@"DeskApp");}}
