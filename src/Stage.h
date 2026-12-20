#pragma once
#include "Ffi.h"
// This layer knows about local AFC file transfer only. No installer and no arbitrary directories.
typedef struct {
    const char *name;
    const unsigned char *bytes;
    unsigned long size;
} StageItem;
typedef struct {
    int step,index,code,sub,io;
} StageError;
typedef struct {
    char path[128];
    int created;
    StageError error;
} StageRun;
typedef struct {
    int code,sub;
    const char *message;
} StageServiceError;
typedef struct {
    unsigned long size,blocks;
    long long creation,modified;
    char *nlink,*type,*link;
} StageFileInfo;
extern Failure afc_get_file_info(Handle,const char *,StageFileInfo *);
extern void afc_file_info_free(StageFileInfo *);
extern Failure afc_file_read(Handle,unsigned char **,unsigned long,unsigned long *);
extern void afc_file_read_data_free(unsigned char *,unsigned long);
StageError stageError(Failure e,int step,int index);
int pocketStage(StageRun *run,Handle afc,const char *uuid,const char *selector,
                const StageItem *items,int count,int (*active)(void *),void *context,void (*mark)(int));
int pocketRemove(StageRun *run,Handle afc);
