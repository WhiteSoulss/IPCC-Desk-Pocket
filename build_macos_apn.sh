#!/bin/sh
# Build a self-signable IPA with Xcode's iPhoneOS SDK. Does not touch a phone.
set -eu
cd "$(dirname "$0")"
: "${EM_PROXY:?Path to the upstream ios-arm64/libem_proxy.a}"
: "${IDEVICE:=$PWD/../libpocket_verified.a}"
out="${OUTPUT:-$PWD/../IPCC-Desk-Pocket-0.15.3-APN.ipa}"
if [ -e "$out" ] || [ -L "$out" ]; then echo "Output already exists: $out" >&2; exit 1; fi
unset PYTHONOPTIMIZE
python3 -B prepare_upstream.py
python3 -B compile_profiles.py --check
python3 -B check_payload.py
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 -B prepare_link.py "$EM_PROXY" "$tmp/local.a"
for f in src/*.c src/*.m; do
    case "$f" in
        *.m) set -- -fobjc-arc -fobjc-arc-exceptions -fobjc-exceptions ;;
        *) set -- ;;
    esac
    xcrun --sdk iphoneos clang -target arm64-apple-ios17.0 -Os -fblocks \
      -fno-common -fvisibility=hidden -fno-builtin-strcmp -fno-builtin-strncmp \
      -Wall -Werror "$@" -c "$f" -o "$tmp/$(basename "$f").o"
done
xcrun --sdk iphoneos clang -target arm64-apple-ios17.0 \
    -Wl,-dead_strip,-no_objc_relative_method_lists,-no_adhoc_codesign \
    -fobjc-arc "$tmp"/*.o "$IDEVICE" "$tmp/local.a" \
    -framework UIKit -framework CoreFoundation -framework Foundation \
    -framework Security -framework CoreLocation -framework SystemConfiguration \
    -framework QuartzCore -liconv -lz -lc++ -o "$tmp/IPCCDesk"
xcrun --sdk iphoneos strip -S -x "$tmp/IPCCDesk"
python3 -B apn/package.py "$tmp/IPCCDesk" "$tmp/unsigned.ipa"
python3 -B verify.py "$tmp/unsigned.ipa"
(set -C; cat "$tmp/unsigned.ipa" > "$out")
echo "Built $out"
