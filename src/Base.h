#pragma once
typedef signed long I;
typedef unsigned long U;
typedef _Bool BOOL;
#define YES ((_Bool)1)
#define NO ((_Bool)0)
#define nil ((id)0)
#define NULL ((void*)0)
typedef struct {double x,y;} Point;
typedef struct {double width,height;} Size;
typedef struct {Point origin; Size size;} Rect;
typedef struct {double top,left,bottom,right;} Insets;
@class NSString, NSData, NSDictionary, NSURL, NSArray, NSError, NSDate;
#include "Root.h"
@interface NSString : NSObject
@property(readonly) U length;
@property(readonly) const char *UTF8String;
+ (instancetype)stringWithUTF8String:(const char*)s;
+ (instancetype)stringWithFormat:(NSString*)s,...;
- (BOOL)isEqualToString:(NSString*)s; - (BOOL)hasPrefix:(NSString*)s;
- (BOOL)hasSuffix:(NSString*)s; - (NSString*)substringToIndex:(U)n;
- (NSString*)stringByAppendingString:(NSString*)s;
- (NSString*)stringByAppendingPathComponent:(NSString*)s;
- (NSData*)dataUsingEncoding:(U)encoding;
- (NSString*)uppercaseString;
@end
@interface NSData : NSObject
@property(readonly) const void *bytes; @property(readonly) U length;
+ (instancetype)dataWithBytes:(const void*)p length:(U)n;
+ (instancetype)dataWithContentsOfFile:(NSString*)s;
@end
@interface NSDictionary : NSObject
@property(readonly) U count;
+ (instancetype)dictionaryWithObjects:(const id[])o forKeys:(const id[])k count:(U)n;
- (id)objectForKeyedSubscript:(id)key; - (NSArray*)allKeys;
@end
@interface NSArray : NSObject
+ (instancetype)arrayWithObjects:(const id[])objects count:(U)count;
@property(readonly) U count;
+ (instancetype)arrayWithObjects:(const id[])a count:(U)n;
- (id)objectAtIndexedSubscript:(U)n;
@end
@interface NSNumber : NSObject
- (unsigned long long)unsignedLongLongValue;
+ (NSNumber*)numberWithBool:(BOOL)b;
+ (NSNumber*)numberWithInt:(int)n;
@end
@interface NSPropertyListSerialization : NSObject
+ (id)propertyListWithData:(NSData*)d options:(U)o format:(U*)f error:(NSError**)err;
@end
@interface NSBundle : NSObject
+ (NSBundle*)mainBundle;
- (NSString*)pathForResource:(NSString*)name ofType:(NSString*)type;
@end
@interface NSUUID : NSObject
+ (NSUUID*)UUID;
- (NSString*)UUIDString;
@end
@interface NSUserDefaults : NSObject
+ (instancetype)standardUserDefaults;
- (BOOL)boolForKey:(NSString*)s; - (void)setBool:(BOOL)b forKey:(NSString*)s;
- (void)setObject:(id)o forKey:(NSString*)s; - (NSString*)stringForKey:(NSString*)s;
- (void)removeObjectForKey:(NSString*)s;
- (I)integerForKey:(NSString*)s; - (void)setInteger:(I)x forKey:(NSString*)s;
- (double)doubleForKey:(NSString*)k; - (void)setDouble:(double)d forKey:(NSString*)s;
- (BOOL)synchronize;
@end
@interface NSDate : NSObject
+ (instancetype)date;
- (double)timeIntervalSince1970;
@end
@interface NSURL : NSObject
@property(readonly) const char *fileSystemRepresentation;
- (NSURL*)URLByAppendingPathComponent:(NSString*)component isDirectory:(BOOL)isDirectory;
- (BOOL)setResourceValue:(id)value forKey:(NSString*)key error:(NSError**)error;
@end
extern NSString *const NSURLIsExcludedFromBackupKey;
@interface NSFileManager : NSObject
+ (instancetype)defaultManager;
- (NSURL*)URLForDirectory:(U)directory inDomain:(U)domain appropriateForURL:(NSURL*)url create:(BOOL)create error:(NSError**)error;
@end
@interface NSOperationQueue:NSObject
+ (instancetype)mainQueue;
- (void)addOperationWithBlock:(void(^)(void))f;
@end
extern void dispatch_async(void*,void(^)(void));
extern void *dispatch_get_global_queue(long,unsigned long);
extern unsigned char *CC_SHA256(const void *,unsigned int,unsigned char *);
extern int strcmp(const char*,const char*);
extern int strncmp(const char*,const char*,U);
extern U strlen(const char*);
extern int snprintf(char*,U,const char*,...);
static inline double now(void){return [[NSDate date] timeIntervalSince1970];}
#define defs [NSUserDefaults standardUserDefaults]
#define fmt(...) [NSString stringWithFormat:__VA_ARGS__]
#define eq(a,b) [(a) isEqual:(b)]
@interface NSThread : NSObject
- (instancetype)initWithBlock:(void(^)(void))block;
@property U stackSize;
- (void)start;
@end
@interface NSData (DeskTraceFile)
+ (instancetype)dataWithContentsOfURL:(NSURL*)url;
- (BOOL)writeToURL:(NSURL*)url atomically:(BOOL)yes;
@end
