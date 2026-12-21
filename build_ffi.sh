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
mkdir -p ffi/src/pocket_apn
cp "$root/apn/CMHK.xml" "$root/apn/pocket_apn.rs" ffi/src/
cp "$root/apn/tests.rs" ffi/src/pocket_apn/
printf '\nmod pocket_apn;\n' >> ffi/src/lib.rs
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}"
features=rustcrypto,tunnel_tcp_stack,afc,installation_proxy,heartbeat,pair,tcp,usbmuxd,rsd,remote_pairing,core_device_proxy
cargo test --locked --lib -p idevice-ffi --no-default-features --features "$features" pocket_apn::tests
export CARGO_PROFILE_RELEASE_OPT_LEVEL=1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 CARGO_PROFILE_RELEASE_LTO=false CARGO_PROFILE_RELEASE_DEBUG=0 IPHONEOS_DEPLOYMENT_TARGET=17.0
# Rust diagnostics include the registry path even in release builds.
# Keep the name of the build user and private project paths out of the IPA.
export CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="--remap-path-prefix=${HOME}=/build --remap-path-prefix=$PWD=/src/idevice"
cargo build --locked --release -p idevice-ffi --target aarch64-apple-ios --no-default-features --features "$features" -j 8
(set -C; cat "$CARGO_TARGET_DIR/aarch64-apple-ios/release/libidevice_ffi.a" > "$out")
echo "Built $out"
