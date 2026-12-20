#pragma once
#include "Services.h"
// One active, paired-operation heartbeat. Does not pair or change device settings.
typedef struct PocketPulse PocketPulse;
extern Failure heartbeat_new(Handle,Handle *);
extern Failure heartbeat_get_marco(Handle,unsigned long long,unsigned long long *);
extern Failure heartbeat_send_polo(Handle);
extern void heartbeat_client_free(Handle);
StageError pocketHeartbeatService(const PairedSession *,Handle *);
StageError pocketPulseStart(const PairedSession *,PocketPulse **);
StageError pocketPulseError(const PocketPulse *);
void pocketPulseEnd(PocketPulse **);
