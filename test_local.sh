#!/bin/sh
set -eu
cd "$(dirname "$0")"
case "$#" in
    0) tests="test_profile.py test_stage.py" ;;
    1) [ "$1" = "--source-only" ] || { echo "Expected --source-only" >&2; exit 2; }
       tests=""
       echo "Source-only tests. Skipping WireGuard fixture and actual carrier archives." ;;
    *) exit 2 ;;
esac
gc=-Wl,--gc-sections
if [ "$(uname)" = Darwin ]; then gc=-Wl,-dead_strip; fi
tmp="$(mktemp -d)"
trap 'rm -f "$tmp/run"; rmdir "$tmp"' EXIT
if [ "$(uname)" = Darwin ]; then
  python3 -B test_classic_import.py
  cc -Wall -Werror -O2 -fobjc-arc -fblocks test_apn_bridge.m -framework Foundation -o "$tmp/run"
  "$tmp/run"
  echo "PASS APN migration, resident read-only round trips, missing, follow, off, restore, TLS, classic/RP, status and slot checks"
fi
cc -Wall -Wextra -Werror -O2 -DDESK_TEST_LOGIN -ffunction-sections -fdata-sections "$gc" test_login.c src/Session.c src/Stage.c -o "$tmp/run"
"$tmp/run"
cc -Wall -Wextra -Werror -O2 -ffunction-sections -fdata-sections "$gc" test_rp.c src/PairedRP.c src/Stage.c -o "$tmp/run"
"$tmp/run"
for src in test_readback.c test_route.c test_zone.c test_recovery.c test_probe_timeout.c test_apn.c; do
  cc -Wall -Werror -O2 "$src" -o "$tmp/run"
  "$tmp/run"
  echo "PASS $src"
done
cc -Wall -Wextra -Werror -O2 -DDESK_TEST_PROBE src/Probe.c -o "$tmp/run"
"$tmp/run"
echo "PASS UDP loopback, cancellation and SIGPIPE"
for test in test_inbox_linux.py test_pair_input.py test_controls.py test_carrier.py test_services.py test_pulse.py $tests; do
  python3 -B "$test"
done
