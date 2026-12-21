#include "Desk.h"
#include "Inbox.h"
#include "Intake.h"
// Local Documents/Import only. No picker, network session, device or location operations.
static NSURL *documents(void){
    return [[NSFileManager defaultManager] URLForDirectory:9 inDomain:1 appropriateForURL:nil create:YES error:NULL];
}
BOOL deskPrepareProfile(void){
    @try {
        NSURL *docs=documents();
        NSString *path=[[NSBundle mainBundle] pathForResource:@"Pocket03" ofType:@"conf"];
        NSData *raw=path?[NSData dataWithContentsOfFile:path]:nil;
        return docs && raw && deskWriteConfig(docs.fileSystemRepresentation,raw.bytes,raw.length);
    }@catch(...){return NO;}
}
BOOL deskPrepareInbox(void) {
    @try{
        NSURL *d=documents();
        if(!d || deskPrepare(d.fileSystemRepresentation))return NO;
        NSURL *sub=[d URLByAppendingPathComponent:@"Import" isDirectory:YES];
        [sub setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:NULL];
        return YES;
    }@catch(...){return NO;}
}
// Return 0 after a verified keychain roundtrip. Return 20 if the transfer copy remains.
int deskImportConfirmed(void) {
    DeskFile *f=NULL;
    int stage=30;
    @try{
        NSURL *root=documents();
        if(!root)return DESK_FOLDER;
        int rc=deskOpen(root.fileSystemRepresentation,&f);
        if(rc)return rc;
        stage=31;
        NSData *bytes=[NSData dataWithBytes:deskBytes(f) length:deskLength(f)];
        if(!bytes)return DESK_READ;
        stage=32;
        if(keyExists())return 13;
        rc=savePair(bytes);
        if(rc)return rc;
        return deskRemoveImportCopy(f)?0:20;
    }@catch(...){return stage;}
    @finally{deskEnd(f);}
}
NSString *deskImportMessage(int rc){
    switch(rc){
        case 0:return @"配对已存入本机钥匙串，已清除导入副本。请在 WireGuard 里导入并启用 Pocket03.conf，再读取配置。";
        case 20:return @"配对已保存。请手动清理 Import 中的副本，再读取本机配置。";
        case DESK_FOLDER:return @"P01  无法打开本地目录。请重新打开 App，检查「我的 iPhone」中的 IPCC Desk。";
        case DESK_EMPTY:return @"P02  尚未找到文件。请复制到「我的 iPhone → IPCC Desk → Import」后重试。";
        case DESK_MULTIPLE:return @"P03  Import 里有多个项目，请只保留这一台 iPhone 的配对文件副本。";
        case DESK_INVALID:return @"P04  请选择普通文件的副本。文件夹和链接无法导入。";
        case DESK_SIZE:return @"P05  文件大小异常。请核对配对文件，勿选择 IPA、IPCC 或 APN 描述文件。";
        case DESK_READ:return @"P06  无法完整读取。请等待复制完成，再试一次。";
        case 10:case 11:return @"P11  缺少有效的配对信息。请使用这台手机导出的配对记录，勿使用 APN 文件。";
        case 12:return @"P12  钥匙串回读失败，已保留导入副本。请检查签名。";
        case 13:return @"P13  已有配对记录，未覆盖。请重新打开 App 核对。";
        case 41:return @"P41  这份文件缺少完整的传统配对信息。请使用本机的传统配对副本，保留 RP。";
        case 42:return @"P42  传统配对证书与密钥不匹配，未保存。原有记录不变。";
        case 43:return @"P43  无法核对传统配对证书，未保存。原有记录不变。";
        case 30:case 31:case 32:return fmt(@"P%d  本机导入中断。请只反馈错误码，勿发送配对文件。",rc);
        default:return fmt(@"钥匙串错误 %d。请检查签名，导入副本仍在。",rc);
    }
}

// Separate classic pairing record. No update operation and no access to
// the primary item's value except the duplicate check in Device.m.
extern NSString *const kSecClass,*const kSecClassGenericPassword,*const kSecAttrService,*const kSecAttrAccount;
extern NSString *const kSecValueData,*const kSecReturnData,*const kSecAttrAccessible,*const kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
extern int SecItemAdd(const void*,void**), SecItemCopyMatching(const void*,void**), SecItemDelete(const void*);
#define ALTITEM kSecClass:kSecClassGenericPassword,kSecAttrService:@"net.ipccdesk.pocket.hk",kSecAttrAccount:@"personal-local-alt"

