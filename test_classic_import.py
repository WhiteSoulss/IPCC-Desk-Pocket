"""macOS Foundation-only exercise of the real import and RP selection paths.
No device, real Keychain, pairing file, NSUserDefaults or network access.
"""
from pathlib import Path
import subprocess, tempfile

root = Path(__file__).parent
def section(path, start, end):
    source = (root / 'src' / path).read_text()
    a = source.index(start)
    return source[a:source.index(end, a)]

store = section('Device.m', '#define BASEITEM ', 'BOOL forgetPair(')
intake = section('Intake.m', 'int deskImportConfirmed(', '// Separate classic pairing')
inventory = section('Main.m','- (void)inventory{','- (void)viewDidLoad{')
import_flow = section('Main.m','- (void)importClassicKeepingRP:','// Switching between')
route = section('Main.m','- (void)selectRP:','    if(sender==rpManage&&rpExternal)') + '}\n'
assert 'SecItemUpdate' not in store and 'personal-remote' not in store
assert 'deskPairGuard(d)' in store and store.index('deskPairGuard(d)') < store.index('SecItemAdd(')
assert all(w not in import_flow+intake for w in ('runDesk(', 'deskRemoveRP(', 'forgetPair(', 'deskAPN(', '[self run:', 'setBool:YES forKey:@"auto"'))
assert 'useRP' in import_flow and 'apnDisable' not in import_flow
fixture = r'''
#include "src/Desk.h"
#include "src/Inbox.h"
#include <assert.h>
static NSString *const kSecClass=@"class", *const kSecClassGenericPassword=@"generic",
    *const kSecAttrService=@"service", *const kSecAttrAccount=@"account",
    *const kSecValueData=@"data", *const kSecReturnData=@"return",
    *const kSecAttrAccessible=@"access", *const kSecAttrAccessibleWhenUnlockedThisDeviceOnly=@"local";
static NSData *classic,*incoming;
static int insertions,cleared,guardError,readFail,duplicate,cleanFail;
static BOOL rpSelected,hasRP,stopped;
static int SecItemAdd(const void *q,void **unused){
    NSDictionary *d=(__bridge NSDictionary*)q;
    assert(eq(d[@"account"],@"personal-local") && eq(d[@"access"],@"local"));
    assert(eq(d[@"service"],@"net.ipccdesk.pocket.hk"));
    insertions++;
    if(classic||duplicate)return -25299;
    classic=d[@"data"];return 0;
}
static int SecItemCopyMatching(const void *q,void **out){
    assert(eq(((__bridge NSDictionary*)q)[@"account"],@"personal-local"));
    if(readFail||!classic)return -25300;
    *out=(__bridge_retained void*)classic;return 0;
}
int deskPairGuard(NSData *d){return guardError;}
@interface NSURL (TestOnly)
+ (instancetype)fileURLWithPath:(NSString*)p;
@end
static NSURL *documents(void){return [NSURL fileURLWithPath:@"/synthetic"]; }
int deskOpen(const char *docs,DeskFile **f){*f=(DeskFile*)&cleared;return incoming?0:DESK_EMPTY;}
const void *deskBytes(DeskFile *f){return incoming.bytes;}
U deskLength(DeskFile *f){return incoming.length;}
int deskRemoveImportCopy(DeskFile *f){if(cleanFail)return 0;cleared++;return 1;}
void deskEnd(DeskFile *f){}
'''
mockui = r'''
static BOOL deskRPExternal(void){return hasRP;}
static BOOL deskRPExists(void){return hasRP;}
static BOOL deskAltExists(void){return NO;}
static BOOL front(void){return YES;}
static void apnDisable(void){}
@interface Mock:NSObject
@property(copy) NSString *text;
+ (BOOL)boolForKey:(NSString*)key;
+ (void)setBool:(BOOL)x forKey:(NSString*)key;
+ (I)integerForKey:(NSString*)key;
+ (BOOL)synchronize;
+ (id)mainQueue;
+ (void)addOperationWithBlock:(void(^)(void))block;
@end
@implementation Mock
+ (BOOL)boolForKey:(NSString*)key{return eq(key,@"useRP")&&rpSelected;}
+ (void)setBool:(BOOL)x forKey:(NSString*)key{
    if(eq(key,@"useRP"))rpSelected=x;else assert(eq(key,@"useAlternate")&&!x);
}
+ (I)integerForKey:(NSString*)key{assert(eq(key,@"pending"));return 1;}
+ (BOOL)synchronize{return YES;}
+ (id)mainQueue{return self;}
+ (void)addOperationWithBlock:(void(^)(void))block{block();}
@end
#undef defs
#define defs Mock
#define NSOperationQueue Mock
#define dispatch_async(queue, ...) (__VA_ARGS__)()
static void (^acceptImport)(void);
@interface TestScreen:NSObject {
@public
    BOOL primaryReady,altReady,rpExternal,rpReady,ready,busy,locating,importing;
    U epoch;
    double lastRead;
    int testedMode,apnReadMode;
    Mock *line,*carrier,*msg;
    id result,rpBtn,pairBtn,rpManage;
}
@end
@implementation TestScreen
- (void)paint{}
- (void)stopAuto{stopped=YES;}
- (void)dialog:(NSString*)title body:(NSString*)body accept:(NSString*)ok next:(void(^)(void))next{
    assert(eq(ok,@"导入传统配对"));acceptImport=[next copy];
}
'''
exercise = r'''
@end
int main(int argc,const char **argv){
    @autoreleasepool{
        assert(argc==2);
        incoming=[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        assert(incoming.length>512&&!classic);
        TestScreen *screen=[TestScreen new];
        screen->rpBtn=[Mock new];screen->pairBtn=[Mock new];
        screen->msg=[Mock new];screen->carrier=[Mock new];
        hasRP=YES;[screen inventory];
        assert(screen->ready&&screen->rpReady&&!screen->primaryReady&&rpSelected);
        // Cancel, then invalidate a different prompt by losing foreground.
        [screen rpTapped:screen->rpBtn];assert(acceptImport);acceptImport=nil;
        assert(!insertions&&!stopped&&!cleared&&rpSelected);
        [screen rpTapped:screen->rpBtn];screen->epoch++;acceptImport();
        assert(!insertions&&!stopped&&!cleared&&rpSelected);
        guardError=2;
        [screen ipccImportLocal:screen->pairBtn];acceptImport();
        assert(stopped&&!insertions&&!cleared&&rpSelected&&[screen->msg.text hasPrefix:@"P42"]);
        guardError=0;duplicate=1;
        [screen rpTapped:screen->rpBtn];acceptImport();
        assert(insertions==1&&!cleared&&rpSelected&&[screen->msg.text hasPrefix:@"P13"]);
        duplicate=0;readFail=1;
        assert(deskImportConfirmed()==12&&insertions==2&&!cleared&&rpSelected);
        classic=nil;readFail=0;cleanFail=1;
        assert(deskImportConfirmed()==20&&!cleared&&rpSelected);
        classic=nil;cleanFail=0;
        [screen rpTapped:screen->rpBtn];acceptImport();
        assert(cleared==1&&insertions==4&&[incoming isEqual:classic]);
        assert(rpSelected&&screen->rpReady&&screen->primaryReady&&!screen->busy);
        assert(eq(screen->carrier.text,@"上次提交待确认"));
        assert(deskImportConfirmed()==13&&insertions==4&&cleared==1);
        [screen rpTapped:screen->rpBtn];
        assert(!rpSelected&&hasRP&&screen->rpReady&&screen->primaryReady);
        [screen selectRP:YES message:@"back"];assert(rpSelected&&hasRP&&classic);
        // Preserve the first-run flow for users without any saved records.
        classic=nil;hasRP=NO;[screen inventory];
        assert(!screen->ready);
        [screen ipccImportLocal:screen->pairBtn];
        assert(!rpSelected&&screen->primaryReady&&cleared==2);
    }
    return 0;
}
'''
with tempfile.TemporaryDirectory() as temp:
    import plistlib
    tmp = Path(temp)
    data = tmp/'synthetic.plist'
    data.write_bytes(plistlib.dumps(dict(HostID='sample', SystemBUID='test',
        HostCertificate=b'x'*1000, HostPrivateKey=b'synthetic')))
    src = tmp/'check.m'
    src.write_text('\n'.join([fixture, store, intake, mockui, inventory, import_flow, route, exercise]))
    run = tmp/'check'
    subprocess.run(['cc','-Wall','-Werror','-fobjc-arc','-fblocks','-O2','-I',str(root.resolve()),
                    str(src),'-framework','Foundation','-o',str(run)],check=True)
    subprocess.run([str(run),str(data)],check=True)
print('PASS primary import while RP-only, cancellation, foreground change, certificate error, duplicate, readback, cleanup, explicit switch and fresh install')
