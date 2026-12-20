#pragma once
#include "Services.h"
// Only the paired session. Never starts a file, installation or heartbeat service.
// provider is optional: the QueryType path uses a single direct local socket.
typedef struct {Handle provider,ld,pair;} DeskLogin;
extern Failure idevice_get_type(Handle,char **);
extern void idevice_string_free(char *);
extern Failure lockdownd_new(Handle,Handle *);
#ifdef DESK_TEST_LOGIN
void deskLoginResetForTest(void);
#endif
void deskLogout(DeskLogin *s);
StageError deskLogin(DeskLogin *out,const unsigned char *data,unsigned long n,
                     int allowRetry,int (*active)(void*),void *ctx,void (*mark)(int),
                     void (*delay)(void),int *retried);
