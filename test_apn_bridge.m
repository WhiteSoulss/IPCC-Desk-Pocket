// macOS, Foundation only. No device, filesystem defaults, tunnel or credentials.
// Compile the actual Objective-C coordinator against an in-memory mock service.
#include "src/Base.h"
#include <assert.h>
@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)v forKey:(id)key;
- (void)removeObjectForKey:(id)key;
@end
@interface NSNumber (Test)
+ (NSNumber*)numberWithLong:(long)n;
+ (NSNumber*)numberWithDouble:(double)n;
- (long)longValue;
- (double)doubleValue;
@end
// The class cluster's concrete instance inherits these test-only selectors.
@interface NSMutableDictionary (Test)
- (NSString*)stringForKey:(id)key;
- (BOOL)synchronize;
- (I)integerForKey:(NSString*)key;
- (double)doubleForKey:(NSString*)key;
- (void)setInteger:(I)x forKey:(NSString*)key;
- (void)setDouble:(double)x forKey:(NSString*)key;
@end
@implementation NSMutableDictionary (Test)
- (NSString*)stringForKey:(id)key{return self[key];}
- (BOOL)synchronize{return YES;}
- (I)integerForKey:(NSString*)key{return [self[key] longValue];}
- (double)doubleForKey:(NSString*)key{return [self[key] doubleValue];}
- (void)setInteger:(I)x forKey:(NSString*)key{[self setObject:@(x) forKey:key];}
- (void)setDouble:(double)x forKey:(NSString*)key{[self setObject:@(x) forKey:key];}
@end
static NSMutableDictionary *store;
#undef defs
#define defs store
#include "src/APN.m"
@implementation IPCCDeskReadStatus @end
static int route=1, calls, freed, writes, installed, tlsCount;
int deskCurrentRoute(void){return route;}
const Endpoint peer={16,2,{242,126},{10,7,0,1},{0}};
Failure lockdownd_start_service(Handle l,const char *name,unsigned short *p,_Bool *tls){
    assert(l&&!strcmp(name,"com.apple.mobile.MCInstall"));*p=1234;*tls=1;return NULL;
}
Failure idevice_new_tcp_socket(const void *addr,unsigned int size,const char *name,Handle *out){
    const Endpoint *e=addr;
    assert(size==16&&e->port[0]==4&&e->port[1]==210&&e->addr[3]==1);
    *out=&calls;return NULL;
}
Failure idevice_start_session(Handle d,Handle pair,_Bool mode){
    assert(d&&pair&&!mode);tlsCount++;return NULL;
}
void idevice_error_free(Failure err){assert(0);}
void idevice_free(Handle d){assert(d==&calls);freed++;}
int pocket_apn_run(Handle d,Handle a,Handle h,int target,int owned,int waiting,int(*guard)(void*,int),void *ctx){
    assert((d&&!a&&!h)||(!d&&a&&h));calls++;
    assert(guard(ctx,0)&&!guard(ctx,3));
    if(!target)return installed?2:1;
    if(target==2&&installed)return 2;
    if(target==2&&waiting)return 10;
    if(target==1&&!installed)return 1;
    if(target==1&&!owned){assert(!guard(ctx,1));return 8;}
    if(!guard(ctx,target))return 9;
    writes++;
    if(target==2)return 3;
    installed=0;return 4;
}
int main(void){
    @autoreleasepool{
        store=[NSMutableDictionary new];
        IPCCDeskReadStatus *s=[IPCCDeskReadStatus new];
        s.line=@"SIM 2 · 454-12";s.profile=3;s.carrier=1;
        s.finger=@"0000000000000000000000000000000000000000000000000000000000000000";
        assert(!apnFollows(s));
        apnInitialize();assert(apnPolicy()==APN_RESIDENT);
        apnChoose(APN_FOLLOW,s);
        apnArm(s,2,110,NO);assert(!apnArmed(s,110));s.carrier=2;
        assert(apnArmed(s,110)&&!apnArmed(s,10));
        route=3;assert(!apnArmed(s,110));route=1;
        BOOL (^ok)(void)=^BOOL{return YES;};
        BOOL (^bad)(void)=^BOOL{return NO;};
        deskAPN(&calls,&calls,NULL,NULL,s,APN_CONFIRMED,2,ok,bad);
        assert(!calls&&!writes&&freed==1);
        deskAPN(&calls,&calls,NULL,NULL,s,APN_CONFIRMED,2,ok,ok);
        assert(calls==1&&writes==1&&freed==2&&tlsCount==2);
        assert(eq(apnBinding(s),[defs stringForKey:@"apn.owner"]));
        deskAPN(&calls,&calls,NULL,NULL,s,APN_MANUAL,2,ok,ok);
        assert(writes==1&&calls==2);
        installed=1;
        deskAPN(&calls,NULL,&calls,&calls,s,APN_STATUS,0,ok,ok);
        assert(calls==3&&writes==1&&![defs doubleForKey:@"apn.prompt"]);
        s.carrier=1;s.line=@"SIM 1 · 454-12";
        assert(!apnFollows(s));
        deskAPN(&calls,NULL,&calls,&calls,s,APN_MANUAL,1,ok,ok);
        assert(writes==1&&installed);
        s.line=@"SIM 2 · 454-12";
        [defs setInteger:2 forKey:@"pending"];
        deskAPN(&calls,NULL,&calls,&calls,s,APN_MANUAL,1,^BOOL{return ![defs integerForKey:@"pending"];},ok);
        assert(writes==1&&installed);
        [defs removeObjectForKey:@"pending"];
        deskAPN(&calls,NULL,&calls,&calls,s,APN_MANUAL,1,ok,ok);
        assert(writes==2&&!installed&&![defs stringForKey:@"apn.owner"]);
        apnDisable();assert(!apnFollows(s));
        // Upgrade from 0.15.1 with old follow enabled and an install receipt.
        store=[NSMutableDictionary new];
        [defs setObject:apnBinding(s) forKey:@"apn.line"];
        [defs setObject:apnBinding(s) forKey:@"apn.owner"];
        [defs setObject:apnBinding(s) forKey:@"apn.armed"];
        [defs setInteger:1 forKey:@"pending"];
        apnInitialize();
        assert(apnPolicy()==APN_RESIDENT&&!apnFollows(s));
        assert(![defs stringForKey:@"apn.armed"]&&[defs integerForKey:@"pending"]==1);
        assert(eq(apnBinding(s),[defs stringForKey:@"apn.owner"]));
        [defs removeObjectForKey:@"pending"];
        installed=1;calls=0;writes=0;
        // Real post-switch coordinator. Both regions must be inspect-only.
        for(int i=0;i<6;i++){
            int target=3-s.carrier;
            apnArm(s,target,110,NO);s.carrier=target;
            [defs setDouble:now() forKey:@"lastTry"];
            deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,target,ok,ok);
            assert(installed&&writes==0&&calls==i+1);
            assert([defs integerForKey:@"apn.status"]==APN_PRESENT);
            assert(apnCurrent(s,now())&&!apnCurrent(s,now()+122));
            assert(!apnArmed(s,110));
        }
        // Missing in mainland: notify only. No install unless explicitly requested.
        installed=0;apnArm(s,2,110,NO);s.carrier=2;
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,2,ok,ok);
        assert(!writes&&calls==7&&[defs integerForKey:@"apn.status"]==APN_ABSENT);
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_MANUAL,2,ok,ok);
        assert(writes==1&&[defs integerForKey:@"apn.status"]==APN_WAITING);
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_MANUAL,2,ok,ok);
        assert(writes==1&&[defs integerForKey:@"apn.status"]==APN_WAITING);
        installed=1;
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_STATUS,0,ok,ok);
        assert(writes==1&&[defs integerForKey:@"apn.status"]==APN_PRESENT);
        // Recovery must have a fresh explicit authorization on the same route.
        apnArm(s,1,110,YES);s.carrier=1;
        deskSyncAPN(&calls,&calls,NULL,NULL,s,10,APN_CONFIRMED,1,ok,ok);
        assert(installed&&writes==1);
        apnArm(s,1,110,YES);
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,1,ok,bad);
        assert(installed&&writes==1&&[defs integerForKey:@"apn.status"]==APN_FAILED);
        apnArm(s,1,110,YES);
        [defs setInteger:1 forKey:@"pending"];
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,1,ok,ok);
        assert(installed&&writes==1);
        [defs removeObjectForKey:@"pending"];
        apnArm(s,1,110,YES);
        [defs setDouble:now()-121 forKey:@"lastTry"];
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,1,ok,ok);
        assert(installed&&writes==1);
        [defs setDouble:now() forKey:@"lastTry"];
        apnArm(s,1,110,YES);apnInitialize();
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,1,ok,ok);
        assert(installed&&writes==1);
        apnArm(s,1,110,YES);
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,1,ok,ok);
        assert(!installed&&writes==2&&[defs integerForKey:@"apn.status"]==APN_ABSENT);
        // Follow persists after relaunch but cannot be replayed on a different slot.
        apnChoose(APN_FOLLOW,s);apnInitialize();
        assert(apnFollows(s));
        apnArm(s,2,110,NO);s.carrier=2;
        deskSyncAPN(&calls,NULL,&calls,&calls,s,110,APN_CONFIRMED,2,ok,ok);
        assert(writes==3&&[defs integerForKey:@"apn.status"]==APN_WAITING);
        installed=1;apnArm(s,1,110,NO);s.carrier=1;s.line=@"SIM 1 · 454-12";
        deskSyncAPN(&calls,NULL,&calls,&calls,s,110,APN_CONFIRMED,1,ok,ok);
        assert(writes==3&&installed);
        s.line=@"SIM 2 · 454-12";apnArm(s,1,110,NO);
        deskSyncAPN(&calls,NULL,&calls,&calls,s,110,APN_CONFIRMED,1,ok,ok);
        assert(writes==4&&!installed);
        // Off means no MCInstall session even if a stale action arrives.
        apnArm(s,2,110,NO);
        apnChoose(APN_OFF,nil);apnInitialize();
        int before=calls;s.carrier=2;
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_CONFIRMED,2,ok,ok);
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_MANUAL,2,ok,ok);
        deskSyncAPN(&calls,&calls,NULL,NULL,s,110,APN_STATUS,0,ok,ok);
        assert(apnPolicy()==APN_OFF&&calls==before&&writes==4);

    }
    return 0;
}
