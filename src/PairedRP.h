#pragma once
#include "Services.h"

// One authenticated tunnel per foreground operation. Keep all three handles
// alive until the caller has released its AFC and installer clients.
typedef struct {Handle adapter,handshake,ld;} DeskRP;
int deskRPParse(const unsigned char *bytes,unsigned long n);
StageError deskRPLogin(DeskRP *out,const unsigned char *bytes,unsigned long n,
                       int (*active)(void*),void *ctx,void (*mark)(int));
void deskRPLogout(DeskRP *s);
StageError deskRPFiles(DeskRP *s,Handle *out,int (*active)(void*),void *ctx,void (*mark)(int));
StageError deskRPInstaller(DeskRP *s,Handle *out,int (*active)(void*),void *ctx,void (*mark)(int));
