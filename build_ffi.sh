#!/bin/sh
# Rebuild the custom arm64 iOS archive using Cargo and the iOS SDK.
set -eu
cd "$(dirname "$0")"
python3 -B -c 'from prepare_upstream import verify_archives; verify_archives()'
root="$PWD"
out="$root/../libpocket_verified.a"
if [ -e "$out" ] || [ -L "$out" ]; then
    echo "Output already exists. Move it before rebuilding." >&2
    exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unzip -q "$root/upstream/idevice-0.1.68.zip" -d "$tmp"
cd "$tmp/idevice-0.1.68"
patch -p1 < "$root/upstream/verify-only.patch"
export CARGO_PROFILE_RELEASE_OPT_LEVEL=1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 CARGO_PROFILE_RELEASE_LTO=false CARGO_PROFILE_RELEASE_DEBUG=0 IPHONEOS_DEPLOYMENT_TARGET=17.0
cargo build --locked --release -p idevice-ffi --target aarch64-apple-ios --no-default-features --features rustcrypto,tunnel_tcp_stack,afc,installation_proxy,heartbeat,pair,tcp,usbmuxd,rsd,remote_pairing,core_device_proxy -j 8
(set -C; cat target/aarch64-apple-ios/release/libidevice_ffi.a > "$out")
echo "Built $out"
