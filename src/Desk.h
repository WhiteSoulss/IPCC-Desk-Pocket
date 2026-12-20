#pragma once
#include "Base.h"
extern int startLocalService(void);
extern void endLocalService(void);
// All device calls run on one background worker. No arbitrary targets or packages.
@interface IPCCDeskReadStatus : NSObject
@property int carrier;
@property BOOL submitted;
@property(copy) NSString *note;
@property(copy) NSString *line;
@property(copy) NSString *finger;
@property int profile;
@end
enum { DESK_FILE_PROBE = -1 };
extern IPCCDeskReadStatus *runDesk(int target, NSString *expected, BOOL automatic, int expectedProfile, int checkedMode, BOOL voiceConfirmed, BOOL(^active)(void));
extern BOOL localTunnel(void);
extern int localPath(void);
extern NSString *pathDescription(int mode);
extern int deskCheckWG(int (*keepGoing)(void *),void *context);
extern BOOL keyExists(void);
extern BOOL deskDuplicate(NSData *d);
extern NSData *deskPrimaryRecord(void);
extern int savePair(NSData *d);
extern BOOL forgetPair(void);
extern int deskNetPrepare(void);
extern int deskPairGuard(NSData *record);
extern BOOL deskMark(int code);
extern int deskLast(void);
extern NSString *deskEvent(int code);
extern IPCCDeskReadStatus *checkOnly(BOOL(^active)(void));
extern BOOL deskPackagesReady(void);

extern BOOL deskApprovedRoute(void);
extern int deskCurrentRoute(void);
