#pragma once
// A local, bounded transfer gate. The caller owns this handle until deskEnd.
typedef struct DeskFile DeskFile;
enum { DESK_FOLDER = 1, DESK_EMPTY, DESK_MULTIPLE, DESK_INVALID, DESK_SIZE, DESK_READ };
int deskPrepare(const char *docs);
int deskOpen(const char *docs, DeskFile **out);
int deskOpenRP(const char *docs, DeskFile **out);
const void *deskBytes(DeskFile *);
unsigned long deskLength(DeskFile *);
int deskRemoveImportCopy(DeskFile *);
void deskEnd(DeskFile *);
int deskWriteConfig(const char *docs,const void *data,unsigned long len);
