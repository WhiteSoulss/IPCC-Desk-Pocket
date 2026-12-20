// Public iOS framework declarations for arm64 builds without SDK headers.
typedef _Bool BOOL;
typedef unsigned long NSUInteger;
typedef struct { double latitude, longitude; } Coordinate;
#include "Root.h"
@interface NSString : NSObject
- (BOOL)isEqualToString:(NSString *)s;
@end
@interface NSLocale : NSObject
+ (instancetype)localeWithLocaleIdentifier:(NSString *)s;
@end
@interface NSDate : NSObject
- (double)timeIntervalSinceNow;
- (double)timeIntervalSinceDate:(NSDate *)d;
@end
@interface NSArray : NSObject
- (NSUInteger)count;
- (id)lastObject;
@end
@interface NSThread : NSObject
+ (BOOL)isMainThread;
@end
@interface NSOperationQueue : NSObject
+ (instancetype)mainQueue;
- (void)addOperationWithBlock:(void (^)(void))block;
@end
@interface NSTimer : NSObject
+ (instancetype)scheduledTimerWithTimeInterval:(double)sec repeats:(BOOL)repeats block:(void (^)(NSTimer *))block;
- (void)invalidate;
@end
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)addObserver:(id)observer selector:(SEL)selector name:(NSString *)name object:(id)obj;
- (void)removeObserver:(id)observer name:(NSString *)name object:(id)obj;
@end
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
- (long)applicationState;
@end
extern NSString *const UIApplicationDidEnterBackgroundNotification;
extern NSString *const UIApplicationDidBecomeActiveNotification;

@interface CLLocation : NSObject
- (Coordinate)coordinate;
- (double)horizontalAccuracy;
- (NSDate *)timestamp;
- (double)distanceFromLocation:(CLLocation *)other;
@end
@interface CLLocationManager : NSObject
- (void)setDelegate:(id)obj;
- (void)setDesiredAccuracy:(double)meters;
- (int)authorizationStatus;
- (long)accuracyAuthorization;
- (void)requestWhenInUseAuthorization;
- (void)requestLocation;
- (void)stopUpdatingLocation;
@end
@interface CLPlacemark : NSObject
- (NSString *)ISOcountryCode;
- (NSString *)locality;
@end
@class NSError;
@interface CLGeocoder : NSObject
- (void)reverseGeocodeLocation:(CLLocation *)fix preferredLocale:(NSLocale *)locale
           completionHandler:(void (^)(NSArray *, NSError *))handler;
- (void)cancelGeocode;
@end
#import "Area.h"

#include "Zone.h"
static BOOL recent(CLLocation *fix, double seconds) {
    NSDate *t=[fix timestamp];
    double age=-[t timeIntervalSinceNow];
    return t && age>=-1 && age<=seconds;
}

static BOOL usable(CLLocation *fix) {
    double a=[fix horizontalAccuracy];
    Coordinate p=[fix coordinate];
    // Reject obviously unrelated coordinates before requesting a placemark.
    return recent(fix,10) && eligibleFix(p,a);
}

static int classify(CLPlacemark *place) {
    NSString *iso=[place ISOcountryCode];
    if ([iso isEqualToString:@"HK"]) return 1;
    if (![iso isEqualToString:@"CN"]) return 0;
    NSString *city=[place locality];
    if ([city isEqualToString:@"深圳市"] || [city isEqualToString:@"深圳"] ||
        [city isEqualToString:@"Shenzhen"]) return 2;
    return 0;
}

static BOOL active(void) {
    return [[UIApplication sharedApplication] applicationState]==0;
}

