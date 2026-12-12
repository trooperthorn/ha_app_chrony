# Design

## Changes against upstream

The fork keeps upstream's layout so that rebasing stays small. Upstream files
that changed: `chrony/config.yaml`, `chrony/Dockerfile`,
`chrony/rootfs/etc/chrony/chrony.conf`, the `init-chrony` and `chrony` s6
scripts, and `chrony/DOCS.md`. Added: the `chrony-emitter` s6 service, two
scripts in `/usr/local/bin`, translations, and the repository tooling.

## chrony configuration

The static part of `chrony.conf` holds the drift file, the log directory and
the `log tracking measurements statistics` directive under `/data/chrony`, an
explicit `clientloglimit` of 1 MiB, and the command socket on `127.0.0.1`
with `cmdallow 127.0.0.1`. `init-chrony` appends the sources, as upstream
does, and one `allow` line per entry of the `allow` option.

chronyd drops privileges to the `chrony` user after start. The drift file
and logs are written after that, so they live in `/data/chrony`, which
`init-chrony` creates and gives to that user. Writing them directly under
`/data` would need `/data` itself to be writable by `chrony`.

## The emitter

`/usr/local/bin/chrony-emitter` is a bash loop started by the
`chrony-emitter` s6 longrun, which depends on the `chrony` service. Every
`emitter_interval_seconds` it:

1. runs `chronyc -n -c tracking`; if that fails it reports
   `CHRONYC_UNAVAILABLE` once and skips the rest of the tick;
2. compares stratum, leap status and offset state (above or below the
   threshold) with the previous tick, stored in `/run/chrony-emitter`;
3. runs `chronyc -n -c clients`, keeps rows with at least one NTP packet,
   and classifies each address as active or stale by chrony's own
   seconds-since-last-packet column;
4. reports transitions only (new, stale, returned);
5. rotates any chrony log above 5 MiB and runs `chronyc cyclelogs`.

The first tick runs one interval after start, so the "Not synchronised"
state chronyd always has in its first seconds is not reported on every
restart.

State lives in `/run`, not `/data`, because chrony's client table is in
memory and starts empty after a restart; persisted emitter state would only
hide real "new" events.

Syslog messages are built in bash and written to `/dev/udp/<host>/<port>`,
so no network client is added to the image. Facility 12 is the RFC 5424 NTP
facility. The HA SOC Probe receiver accepts UDP only and drops structured
data, so all fields are in the message as `key=value` text.

## Enforcement

`/usr/local/bin/chrony-redirect add <iface>...` removes any earlier copy,
creates `CHRONY_NTP_REDIRECT` in the nat table, appends one REDIRECT rule per
interface, and inserts one jump at position 1 of `PREROUTING`.
`chrony-redirect remove` deletes every jump, then flushes and deletes the
chain. The `chrony` service's `run` script calls `add` before it execs
chronyd and fails the app if that fails; its `finish` script calls `remove`
whenever chronyd stops. The redirect therefore exists only while chronyd
runs, and a device is never redirected to a server that is not there.

REDIRECT to a local port only works when the server is in the network
namespace that receives the packet, which is why the app uses
`host_network`. With Docker port mapping the packet would need a DNAT into
the container, and a custom PREROUTING DNAT ends nat traversal before
Docker's own chain, so the two would interfere (reasoned in the source
report, not observed).
