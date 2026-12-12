#!/usr/bin/env bash
# Behavioural smoke test for the built image, on a private Docker network:
#
#   1. the app starts under s6 with a local chronyd as its only source;
#   2. chrony writes its logs under /data and syncs (stratum below 16);
#   3. a client query is answered and the emitter logs CLIENT_NEW, both in
#      the app log and as RFC 5424 to a UDP syslog listener;
#   4. with enforce_interfaces set, NTP addressed to an unrelated server is
#      redirected to the app's chronyd;
#   5. a client outside the allow list gets no answer;
#   6. stopping the app removes the redirect chain from the network namespace
#      the app shared, which stands in for the host's.
#
#   scripts/smoke_test.sh <image-tag>
set -euo pipefail

IMAGE="${1:?image tag}"
NET="chrony-smoke-$$"
WORK="$(mktemp -d)"
SUBNET="172.31.250.0/24"
UPSTREAM_IP="172.31.250.10"
HOLDER_IP="172.31.250.20"
CLIENT_IP="172.31.250.30"
OUTSIDER_IP="172.31.250.40"
SYSLOG_IP="172.31.250.50"
FAKE_SERVER="203.0.113.123"
SUPERVISOR_IMAGE="python:3.14-alpine"

cleanup() {
    docker rm -f "${NET}-app" "${NET}-sup" "${NET}-log" "${NET}-up" "${NET}-holder" "${NET}-client" "${NET}-outsider" >/dev/null 2>&1 || true
    docker network rm "${NET}" >/dev/null 2>&1 || true
    if [ "${KEEP:-0}" != 1 ]; then
        # chronyd writes as its own user; remove its files from inside a container.
        docker run --rm -v "${WORK}:/w" --entrypoint sh "${IMAGE}" -c 'rm -rf /w/data' >/dev/null 2>&1 || true
        rm -rf "${WORK}"
    fi
}
trap cleanup EXIT
fail() {
    echo "::error::$1"
    echo "---- app log"; docker logs "${NET}-app" 2>&1 | tail -60 || true
    exit 1
}
ok() { echo "  ok: $1"; }
has_log() { grep -q -- "$1" <<< "$(docker logs "${NET}-app" 2>&1)"; }
run_sh() { docker run -d --name "$1" --network "${NET}" --ip "$2" --entrypoint sh "${@:3}"; }

docker network create --subnet "${SUBNET}" "${NET}" >/dev/null

# A local reference clock: chronyd with only its own clock, served to the net.
run_sh "${NET}-up" "${UPSTREAM_IP}" "${IMAGE}" -c \
    'printf "local stratum 3\nallow all\n" > /tmp/up.conf && exec chronyd -d -x -f /tmp/up.conf' >/dev/null

# The app joins this container's namespace, as it joins the host's with
# host_network; the namespace outlives the app so the finish script can be checked.
run_sh "${NET}-holder" "${HOLDER_IP}" --cap-add NET_ADMIN "${IMAGE}" -c 'sleep 900' >/dev/null

# A UDP syslog receiver that writes one datagram per line.
docker run -d --name "${NET}-log" --network "${NET}" --ip "${SYSLOG_IP}" "${SUPERVISOR_IMAGE}" python -u -c '
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("0.0.0.0", 5514))
with open("/tmp/syslog.txt", "a") as f:
    while True:
        f.write(s.recv(8192).decode() + "\n"); f.flush()
' >/dev/null

mkdir -p "${WORK}/data"
cat > "${WORK}/data/options.json" <<EOF
{
  "log_level": "info",
  "set_system_clock": false,
  "mode": "server",
  "ntp_pool": "",
  "ntp_server": ["${UPSTREAM_IP}"],
  "allow": ["${CLIENT_IP}/32"],
  "emitter_interval_seconds": 10,
  "client_stale_minutes": 60,
  "offset_threshold_ms": 10,
  "syslog_host": "${SYSLOG_IP}",
  "syslog_port": 5514,
  "enforce_interfaces": ["eth0"]
}
EOF

# bashio reads options from the Supervisor API, so a static stand-in answers
# the two calls the app makes at start.
mkdir -p "${WORK}/www/addons/self/options"
printf '{"result":"ok","data":%s}' "$(cat "${WORK}/data/options.json")" > "${WORK}/www/addons/self/options/config"
printf '{"result":"ok","data":{"name":"chrony","version":"smoke"}}' > "${WORK}/www/addons/self/info"
docker run -d --name "${NET}-sup" --network "${NET}" --network-alias supervisor \
    -v "${WORK}/www:/www:ro" -w /www "${SUPERVISOR_IMAGE}" python -m http.server 80 >/dev/null

# Start the app only once both stand-ins answer.
for _ in $(seq 1 30); do
    docker exec "${NET}-sup" python -c 'import urllib.request; urllib.request.urlopen("http://127.0.0.1/addons/self/info")' 2>/dev/null \
        && docker exec "${NET}-log" test -f /tmp/syslog.txt && break
    sleep 1
done

