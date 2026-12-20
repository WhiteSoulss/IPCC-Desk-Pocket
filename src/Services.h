#pragma once
#include "Stage.h"
// The only destination is the paired device reached via the existing local route.
typedef struct { unsigned char len,family,port[2],addr[4],pad[8]; } Endpoint;
typedef struct { char *model; unsigned long total,available,block; } FileServiceInfo;
typedef struct {
    Handle lockdown,pair;
    int (*active)(void *);
    void *context;
    void (*mark)(int);
} PairedSession;
extern const Endpoint peer;
extern Failure lockdownd_start_service(Handle,const char *,unsigned short *,_Bool *);
extern Failure idevice_new_tcp_socket(const void *,unsigned int,const char *,Handle *);
extern Failure idevice_start_session(Handle,Handle,_Bool);
extern void idevice_free(Handle);
extern Failure afc_client_new(Handle,Handle *);
extern Failure installation_proxy_new(Handle,Handle *);
extern Failure afc_get_device_info(Handle,FileServiceInfo *);
extern void afc_device_info_free(FileServiceInfo *);
// Before any staging, a live socket must answer the pathless AFC test.
// If the test fails, *client remains NULL. On success caller owns *client.
StageError pocketFileService(const PairedSession *,Handle *client);
// Read-only. Checks only /PublicStaging, without creating, listing or writing.
StageError pocketCheckFolder(const PairedSession *,Handle client,int *missing);
// Called only after the selected package has been staged and read back.
StageError pocketInstallService(const PairedSession *,Handle *client);
