#include "Desk.h"
#include "Recovery.h"
// One single-flight operation. Replace the previous two bytes atomically in the
// private Library directory. Never store the exception, identifiers or packets.
static NSURL *traceURL(void){
    NSURL *lib=[[NSFileManager defaultManager] URLForDirectory:5 inDomain:1 appropriateForURL:nil create:YES error:NULL];
    return [lib URLByAppendingPathComponent:@"PocketLastStep" isDirectory:NO];
}
BOOL deskMark(int code){
    @try {
        unsigned char stamp[2];
        if(!pocketPack(code,stamp))return NO;
        NSURL *u=traceURL();
        return u && [[NSData dataWithBytes:stamp length:2] writeToURL:u atomically:YES];
    }@catch(...){return NO;}
}
int deskLast(void){
    @try{
        NSURL *u=traceURL();
        if(!u)return 99;
        NSData *d=[NSData dataWithContentsOfURL:u];
        if(!d)return 0;
        return pocketUnpack(d.bytes,d.length);
    }@catch(...){return 99;}
}
NSString *deskEvent(int code){
    NSString *stage=@"状态记录";
    switch(code){
        case 1: stage=@"按钮与路由";break;
        case 2: stage=@"准备工作线程";break;
        case 3: stage=@"初始化网络";break;
        case 4: stage=@"启动本机隧道服务";break;
        case 5: stage=@"WireGuard 回环";break;
        case 6: stage=@"核对网络与前台";break;
        case 7: stage=@"读取钥匙串";break;
        case 8: stage=@"检查配对证书";break;
        case 9: stage=@"解析配对记录";break;
        case 10:stage=@"准备本机连接";break;
        case 11:stage=@"连接手机服务";break;
        case 12:stage=@"准备受信会话";break;
        case 13:stage=@"建立受信会话";break;
        case 14:stage=@"核对机型与系统";break;
        case 15:stage=@"请求运营商列表";break;
        case 16:stage=@"核对线路";break;
        case 17:stage=@"解析手机响应";break;
        case 18:stage=@"核对当前配置";break;
        case 19:stage=@"释放本机连接";break;
        case 20:stage=@"返回主界面";break;
        case 21:stage=@"显示结果";break;
        case 22:stage=@"检查列表格式";break;
        case 23:stage=@"核对首条记录";break;
        case 24:stage=@"核对第二条记录";break;
        case 25:stage=@"释放列表";break;
        case 26:stage=@"识别 CMHK 线路";break;
        case 27:stage=@"核对线路标识";break;
        case 28:stage=@"计算线路指纹";break;
        case 29:stage=@"准备读取结果";break;
        case 30:stage=@"准备提交";break;
        case 31:stage=@"等待安装服务";break;
        case 32:stage=@"核验内置 IPCC";break;
        case 33:stage=@"核对公共暂存目录";break;
        case 34:stage=@"核对应用暂存目录";break;
        case 35:stage=@"创建本次暂存目录";break;
        case 36:stage=@"创建 Payload";break;
        case 37:stage=@"创建线路目录";break;
        case 38:stage=@"创建签名目录";break;
        case 40:stage=@"打开暂存文件";break;
        case 41:stage=@"写入暂存文件";break;
        case 42:stage=@"关闭写入";break;
        case 43:stage=@"重开文件";break;
        case 44:stage=@"回读暂存文件";break;
        case 45:stage=@"核对副本";break;
        case 46:stage=@"关闭读取";break;
        case 47:stage=@"核对文件大小和类型";break;
        case 48:stage=@"清理暂存";break;
        case 49:stage=@"复核前台和网络";break;
        case 52:stage=@"准备安装参数";break;
        case 53:stage=@"复核设备与线路";break;
        case 50:stage=@"请求文件服务";break;
        case 51:stage=@"请求安装服务";break;
        case 54:stage=@"连接文件端口";break;
        case 55:stage=@"文件服务 TLS";break;
        case 56:stage=@"创建文件客户端";break;
        case 57:stage=@"文件服务首次应答";break;
        case 58:stage=@"连接安装端口";break;
        case 59:stage=@"安装服务 TLS";break;
        case 60:stage=@"创建安装客户端";break;
        case 61:stage=@"创建公共暂存目录";break;
        case 62:stage=@"复核公共暂存目录";break;
        case 63:stage=@"创建应用暂存目录";break;
        case 64:stage=@"复核应用暂存目录";break;
        case 65:stage=@"请求心跳服务";break;
        case 66:stage=@"连接心跳端口";break;
        case 67:stage=@"心跳服务 TLS";break;
        case 68:stage=@"建立心跳客户端";break;
        case 69:stage=@"等待首次心跳";break;
        case 70:stage=@"回复首次心跳";break;
        case 71:stage=@"启动心跳线程";break;
        case 72:stage=@"等待后续心跳";break;
        case 73:stage=@"回复后续心跳";break;
        case 75:stage=@"重连本机服务";break;
        case 76:stage=@"核对配对服务类型";break;
        case 77:stage=@"准备重连会话";break;
        case 80:stage=@"解析 Remote Pairing";break;
        case 81:stage=@"建立 RP 本机连接";break;
        case 82:stage=@"核对 RP 服务";break;
        case 83:stage=@"验证已有 RP 配对";break;
        case 84:stage=@"建立 RP 受信隧道";break;
        case 85:stage=@"打开 RSD 配置服务";break;
        case 86:stage=@"打开 RSD 文件服务";break;
        case 87:stage=@"打开 RSD 安装服务";break;
        case 78:stage=@"原会话复核配置";break;
        case 74:stage=@"心跳间隔异常";break;
    }
    return fmt(@"R%02d · %@",code,stage);
}
