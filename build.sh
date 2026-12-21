#!/bin/sh
set -eu
cd "$(dirname "$0")"
python3 -B prepare_upstream.py
python3 -B compile_profiles.py --check
python3 -B check_payload.py
: "${IDEVICE:?Specify absolute path of iOS arm64 libidevice_ffi.a}"
ZIG="${ZIG:-zig}"
ZLIB="$(dirname "$(command -v "$ZIG")")/lib"
if [ ! -d "$ZLIB/libc/include/any-macos-any" ]; then ZLIB="$("$ZIG" env | python3 -c 'import json,sys;print(json.load(sys.stdin)["lib_dir"])')"; fi
TMP="$(mktemp -d)"
trap 'rm -f "$TMP/PairedRP.o" "$TMP/Session.o" "$TMP/Pulse.o" "$TMP/Services.o" "$TMP/Stage.o" "$TMP/Carrier.o" "$TMP/Probe.o" "$TMP/Inbox.o" "$TMP/local.a"; rmdir "$TMP"' EXIT
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -Wall -Werror -c src/Inbox.c -o "$TMP/Inbox.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -Wall -Werror -c src/Probe.c -o "$TMP/Probe.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -fno-builtin-strcmp -fno-builtin-strncmp -Wall -Werror -c src/Carrier.c -o "$TMP/Carrier.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -fno-builtin-strcmp -fno-builtin-strncmp -Wall -Werror -c src/Stage.c -o "$TMP/Stage.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -fno-builtin-strcmp -fno-builtin-strncmp -Wall -Werror -c src/Services.c -o "$TMP/Services.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -fno-builtin-strcmp -fno-builtin-strncmp -Wall -Werror -c src/Session.c -o "$TMP/Session.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -fno-builtin-strcmp -fno-builtin-strncmp -Wall -Werror -c src/PairedRP.c -o "$TMP/PairedRP.o"
"$ZIG" cc -target aarch64-ios.17.0 -nostdinc -isystem "$ZLIB/include" -isystem "$ZLIB/libc/include/any-macos-any" -Os -fno-builtin-strcmp -fno-builtin-strncmp -Wall -Werror -c src/Pulse.c -o "$TMP/Pulse.o"
python3 -B prepare_link.py "$EM_PROXY" "$TMP/local.a"
python3 -B build.py --name IPCCDesk --plist Info.plist --resources payload --output ../IPCC-Desk-Pocket-0.15.3-APN.ipa --link "$IDEVICE" --link "$TMP/local.a" --symbol System:_memset_pattern16 --symbol System:_arc4random_buf --symbol System:_bind --symbol System:_poll --symbol System:_ioctl --symbol System:__Unwind_RaiseException \
 --symbol Security:_SecCertificateCreateWithData --symbol Security:_SecCertificateCopyKey --symbol Security:_SecKeyCreateWithData --symbol Security:_SecKeyCopyPublicKey --symbol Security:_SecKeyCopyExternalRepresentation --symbol Security:_kSecAttrKeyType --symbol Security:_kSecAttrKeyTypeRSA --symbol Security:_kSecAttrKeyClass --symbol Security:_kSecAttrKeyClassPrivate --symbol CoreFoundation:_CFRelease --symbol Security:_kSecClass --symbol Security:_kSecClassGenericPassword --symbol Security:_kSecAttrService --symbol Security:_kSecAttrAccount --symbol Security:_kSecValueData --symbol Security:_kSecReturnData --symbol Security:_kSecAttrAccessible --symbol Security:_kSecAttrAccessibleWhenUnlockedThisDeviceOnly --symbol Foundation:_NSURLIsExcludedFromBackupKey --symbol System:_fstatat --symbol System:_mkdirat --symbol System:_openat --symbol System:_unlinkat --symbol System:_fdopendir --symbol System:_dup --symbol System:_readdir --symbol objc:_objc_terminate --strict --cflag=-fobjc-exceptions src/*.m "$TMP/PairedRP.o" "$TMP/Session.o" "$TMP/Pulse.o" "$TMP/Services.o" "$TMP/Stage.o" "$TMP/Carrier.o" "$TMP/Inbox.o" "$TMP/Probe.o"

# Refuse a package whose linked accessors could overwrite the isa word.
python3 -B verify_layout.py ../IPCC-Desk-Pocket-0.15.3-APN.ipa

python3 -B verify.py ../IPCC-Desk-Pocket-0.15.3-APN.ipa
