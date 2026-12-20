#pragma once
#include "Base.h"
BOOL deskPrepareInbox(void);
int deskImportConfirmed(void);
NSString *deskImportMessage(int rc);
BOOL deskPrepareProfile(void);
BOOL deskAltExists(void);
NSData *deskAltRecord(void);
int deskImportAlt(void);
BOOL deskRemoveAlt(void);
NSString *deskAltMessage(int code);
BOOL deskRPExternal(void);
BOOL deskRPExists(void);
NSData *deskRPRecord(void);
int deskImportRP(void);
BOOL deskRemoveRP(void);
NSString *deskRPMessage(int code);