docker run -d --name "${NET}-app" --network "container:${NET}-holder" \
    --cap-add NET_ADMIN -v "${WORK}/data:/data" "${IMAGE}" >/dev/null

echo "== 1. the app starts"
for _ in $(seq 1 30); do
    has_log 'Starting chronyd' && break
    sleep 1
done
has_log 'Starting chronyd' || fail "chronyd did not start"
docker exec "${NET}-app" grep -qx "allow ${CLIENT_IP}/32" /etc/chrony/chrony.conf || fail "allow list not written"
docker exec "${NET}-app" grep -qx 'allow all' /etc/chrony/chrony.conf && fail "allow all is still present"
ok "chronyd running with the configured allow list"

echo "== 2. sync and logs under /data"
synced=0
for _ in $(seq 1 40); do
    stratum="$(docker exec "${NET}-app" chronyc -n -c tracking 2>/dev/null | cut -d, -f3 || true)"
    if [[ "${stratum}" =~ ^[0-9]+$ ]] && (( stratum > 0 && stratum < 16 )); then synced=1; break; fi
    sleep 1
done
(( synced )) || fail "the app never synchronised to the local source"
for f in tracking measurements statistics; do
    for _ in $(seq 1 20); do
        [ -s "${WORK}/data/chrony/log/${f}.log" ] && break
        sleep 1
    done
    [ -s "${WORK}/data/chrony/log/${f}.log" ] || fail "${f}.log was not written under /data"
done
docker exec "${NET}-app" chronyc -n -c clients >/dev/null || fail "chronyc clients refused over the local socket"
ok "stratum ${stratum}, tracking, measurements and statistics logs present"

echo "== 3. a client is served and reported"
run_sh "${NET}-client" "${CLIENT_IP}" --cap-add NET_ADMIN "${IMAGE}" -c 'sleep 600' >/dev/null
docker exec "${NET}-client" chronyd -Q -t 10 "server ${HOLDER_IP} iburst maxsamples 1" > "${WORK}/q1.txt" 2>&1 \
    || fail "client query to the app was not answered: $(cat "${WORK}/q1.txt")"
for _ in $(seq 1 30); do
    has_log "CLIENT_NEW addr=${CLIENT_IP}" && break
    sleep 1
done
has_log "CLIENT_NEW addr=${CLIENT_IP}" || fail "no CLIENT_NEW in the app log"
has_log "SYNC_STATUS ref=" || fail "no SYNC_STATUS in the app log"
docker exec "${NET}-log" grep -Eq "^<102>1 [0-9T:-]+Z [^ ]+ chrony - CLIENT_NEW - addr=${CLIENT_IP} " /tmp/syslog.txt \
    || fail "no RFC 5424 CLIENT_NEW on the syslog listener: $(docker exec "${NET}-log" cat /tmp/syslog.txt)"
ok "client answered, CLIENT_NEW in the app log and on syslog"

echo "== 4. NTP to another server is redirected"
grep -q -- '-j CHRONY_NTP_REDIRECT' <<< "$(docker exec "${NET}-app" iptables -t nat -S PREROUTING)" || fail "no jump to the redirect chain"
docker exec "${NET}-client" ip route add "${FAKE_SERVER}/32" via "${HOLDER_IP}"
docker exec "${NET}-client" chronyd -Q -t 10 "server ${FAKE_SERVER} iburst maxsamples 1" > "${WORK}/q2.txt" 2>&1 \
    || fail "a query to ${FAKE_SERVER} was not answered through the redirect: $(cat "${WORK}/q2.txt")"
hits="$(docker exec "${NET}-app" iptables -t nat -L CHRONY_NTP_REDIRECT -v -n -x | awk '$NF == "ports" || /redir ports/ {print $1; exit}')"
if [[ ! "${hits}" =~ ^[0-9]+$ ]] || (( hits == 0 )); then fail "the redirect rule counted no packets"; fi
ok "query to ${FAKE_SERVER} answered by the app (${hits} packets redirected)"

echo "== 5. a client outside the allow list is not served"
run_sh "${NET}-outsider" "${OUTSIDER_IP}" "${IMAGE}" -c 'sleep 600' >/dev/null
if docker exec "${NET}-outsider" chronyd -Q -t 6 "server ${HOLDER_IP} iburst maxsamples 1" > "${WORK}/q3.txt" 2>&1 \
    && ! grep -q 'No suitable source' "${WORK}/q3.txt"; then
    fail "a client outside the allow list was answered: $(cat "${WORK}/q3.txt")"
fi
ok "outsider refused"

echo "== 6. stopping the app removes the chain"
docker stop -t 20 "${NET}-app" >/dev/null
has_log "chain CHRONY_NTP_REDIRECT removed" || fail "finish did not report removing the chain"
if grep -q CHRONY_NTP_REDIRECT <<< "$(docker exec "${NET}-holder" iptables -t nat -S 2>/dev/null)"; then
    fail "the redirect chain survived the app: $(docker exec "${NET}-holder" iptables -t nat -S)"
fi
ok "chain and jump gone from the shared namespace"

echo "== all smoke checks passed"
