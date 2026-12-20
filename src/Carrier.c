// Read-only: no installer, no UIKit, no object subscripting or variadic formatting.
// Children and strings from plist_ffi 0.1.6 are BORROWED. Copy before releasing
// their one root. In particular, plist_get_string_ptr does not append a NUL.
#include <string.h>
#include "Ffi.h"
#include "Carrier.h"
#include "Profiles.h"
_Static_assert(POCKET_PROFILE_COUNT>0 &&
               POCKET_PROFILE_COUNT==sizeof(pocketProfiles)/sizeof(pocketProfiles[0]),
               "Profile count must match the generated table");
enum { NODE_INT=1, NODE_STRING=3, NODE_ARRAY=4, NODE_DICT=5 };
typedef struct {
    int match,slot,carrier;
    char im[18],ic[25];
} LineData;
static void point(void (*mark)(int),int step){if(mark)mark(step);}
static Handle query(Handle ld,const char *key){
    Handle answer=NULL;
    Failure e=lockdownd_get_value(ld,key,NULL,&answer);
    if(e){idevice_error_free(e);return NULL;}
    return answer;
}
static int copyText(Handle node,char *dst,size_t size){
    if(!size)return 0;
    dst[0]=0;
    if(!node||plist_get_node_type(node)!=NODE_STRING)return 0;
    unsigned long long n=0;
    const char *s=plist_get_string_ptr(node,&n);
    if(!s||!n||n>=size)return 0;
    for(unsigned long long i=0;i<n;i++)
        if((unsigned char)s[i]<0x20||(unsigned char)s[i]>0x7e)return 0;
    memcpy(dst,s,(size_t)n);dst[n]=0;
    return 1;
}
static int scalar(Handle ld,const char *key,char *out,size_t cap){
    Handle root=query(ld,key);
    int ok=copyText(root,out,cap);
    if(root)plist_free(root);
    return ok;
}
static int numeric(Handle node,const char *text,unsigned long long num){
    if(!node)return 0;
    if(plist_get_node_type(node)==NODE_INT){
        unsigned long long value=~0ULL;
        plist_get_uint_val(node,&value);
        return value==num;
    }
    char tmp[8];
    return copyText(node,tmp,sizeof(tmp))&&!strcmp(tmp,text);
}
static void normalizeIC(char *s){
    size_t n=strlen(s);
    if(n&&(s[n-1]=='f'||s[n-1]=='F'))s[n-1]=0;
}
static int validDigits(const char *s,size_t min,size_t max){
    size_t n=strlen(s);
    if(n<min||n>max)return 0;
    for(size_t i=0;i<n;i++)if(s[i]<'0'||s[i]>'9')return 0;
    return 1;
}
static int readProfile(Handle ld){
    char product[48],board[48],build[48];
    if(!scalar(ld,"ProductType",product,sizeof(product))||
       !scalar(ld,"HardwareModel",board,sizeof(board))||
       !scalar(ld,"BuildVersion",build,sizeof(build)))return 0;
    for(size_t i=0;board[i];i++)if(board[i]>='a'&&board[i]<='z')board[i]-=32;
    int match=0;
    for(size_t i=0;i<POCKET_PROFILE_COUNT;i++){
        const PocketProfile *p=&pocketProfiles[i];
        if(strcmp(p->product,product)||strcmp(p->board,board)||strcmp(p->build,build))continue;
        if(match)return 0; // Ambiguous device, never select by carrier version alone.
        match=(int)i+1;
    }
    return match;
}
static int fields(Handle row,LineData *out,const PocketProfile *profile){
    if(!row||plist_get_node_type(row)!=NODE_DICT)return READ_ROW;
    out->match=numeric(plist_dict_get_item(row,"MCC"),"454",454)&&
               numeric(plist_dict_get_item(row,"MNC"),"12",12);
    char slot[12];
    if(!copyText(plist_dict_get_item(row,"Slot"),slot,sizeof(slot)))return READ_SLOT;
    out->slot=!strcmp(slot,"kOne")?1:!strcmp(slot,"kTwo")?2:0;
    if(!out->slot)return READ_SLOT;
    if(out->match){
        char id[64],version[24];
        if(copyText(plist_dict_get_item(row,"CFBundleIdentifier"),id,sizeof(id))&&
           copyText(plist_dict_get_item(row,"CFBundleVersion"),version,sizeof(version))){
            if(!strcmp(id,"com.apple.CMCC_hk")&&!strcmp(version,profile->hkVersion))out->carrier=1;
            if(!strcmp(id,"com.apple.CMCC_cn")&&!strcmp(version,profile->cnVersion))out->carrier=2;
        }
    }
    Handle im=plist_dict_get_item(row,"InternationalMobileSubscriberIdentity");
    if(im&&!copyText(im,out->im,sizeof(out->im)))return READ_FIELDS;
    Handle ic=plist_dict_get_item(row,"IntegratedCircuitCardIdentity");
    if(ic&&!copyText(ic,out->ic,sizeof(out->ic)))return READ_FIELDS;
    normalizeIC(out->ic);
    Handle alt=plist_dict_get_item(row,"IntegratedCircuitCardIdentifier");
    if(alt){
        char check[25];
        if(!copyText(alt,check,sizeof(check)))return READ_FIELDS;
        normalizeIC(check);
        if(*out->ic&&strcmp(out->ic,check))return READ_MISMATCH;
        memcpy(out->ic,check,strlen(check)+1);
    }
    return READ_OK;
}
static int fillMissing(Handle ld,LineData *line){
    if(line->im[0]&&line->ic[0])return READ_OK;
    int second=line->slot==2;
    char im[18],ic[25];
    if(!scalar(ld,second?"InternationalMobileSubscriberIdentity2":"InternationalMobileSubscriberIdentity",im,sizeof(im)))return READ_FIELDS;
    if(!scalar(ld,second?"IntegratedCircuitCardIdentity2":"IntegratedCircuitCardIdentity",ic,sizeof(ic))&&
       !scalar(ld,second?"IntegratedCircuitCardIdentifier2":"IntegratedCircuitCardIdentifier",ic,sizeof(ic)))return READ_FIELDS;
    normalizeIC(ic);
    if((*line->im&&strcmp(line->im,im))||(*line->ic&&strcmp(line->ic,ic)))return READ_MISMATCH;
    memcpy(line->im,im,strlen(im)+1);memcpy(line->ic,ic,strlen(ic)+1);
    return READ_OK;
}
int pocketCarrier(void *ld,PocketLine *out,void (*mark)(int)){
    if(!out)return READ_RESPONSE;
    *out=(PocketLine){0};
    if(!ld)return READ_RESPONSE;
    point(mark,14);
    int profile=readProfile(ld);
    if(!profile)return READ_MODEL;
    point(mark,15);
    Handle rows=query(ld,"CarrierBundleInfoArray");
    point(mark,22);
    if(!rows)return READ_RESPONSE;
    unsigned count=plist_get_node_type(rows)==NODE_ARRAY?plist_array_get_size(rows):0;
    LineData lines[2]={{0}};
    int rc=count<1||count>2?READ_COUNT:READ_OK;
    for(unsigned i=0;rc==READ_OK&&i<count;i++){
        point(mark,23+(int)i);
        rc=fields(plist_array_get_item(rows,i),&lines[i],&pocketProfiles[profile-1]);
    }
    point(mark,25);
    plist_free(rows);
    if(rc)return rc;
    point(mark,26);
    if(lines[0].match==lines[1].match)return READ_LINE;
    int which=lines[1].match?1:0;
    LineData *line=&lines[which],*other=&lines[1-which];
    if(line->slot==other->slot)return READ_SLOT;
    if(!line->carrier)return READ_BUNDLE;
    if(!line->im[0]||!line->ic[0]){
        point(mark,16);
        rc=fillMissing(ld,line);
        if(rc)return rc;
    }
    point(mark,27);
    if(!validDigits(line->im,14,16)||strncmp(line->im,"45412",5)||!validDigits(line->ic,18,22))return READ_FIELDS;
    if(!strcmp(line->im,other->im)||!strcmp(line->ic,other->ic))return READ_MISMATCH;
    size_t m=strlen(line->im),c=strlen(line->ic);
    static const char middle[]="_ID-",end[]="_ID-.bundle";
    size_t prefix=m+sizeof(middle)-1;
    if(prefix+c+sizeof(end)>sizeof(out->selector))return READ_FIELDS;
    memcpy(out->selector,line->im,m);
    memcpy(out->selector+m,middle,sizeof(middle)-1);
    memcpy(out->selector+prefix,line->ic,c);
    memcpy(out->selector+prefix+c,end,sizeof(end));
    out->carrier=line->carrier;out->slot=line->slot;out->profile=profile;
    return READ_OK;
}
