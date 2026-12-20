#include "Inbox.h"
#include <sys/types.h>
#include <sys/stat.h>
#include <dirent.h>
#include <fcntl.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#define LIMIT 131072
#define DIRECTORY (O_RDONLY|O_NOFOLLOW|O_DIRECTORY|O_CLOEXEC)
struct DeskFile {
    int fd, dir;
    struct stat st;
    char *name;
    unsigned long n;
    unsigned char data[LIMIT+1];
};
static int folder(const char *docs) {
    if (!docs || !*docs) return -1;
    int d=open(docs,DIRECTORY);
    if(d<0)return -1;
    int f=-1;
    if(!mkdirat(d,"Import",0700)||errno==EEXIST) f=openat(d,"Import",DIRECTORY);
    close(d);
    return f;
}
int deskPrepare(const char *docs) {
    int dir=folder(docs); if(dir<0)return DESK_FOLDER;
    close(dir);return 0;
}
void deskEnd(DeskFile *f){
    if(!f)return;
    if(f->fd>=0)close(f->fd);
    if(f->dir>=0)close(f->dir);
    free(f->name);
    volatile unsigned char *p=f->data;
    for(unsigned long i=0;i<sizeof(f->data);i++)p[i]=0;
    free(f);
}
static int one(DeskFile *f){
    int fd=dup(f->dir); if(fd<0)return DESK_FOLDER;
    DIR *list=fdopendir(fd);
    if(!list){close(fd);return DESK_FOLDER;}
    int rc=DESK_EMPTY;
    for(;;){
        errno=0;
        struct dirent *entry=readdir(list);
        if(!entry){if(errno)rc=DESK_READ;break;}
        if(entry->d_name[0]=='.')continue;
        if(f->name){rc=DESK_MULTIPLE;break;}
        f->name=strdup(entry->d_name);
        if(!f->name){rc=DESK_READ;break;}
        rc=0;
    }
    closedir(list);return rc;
}
static int same(const struct stat *a,const struct stat *b){
    return a->st_ino==b->st_ino&&a->st_dev==b->st_dev&&a->st_size==b->st_size&&
        S_ISREG(b->st_mode)&&b->st_nlink==1&&a->st_mtime==b->st_mtime&&a->st_ctime==b->st_ctime;
}
static int load(DeskFile *f,off_t minimum){
    struct stat s;
    if(fstatat(f->dir,f->name,&s,AT_SYMLINK_NOFOLLOW)||!S_ISREG(s.st_mode)||s.st_nlink!=1)return DESK_INVALID;
    if(s.st_size<minimum||s.st_size>LIMIT)return DESK_SIZE;
    f->fd=openat(f->dir,f->name,O_RDONLY|O_NONBLOCK|O_NOFOLLOW|O_CLOEXEC);
    if(f->fd<0||fstat(f->fd,&f->st)||!same(&s,&f->st))return DESK_READ;
    while(f->n<=LIMIT){
        ssize_t count=read(f->fd,f->data+f->n,sizeof(f->data)-f->n);
        if(count<0){if(errno==EINTR)continue;return DESK_READ;}
        if(!count)break;
        f->n+=(unsigned long)count;
    }
    if(f->n!=(unsigned long)f->st.st_size||fstat(f->fd,&s)||!same(&f->st,&s))return DESK_READ;
    return 0;
}
static int openCopy(const char *docs,DeskFile **out,off_t minimum){
    if(!out)return DESK_READ;
    *out=NULL;
    DeskFile *f=calloc(1,sizeof(*f)); if(!f)return DESK_READ;
    f->fd=-1;f->dir=folder(docs);
    int rc=f->dir<0 ? DESK_FOLDER : one(f);
    if(!rc)rc=load(f,minimum);
    if(rc){deskEnd(f);return rc;}
    *out=f;return 0;
}
int deskOpen(const char *docs,DeskFile **out){return openCopy(docs,out,512);}
// Remote-pairing records, especially the binary plist format, can be <512 bytes.
int deskOpenRP(const char *docs,DeskFile **out){return openCopy(docs,out,100);}
const void *deskBytes(DeskFile *f){return f?f->data:NULL;}
unsigned long deskLength(DeskFile *f){return f?f->n:0;}
// Only on the explicit import-and-clear action after successful Keychain readback.
int deskRemoveImportCopy(DeskFile *f){
    struct stat s;
    if(!f||!f->name||f->fd<0||lseek(f->fd,0,SEEK_SET)!=0)return 0;
    unsigned char check[4096];
    for(unsigned long i=0;i<f->n;){
        ssize_t n=read(f->fd,check,sizeof(check));
        if(n<=0||(unsigned long)n>f->n-i||memcmp(f->data+i,check,(unsigned long)n))return 0;
        i+=(unsigned long)n;
    }
    if(fstatat(f->dir,f->name,&s,AT_SYMLINK_NOFOLLOW)||!same(&f->st,&s))return 0;
    return unlinkat(f->dir,f->name,0)==0;
}
// Place the bundled, non-personal local-only profile next to Import. Never replace a user's file.
int deskWriteConfig(const char *docs,const void *data,unsigned long len){
    if(!docs||!data||len==0||len>1024)return 0;
    int dir=open(docs,DIRECTORY);if(dir<0)return 0;
    const char *name="Pocket03.conf";
    int fd=openat(dir,name,O_WRONLY|O_CLOEXEC|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
    int ok=0;
    if(fd>=0) {
        ok=write(fd,data,len)==(ssize_t)len;
        if(close(fd))ok=0;
    }else if(errno==EEXIST){
        struct stat s;
        if(!fstatat(dir,name,&s,AT_SYMLINK_NOFOLLOW)&&S_ISREG(s.st_mode)&&s.st_size==(off_t)len&&s.st_nlink==1){
            fd=openat(dir,name,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
            if(fd>=0){
                unsigned char b[1025];
                ok=read(fd,b,sizeof(b))==(ssize_t)len&&!memcmp(b,data,len);
                close(fd);
            }
        }
    }
    close(dir);return ok;
}
