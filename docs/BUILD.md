# 构建和测试 0.15.3 · APN

在仓库根目录运行以下命令。构建需要自己准备运营商原始资源，签名需要自己的开发者账户。源码不含预签名应用、IPCC、配对文件、设备凭据或 VPN 配置。不要把这些文件提交到 Git。

## 1. 先运行独立测试

在 Linux 或 macOS 准备 Python 3.9+、GCC 或 Clang 和 OpenSSL 3 命令行工具，保留 Python 断言。不要使用 `-O` 或设置 `PYTHONOPTIMIZE`。只读测试使用本机回环、临时目录、模拟设备响应和临时密钥，无需提供真实配对文件。

```sh
sh test_local.sh --source-only
```

该模式跳过上游回环配置和实际运营商归档两个测试。其余测试覆盖连接中断、读回和提交确认、设备及双卡匹配、定位边界、配对导入和文件服务。通过测试不保证特定系统上的实际效果。

## 2. 准备上游源码

从 Git 获取源码后，请将以下两个上游 ZIP 原样放进 `upstream/`。不要重新压缩。若已备好两个归档，可直接执行 `python3 -B prepare_upstream.py`。

```sh
curl --fail --show-error --location https://github.com/SideStore/em_proxy/archive/refs/tags/v0.9.3.zip -o upstream/em_proxy-0.9.3.zip
curl --fail --show-error --location https://github.com/jkcoxson/idevice/archive/refs/tags/v0.1.68.zip -o upstream/idevice-0.1.68.zip
python3 -B prepare_upstream.py
```

脚本会核对两个 ZIP 的 SHA-256，用 em_proxy 已公开的本机测试参数重建 Pocket03.conf，并再次核对配置指纹。若下载内容与 [prepare_upstream.py](../prepare_upstream.py) 记录的原包不同，请先查明原因。原始源码版本分别为 [em_proxy 6e117e1](https://github.com/SideStore/em_proxy/commit/6e117e140ca7cff4ff106bdefa18147552a0e592) 和 [idevice d32c818](https://github.com/jkcoxson/idevice/commit/d32c8189c51c2789496b0768039419c3705498c3)。

## 3. 本地准备运营商文件

[profiles.json](../profiles.json) 列出 23 个设备与构建组合，共需 30 个不同文件名的归档。将能合法使用的原始资源放在仓库外。导入脚本支持两种输入，可混用。

- 已有同版本 IPCC 时，按各行的 `hk` 和 `cn` 字段加上 `.ipcc` 后缀，直接放入输入目录。例如 `CMCC_hk_74.5.1_18Pro-18ProMax_24D5036h.ipcc`。
- 已有固件原始目录时，根据清单中的 `source` 选择对应的 Apple 固件。可用 [ipsw](https://github.com/blacktop/ipsw) 提取 `/System/Library/Carrier Bundles/iPhone/` 下的 `CMCC_hk.bundle` 与 `CMCC_cn.bundle`。按清单中的 `build/group` 放置，例如 `24D5036h/18Pro-18ProMax/CMCC_hk.bundle/`。保留原文件、签名子目录及大小写。封装结果须与原版逐字节一致。

```sh
python3 -B prepare_carriers.py /path/to/carrier-inputs
python3 -B compile_profiles.py
python3 -B compile_profiles.py --check
python3 -B check_payload.py
sh test_local.sh
```

导入脚本先检查全部文件的 SHA-256，遇到缺失或不匹配会停止。压缩工具或 zlib 版本变化可能造成结果不同。不要修改指纹来跳过检查。缓存和配置表由 compile_profiles.py 生成。check_payload.py 检查目录内容，防止把意外文件打进 IPA。保留原版配置时，`src/Profiles.h` 应当没有差异。完整模拟测试包含本机文件导出与归档暂存、清理、失败路径等检查。

## 4. 构建原生依赖

在安装 Xcode 和 Rust 的 Mac 上准备 patch 与 unzip，确保 Cargo 能获取锁定版本的依赖。构建脚本需要写入仓库的上一级目录。它会拒绝覆盖已有的 libpocket_verified.a。

```sh
rustup target add aarch64-apple-ios
sh build_ffi.sh
```

脚本应用 [verify-only.patch](../upstream/verify-only.patch)，使连接只接受已经受信的配对关系。上游通用静态库不包含本项目使用的入口。另一个 [plist-rlib.patch](../upstream/plist-rlib.patch) 供使用本地 vendor 的交叉编译环境参考，标准构建不需要手动套用它。

下载 [EMProxy 0.9.3 的 XCFramework](https://github.com/SideStore/em_proxy/releases/download/v0.9.3/EMProxy.xcframework.zip) 并解压。ZIP 的预期 SHA-256 为 `3998789c38d09b55e488d46e31897affc7bbcb9c244d7a9d5b2d5cf6afd916c3`。prepare_link.py 还会核对 iOS arm64 静态库，并在工作副本中处理重名符号。

## 5. 打包

本地 APN 版本在 macOS 使用 Xcode 的 iPhoneOS SDK 构建。上一步的 build_ffi.sh 会加入 apn/ 下的模块并执行本地模拟测试。需要 Rust 2024 edition 支持、aarch64-apple-ios 目标和 Apple 命令行工具。先执行第 2 至 4 节，再运行下面的命令。不要使用未加 APN 模块的旧静态库。

```sh
EM_PROXY=/path/to/EMProxy.xcframework/ios-arm64/libem_proxy.a sh build_macos_apn.sh
python3 -B verify.py ../IPCC-Desk-Pocket-0.15.3-APN.ipa
```

原版 Zig 路径保留供参考，本分支未验证该路径。准备 Zig 0.13 和 LLVM ld64.lld 19，将二者加入 PATH 或设置 ZIG 与 LD64_LLD。把下面的 EM_PROXY 改为本地绝对路径。请在单独的构建目录执行，先移走同名产物。

```sh
EM_PROXY=/path/to/EMProxy.xcframework/ios-arm64/libem_proxy.a IDEVICE="$PWD/../libpocket_verified.a" sh build.sh
python3 -B verify.py ../IPCC-Desk-Pocket-0.15.3-APN.ipa
```

构建输出为上一级目录中的未签名 IPA。构建脚本会执行布局检查和归档复核。若已安装 Unicorn 2.x，可运行 `python3 -B verify_layout.py ../IPCC-Desk-Pocket-0.15.3-APN.ipa --emulate` 验证部分读写指令。此修改版在 macOS 通过模拟测试与资源重建核对，尚未在 iPhone 完成端到端验证。

## 第三方组件

- 本项目源代码按 [GNU AGPL v3](../LICENSE) 分发，不提供担保。
- [SideStore/em_proxy](https://github.com/SideStore/em_proxy/tree/v0.9.3) 与 [jkcoxson/idevice](https://github.com/jkcoxson/idevice/tree/v0.1.68) 保留上游许可。仓库保留 [idevice 声明](../payload/idevice-MIT.txt) 与 [CarrierSelector 声明](../payload/CarrierSelector-MIT.txt)。
- Apple 与运营商资源的权利归原权利人。应用的文件指纹检查不替代系统的签名验证。
