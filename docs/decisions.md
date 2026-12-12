# Decisions

## 2026-12-12: fork the app rather than replace the daemon

chrony already runs on the Stratum 1 Pi and is the only candidate with both
a refclock in service and a built-in per-client table. The stock app's
packaging, not the daemon, blocks logging. Rejected: ntpsec (would replace a
working Stratum 1), ntpd-rs (no refclock in the Debian Trixie build),
redirecting straight to the Pi (no local fallback). Source: the ha_Int_soc
NTP report of the same date.

## 2026-12-12: `set_system_clock` defaults to `false`

Upstream defaults to `true`, and Home Assistant OS has its own NTP client on
by default, so the upstream default makes two disciplines of one clock.
Rejected: keeping upstream's default and documenting the conflict.

## 2026-12-12: drift file and logs in `/data/chrony`, not `/data`

chronyd writes them after dropping to the `chrony` user. Rejected: making
`/data` itself writable by that user, or running chronyd as root.

## 2026-12-12: the emitter is bash and sends syslog through `/dev/udp`

The base image has bash and BusyBox awk; adding Python or a
network client for one UDP datagram per event would grow the image and its
scan surface. Rejected: util-linux `logger` (an extra package), Python.

## 2026-12-12: redirect lifetime tied to chronyd

The chain is created in the `chrony` service's `run` script and removed in
its `finish` script, so the redirect never outlives the server it points at.
Rejected: a separate oneshot service (its lifetime would not follow chronyd
restarts) and a persistent host rule (a production host change that outlives
the app).

## 2026-12-12: nft backend only

Alpine's `iptables` package is the nft backend. Rejected: auto-detecting a
legacy backend, until the host check in `operations.md` shows it is needed.

## 2026-12-12: no custom AppArmor profile yet

A profile would add one point to the rating, but it cannot be exercised in CI
and a wrong profile could block chronyd or iptables on the live host. Listed
in `backlog.md`.
