#!/usr/bin/env bash
# Deterministic test of the emitter's change detection, run inside the image
# with a stub chronyc that prints prepared CSV:
#
#   1. the first run logs SYNC_STATUS and every client as new;
#   2. an unchanged run logs nothing;
#   3. a client past the stale age is logged once as stale, then as returned;
#   4. stratum, leap and offset changes are logged, and offset recovery too;
#   5. chronyc failing is logged once, and its recovery once;
#   6. an oversized log is rotated.
#
#   scripts/emitter_test.sh <image-tag>
set -euo pipefail

IMAGE="${1:?image tag}"
docker run --rm -i --entrypoint bash "${IMAGE}" <<'IN'
set -euo pipefail
T=/tmp/et; mkdir -p "$T/state" "$T/log"
cat > "$T/chronyc" <<'STUB'
#!/bin/sh
case "$*" in
    *tracking*) [ -f /tmp/et/down ] && exit 1; cat /tmp/et/tracking ;;
    *clients*) cat /tmp/et/clients ;;
    *cyclelogs*) touch /tmp/et/cycled ;;
esac
STUB
chmod +x "$T/chronyc"
export EMITTER_CHRONYC="$T/chronyc" EMITTER_STATE_DIR="$T/state" EMITTER_LOG_DIR="$T/log"
export EMITTER_STALE_MINUTES=1 EMITTER_OFFSET_MS=10 EMITTER_LOG_MAX_BYTES=100
fail() { echo "FAIL: $1"; echo "---- output"; cat "$T/out"; exit 1; }
run() { chrony-emitter once > "$T/out"; }
track() { echo "0A011721,10.1.23.45,$1,1797088257.5,$2,0.0,0.0,0.0,0.0,0.0,0.0,0.0,64.0,$3" > "$T/tracking"; }

echo "== 1. first run"
track 2 0.0001 Normal
printf '192.168.1.10,5,0,6,-,12,0,0,-,-\n192.168.1.11,3,0,6,-,30,0,0,-,-\n127.0.0.1,0,0,-,-,-,4,0,-,2\n' > "$T/clients"
run
grep -q 'SYNC_STATUS ref=10.1.23.45 refid=0A011721 stratum=2 leap="Normal" offset_ms=0.100' "$T/out" || fail "no SYNC_STATUS"
grep -q 'CLIENT_NEW addr=192.168.1.10 packets=5 last_seen_s=12' "$T/out" || fail "client .10 not new"
grep -q 'CLIENT_NEW addr=192.168.1.11' "$T/out" || fail "client .11 not new"
grep -q '127.0.0.1' "$T/out" && fail "a command-only client was reported"
echo "  ok"

echo "== 2. unchanged run is silent"
run
[ ! -s "$T/out" ] || fail "an unchanged run logged something"
echo "  ok"

echo "== 3. stale then returned"
printf '192.168.1.10,5,0,6,-,61,0,0,-,-\n192.168.1.11,4,0,6,-,10,0,0,-,-\n' > "$T/clients"
run
grep -q 'NOTICE: CLIENT_STALE addr=192.168.1.10 packets=5 last_seen_s=61' "$T/out" || fail "no CLIENT_STALE"
[ "$(wc -l < "$T/out")" -eq 1 ] || fail "stale run logged more than one line"
run
[ ! -s "$T/out" ] || fail "stale was logged twice"
printf '192.168.1.10,6,0,6,-,1,0,0,-,-\n192.168.1.11,4,0,6,-,10,0,0,-,-\n' > "$T/clients"
run
grep -q 'CLIENT_RETURNED addr=192.168.1.10' "$T/out" || fail "no CLIENT_RETURNED"
echo "  ok"

echo "== 4. stratum, leap and offset"
track 3 -0.0250 Normal
run
grep -q 'NOTICE: STRATUM_CHANGE from=2 .*stratum=3' "$T/out" || fail "no STRATUM_CHANGE"
grep -q 'WARNING: OFFSET_HIGH threshold_ms=10 .*offset_ms=-25.000' "$T/out" || fail "no OFFSET_HIGH for a negative offset"
track 0 0.0 "Not synchronised"
run
grep -q 'WARNING: LEAP_CHANGE from="Normal" .*leap="Not synchronised"' "$T/out" || fail "no LEAP_CHANGE warning"
grep -q 'NOTICE: OFFSET_OK' "$T/out" || fail "no OFFSET_OK"
echo "  ok"

echo "== 5. chronyc failure"
touch "$T/down"
run
grep -q 'WARNING: CHRONYC_UNAVAILABLE' "$T/out" || fail "no CHRONYC_UNAVAILABLE"
run
[ ! -s "$T/out" ] || fail "chronyc failure was logged twice"
rm -f "$T/down"
run
grep -q 'NOTICE: CHRONYC_AVAILABLE' "$T/out" || fail "no CHRONYC_AVAILABLE"
echo "  ok"

echo "== 6. log rotation"
head -c 200 /dev/zero > "$T/log/tracking.log"
run
[ -f "$T/log/tracking.log.1" ] && [ ! -f "$T/log/tracking.log" ] || fail "tracking.log was not rotated"
[ -f "$T/cycled" ] || fail "chronyc cyclelogs was not called"
echo "  ok"
echo "== all emitter checks passed"
IN
