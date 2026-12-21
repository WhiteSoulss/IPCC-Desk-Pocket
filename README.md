<p align="center"><img src="payload/AppIcon1024.png" width="94" alt="IPCC Desk 图标"></p>

# IPCC Desk Pocket 0.15.3 · CMHK APN

**原作者 / Contributor**　[@lhy-netizen](https://github.com/lhy-netizen) 開發了 [IPCC Desk Pocket](https://github.com/lhy-netizen/IPCC-Desk-Pocket)，包括本機配對、雙卡核對和營運商配置切換。感謝他公開原始碼。

**此分支的修改**　[WhiteSoulss](https://github.com/WhiteSoulss/IPCC-Desk-Pocket) 以 [上游 0.15](https://github.com/lhy-netizen/IPCC-Desk-Pocket/commit/44b2b438ffc03d9c6716c60fcf87e7b8fe3f6711) 為基礎，於 2026-12-20 加入 CMHK APN 管理和香港配置恢復功能。APN 預設常駐，也可選跟隨或關閉。[繁體中文使用說明](docs/APN-HK.md)

**0.15.3 配對更新**　只儲存了 Remote Pairing 時，也可按「导入传统配对 · 保留 RP」。匯入後需手動切換。這項更新修正了缺少匯入入口的問題，仍可能遇到 A81 或 A11 連線被拒（E05）。首次啟動會暫停過關自動切換，保留已安裝的營運商配置和 APN。

香港与深圳之间使用 CMHK 的 iPhone 用户，可以用这个原生 iOS 实验工具读取本机的运营商配置，在符合条件的设备上手动选择香港或内地移动配置，并重新读取结果。

**0.15.3 · 源码发布 · 简体中文 · AGPL-3.0**

本分支的 0.15.3 需[自行构建](docs/BUILD.md)并签名。仅匹配[兼容列表](docs/COMPATIBILITY.md)中的 iPhone 18 Pro、18 Pro Max 和 Duo 系统构建，不支持 iPhone 17 系列。每台手机都要用自己的配对记录。完整流程尚未在真机上验证。

上游原版 0.15 的[未签名 IPA](https://github.com/lhy-netizen/IPCC-Desk-Pocket/releases/download/v0.15/IPCC-Desk-Pocket-0.15.ipa) 和[发布说明与 SHA-256](https://github.com/lhy-netizen/IPCC-Desk-Pocket/releases/tag/v0.15) 由原作者提供。该版本不含此分支的 APN 和配对改动。

[初次使用](docs/USAGE.md) · [设备与构建号](docs/COMPATIBILITY.md) · [本地构建](docs/BUILD.md) · [故障排查](docs/TROUBLESHOOTING.md)

> [!WARNING]
> **换包可能导致电话拨不出、漏接来电、短信或数据中断。** 已有使用内地配置时 5G 呼出失败、手动选择 4G 后才能通话的反馈。先保留可用的备用通信方式。日常主力线路建议沿用运营商原配置。恢复、重启后保留以及跨境切换均无保证。

## 它能做什么

| 操作 | 行为 |
| --- | --- |
| 只测隧道 | 检查本机回环是否响应。成功后仍需核对配对和线路。 |
| 读取本机配置 | 读取机型、主板、系统构建和唯一的 CMHK 线路（454-12）。 |
| 检测文件服务 | 只读检查。尚有未核对的提交时，先读回上次结果。 |
| 手动切换 | 完成本机核对后，在已匹配的 CMCC_hk 和 CMCC_cn 之间选择，再确认提交。 |
| CMHK APN | 默认常驻。普通换包只检查并保留 cmhk，缺少时可手动请求安装。跟随模式会按地区处理，关闭模式不访问描述文件服务。 |
| 恢复香港原厂配置 | 需单独确认。先验证香港包，只尝试移除本版为同一线路请求的 APN。 |
| 前台自动模式 | 初始关闭，需单独授权。依赖前台定位、匹配的线路和本机连接。锁屏或退出 App 后不执行。 |

版本匹配只代表软件能识别设备。iOS 和网络决定配置能否生效。即使读回成功，也不能据此判断 5G SA、5GA、载波聚合或 IMS 语音是否可用。纯蜂窝环境可能出现 A81，过境时请勿依赖自动切换。

## 从哪里开始

- **准备安装**　先核对[设备与构建号](docs/COMPATIBILITY.md)，再按[初次使用](docs/USAGE.md)完成签名、配对和只读检查。在测试期间保持自动模式关闭。
- **想阅读或修改源码**　查看 [src/Main.m](src/Main.m) 的界面和确认流程、[src/Device.m](src/Device.m) 的线路核对与提交逻辑，以及 [src/Route.h](src/Route.h) 的网络限制。
- **想自行构建**　上游 Release 的 IPA 内含匹配用的运营商资源，源码目录不含这些文件。按[构建说明](docs/BUILD.md)在本地准备匹配资源。可通过 [profiles.json](profiles.json) 核对版本、固件来源及文件指纹。

在 macOS 或 Linux 上用 Python 3、C 编译器及 OpenSSL 运行独立的模拟测试，无需连接手机。

```sh
sh test_local.sh --source-only
```

## 隐私和反馈

配对记录含有私钥，只在自己的设备间传输。请勿在 Issue 中贴配对文件、VPN 配置、签名材料、完整日志、电话号码、设备标识或未遮挡的截图。报告问题时提供 App 版本、机型、iOS 构建号、步骤、网络类型和错误码即可。详见[隐私与故障处理](docs/USAGE.md#隐私)。

此分支沿用原项目的 [GNU AGPL v3](LICENSE)。第三方组件及归属见[构建说明](docs/BUILD.md#第三方组件)。