@implementation TripArea {
    CLLocationManager *_manager;
    CLGeocoder *_coder;
    NSTimer *_deadline, *_pause;
    CLLocation *_first;
    void (^_reply)(int);
    int _area;
    BOOL _prompted, _requesting;
}
- (void)cancel {
    if (![NSThread isMainThread]) {
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{ [self cancel]; }];
        return;
    }
    _reply=0;
    NSNotificationCenter *bus=[NSNotificationCenter defaultCenter];
    [bus removeObserver:self name:UIApplicationDidEnterBackgroundNotification object:0];
    [bus removeObserver:self name:UIApplicationDidBecomeActiveNotification object:0];
    [_deadline invalidate]; _deadline=0;
    [_pause invalidate]; _pause=0;
    [_manager setDelegate:0]; [_manager stopUpdatingLocation]; _manager=0;
    [_coder cancelGeocode]; _coder=0;
    _area=0; _first=0; _prompted=0; _requesting=0;
}

- (void)finish:(int)value {
    void (^reply)(int)=_reply;
    [self cancel];
    if (reply) reply(value);
}

- (void)backgrounded:(id)note { [self finish:0]; }
- (void)activated:(id)note { [self advance]; }

- (BOOL)allowed {
    int a=[_manager authorizationStatus];
    return active() && (a==3 || a==4) && [_manager accuracyAuthorization]==0;
}

- (void)advance {
    if (!_reply || !active()) return;
    if ([_manager authorizationStatus]==0) {
        if (!_prompted) {
            _prompted=1;
            [_manager requestWhenInUseAuthorization];
        }
        return;
    }
    if (![self allowed]) { [self finish:0]; return; }
    if (_requesting || _coder || _pause) return;
    _requesting=1;
    [_manager requestLocation];
}

- (void)check:(void (^)(int))reply {
    if (![NSThread isMainThread]) {
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{ [self check:reply]; }];
        return;
    }
    [self cancel];
    if (!reply) return;
    _reply=reply;
    if ([[UIApplication sharedApplication] applicationState]==2) { [self finish:0]; return; }
    NSNotificationCenter *bus=[NSNotificationCenter defaultCenter];
    [bus addObserver:self selector:@selector(backgrounded:) name:UIApplicationDidEnterBackgroundNotification object:0];
    [bus addObserver:self selector:@selector(activated:) name:UIApplicationDidBecomeActiveNotification object:0];
    _deadline=[NSTimer scheduledTimerWithTimeInterval:50 repeats:0 block:^(NSTimer *timer) {
        if (self->_deadline==timer) [self finish:0];
    }];
    _manager=[CLLocationManager new];
    [_manager setDesiredAccuracy:10];
    [_manager setDelegate:self];
    [self advance];
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    if (_manager==manager) [self advance];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if (_manager==manager && _requesting) [self finish:0];
}

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray *)locations {
    if (_manager!=manager || !_requesting || !_reply) return;
    _requesting=0;
    CLLocation *fix=[locations lastObject];
    if (![self allowed] || !fix || !usable(fix)) { [self finish:0]; return; }
    if (_first) {
        double dt=[[fix timestamp] timeIntervalSinceDate:[_first timestamp]];
        double d=[fix distanceFromLocation:_first];
        if (!stableFixes(dt,d,[_first horizontalAccuracy],[fix horizontalAccuracy])) {
            [self finish:0]; return;
        }
    }
    _coder=[CLGeocoder new];
    // Serialize the two system lookups. They may need network access.
    // An old manager cannot complete a replacement check.
    [_coder reverseGeocodeLocation:fix preferredLocale:[NSLocale localeWithLocaleIdentifier:@"zh_Hans_CN"]
        completionHandler:^(NSArray *places, NSError *error) {
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{
            if (manager!=self->_manager || !self->_reply) return;
            self->_coder=0;
            int result=(!error && [places count]==1) ? classify([places lastObject]) : 0;
            if (!result || ![self allowed] || !recent(fix,17)) { [self finish:0]; return; }
            if (self->_first) {
                [self finish:verifiedArea(self->_area,result,recent(self->_first,40))];
                return;
            }
            self->_first=fix;
            self->_area=result;
            self->_pause=[NSTimer scheduledTimerWithTimeInterval:6.5 repeats:0 block:^(NSTimer *timer) {
                if (self->_pause!=timer) return;
                self->_pause=0;
                [self advance];
            }];
        }];
    }];
}
@end