NSData *deskAltRecord(void){
    NSDictionary *q=@{ALTITEM,kSecReturnData:@YES};
    void *p=NULL;
    int rc=SecItemCopyMatching((__bridge const void*)q,&p);
    NSData *d=(__bridge_transfer NSData*)p;
    if(rc||![d isKindOfClass:[NSData class]]||d.length<512||d.length>131072)return nil;
    return d;
}
BOOL deskAltExists(void){return deskAltRecord()!=nil;}
BOOL deskRemoveAlt(void){
    NSDictionary *q=@{ALTITEM};
    int rc=SecItemDelete((__bridge const void*)q);
    return rc==0||rc==-25300;
}
static BOOL altString(id v){
    return [v isKindOfClass:[NSString class]] && [(NSString*)v length]>0 && [(NSString*)v length]<=256;
}
static BOOL altBytes(id v){
    return [v isKindOfClass:[NSData class]] && [(NSData*)v length]>0 && [(NSData*)v length]<=65536;
}
// The classical idevice 0.1.68 RawPairingFile schema. No user data in errors.
static BOOL altFields(NSData *d){
    if(d.length<512||d.length>131072)return NO;
    NSDictionary *p=[NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL];
    if(![p isKindOfClass:[NSDictionary class]])return NO;
    return altString(p[@"HostID"]) && altString(p[@"SystemBUID"]) &&
           altString(p[@"WiFiMACAddress"]) && altBytes(p[@"HostCertificate"]) &&
           altBytes(p[@"HostPrivateKey"]) && altBytes(p[@"DeviceCertificate"]) &&
           altBytes(p[@"RootCertificate"]) && altBytes(p[@"RootPrivateKey"]) &&
           (!p[@"EscrowBag"]||[p[@"EscrowBag"] isKindOfClass:[NSData class]]) &&
           (!p[@"UDID"]||altString(p[@"UDID"]));
}
// Only invoked on explicit import. Never replace either saved record.
// After verifying the new item, delete only the unchanged Import copy.
int deskImportAlt(void){
    DeskFile *f=NULL;
    int stage=30;
    @try{
        if(!keyExists())return 15;
        if(deskAltExists())return 13;
        NSURL *root=documents();
        if(!root)return DESK_FOLDER;
        int rc=deskOpen(root.fileSystemRepresentation,&f);
        if(rc)return rc;
        stage=31;
        NSData *d=[NSData dataWithBytes:deskBytes(f) length:deskLength(f)];
        if(!d)return DESK_READ;
        if(!altFields(d))return 11;
        if(deskDuplicate(d))return 14;
        rc=deskPairGuard(d);
        if(rc)return rc==1?41:rc==2?42:43;
        stage=32;
        NSDictionary *item=@{ALTITEM,kSecValueData:d,kSecAttrAccessible:kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
        rc=SecItemAdd((__bridge const void*)item,NULL);
        if(rc)return rc==-25299?13:rc;
        if(![deskAltRecord() isEqual:d])return 12;
        return deskRemoveImportCopy(f)?0:20;
    }@catch(...){return stage;}
    @finally{deskEnd(f);}
}
NSString *deskAltMessage(int code){
    switch(code){
        case 0:return @"备用配对已保存，导入副本已清除。原配对保留，尚未验证连接。";
        case 20:return @"备用配对已保存。请手动清理 Import 中的副本，原配对保留。";
        case DESK_EMPTY:return @"B02  请将这台 iPhone 的备用配对副本放入 IPCC Desk → Import。";
        case DESK_MULTIPLE:return @"B03  Import 中只保留一份备用配对文件副本。";
        case 11:return @"B11  配对文件格式不完整。请使用这台 iPhone 导出的普通配对文件。";
        case 12:return @"B12  备用配对未能回读确认，保留导入副本。原配对未变。";
        case 13:return @"B13  已有备用配对，未覆盖。";
        case 14:return @"B14  文件与原配对完全相同，未导入。";
        case 15:return @"B15  无法读取原配对。请解锁并检查原配对。";
        case 41:return @"B41  备用配对证书或密钥格式不完整。";
        case 42:return @"B42  备用配对证书与密钥不匹配，未导入。";
        case 43:return @"B43  暂时无法核验备用配对证书。请保留原件。";
        default:return deskImportMessage(code);
    }
}

// Read only the RP fields from a standalone or iLoader composite record.
// No credential material, file names or parser messages in UI or logs.
#include "PairedRP.h"
@interface NSPropertyListSerialization (DeskRemoteSerialization)
+ (NSData*)dataWithPropertyList:(id)plist format:(U)f options:(U)o error:(NSError**)error;
@end
#define RPITEM kSecClass:kSecClassGenericPassword,kSecAttrService:@"net.ipccdesk.pocket.hk",kSecAttrAccount:@"personal-remote"

static BOOL remoteID(NSString *s){
    if(!altString(s)||s.length>128)return NO;
    const unsigned char *p=(const unsigned char *)s.UTF8String;
    if(!p)return NO;
    // iLoader and idevice use a UUID, but accept other short ASCII identifiers.
    for(U i=0;i<s.length;i++)if(p[i]<33||p[i]>126)return NO;
    return !p[s.length];
}
static NSData *remoteFields(NSData *data){
    if(![data isKindOfClass:[NSData class]]||data.length<100||data.length>131072)return nil;
    U f=0;
    NSDictionary *p=[NSPropertyListSerialization propertyListWithData:data options:0 format:&f error:NULL];
    // NSPropertyListXMLFormat_v1_0 or NSPropertyListBinaryFormat_v1_0.
    if((f!=100&&f!=200)||![p isKindOfClass:[NSDictionary class]])return nil;
    NSData *pub=p[@"public_key"], *priv=p[@"private_key"], *irk=p[@"alt_irk"];
    NSString *identifier=p[@"identifier"];
    if(!altBytes(pub)||pub.length!=32||!altBytes(priv)||priv.length!=32||
       !remoteID(identifier)||(irk&&(!altBytes(irk)||irk.length!=16)))return nil;
    NSDictionary *only=irk?@{@"public_key":pub,@"private_key":priv,@"identifier":identifier,@"alt_irk":irk}:
                           @{@"public_key":pub,@"private_key":priv,@"identifier":identifier};
    // Store a minimal XML plist. Omit all classic key material and unknown fields.
    NSData * __attribute__((objc_precise_lifetime)) canonical=
        [NSPropertyListSerialization dataWithPropertyList:only format:100 options:0 error:NULL];
    if(canonical.length<100||canonical.length>4096||!deskRPParse(canonical.bytes,canonical.length))return nil;
    return canonical;
}
static NSData *dedicatedRemote(int *status){
    NSDictionary *q=@{RPITEM,kSecReturnData:@YES};
    void *p=NULL;
    *status=SecItemCopyMatching((__bridge const void*)q,&p);
    NSData *d=(__bridge_transfer NSData*)p;
    return !*status&&[d isKindOfClass:[NSData class]]?d:nil;
}
BOOL deskRPExternal(void){
    @try{
        int status=0;
        (void)dedicatedRemote(&status);
        return status==0;
    }@catch(...){return NO;}
}
NSData *deskRPRecord(void){
    @try{
        int status=0;
        NSData *d=dedicatedRemote(&status);
        // Only a missing item can fall back to the original composite record.
        // A Keychain access error or damaged item must not switch identities.
        if(status==-25300)d=deskPrimaryRecord();
        return remoteFields(d);
    }@catch(...){return nil;}
}
BOOL deskRPExists(void){return deskRPRecord()!=nil;}
BOOL deskRemoveRP(void){
    @try{
        NSDictionary *q=@{RPITEM};
        int rc=SecItemDelete((__bridge const void*)q);
        return rc==0||rc==-25300;
    }@catch(...){return NO;}
}
int deskImportRP(void){
    DeskFile *f=NULL;
    int stage=30;
    @try{
        int status=0;
        (void)dedicatedRemote(&status);
        if(status!=-25300)return status?status:13;
        NSURL *root=documents();
        if(!root)return DESK_FOLDER;
        int rc=deskOpenRP(root.fileSystemRepresentation,&f);
        if(rc)return rc;
        stage=31;
        NSData *data=[NSData dataWithBytes:deskBytes(f) length:deskLength(f)];
        if(!data)return DESK_READ;
        NSData *canonical=remoteFields(data);
        if(!canonical)return 11;
        stage=32;
        NSDictionary *item=@{RPITEM,kSecValueData:canonical,kSecAttrAccessible:kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
        rc=SecItemAdd((__bridge const void*)item,NULL);
        if(rc)return rc==-25299?13:rc;
        if(![dedicatedRemote(&status) isEqual:canonical]||status)return 12;
        return deskRemoveImportCopy(f)?0:20;
    }@catch(...){return stage;}
    @finally{deskEnd(f);}
}
NSString *deskRPMessage(int code){
    switch(code){
        case 0:return @"已保存 RP 并清除导入副本。请手动读取，核对连接和线路。";
        case 20:return @"已保存 RP，请手动移走 Import 里的副本，再读取本机配置。";
        case DESK_FOLDER:return @"D01  无法打开本机 Import 文件夹。";
        case DESK_EMPTY:return @"D02  请将这台 iPhone 的远程配对副本放入 IPCC Desk → Import。";
        case DESK_MULTIPLE:return @"D03  Import 中请只保留一份远程配对文件副本。";
        case DESK_INVALID:return @"D04  请复制普通文件，不能使用文件夹或链接。";
        case DESK_SIZE:return @"D05  文件大小异常，请核对本机远程配对文件。";
        case DESK_READ:return @"D06  无法完整读取，请等文件复制完成。";
        case 11:return @"D11  无法识别远程配对。请使用本机的 RP 或含 RP 的组合文件。";
        case 12:return @"D12  钥匙串回读失败，导入副本已保留。";
        case 13:return @"D13  已有单独保存的 RP，本次未覆盖。";
        case 30:case 31:case 32:return fmt(@"D%d  导入中断。只需反馈编号，切勿发送配对文件。",code);
        default:return @"D40  无法访问钥匙串。请解锁手机并检查签名，导入副本已保留。";
    }
}
