# Changelog

## 2026.12.12.2

- Fix: the app stopped at start with `init-chrony/run: Permission denied`
  (exit 126) when installed from the Marketplace, because that copy of the
  files carries no executable bits. The image now sets them on every s6
  `run` and `finish` script, and CI builds from a copy with all file modes
  set to 0644.

## 2026.12.12.1

First release of the fork of `hassio-addons/app-chrony` v6.1.0.

- `host_network: true` and no Docker port mapping; chrony answers on the
  host's own addresses.
- An `allow` option (default `192.168.0.0/16`) replaces `allow all`.
- Drift file and tracking, measurements and statistics logs under
  `/data/chrony`; command socket bound to `127.0.0.1`.
- A second service, the emitter, logs new, stale and returning clients and
  stratum, leap and offset changes, to the app log and optionally as RFC 5424
  UDP syslog.
- Opt-in `enforce_interfaces`: one nat chain, `CHRONY_NTP_REDIRECT`,
  redirects inbound UDP 123 on the listed interfaces to chrony and is removed
  when chrony stops. Adds `NET_ADMIN`.
- `set_system_clock` now defaults to `false`; see DOCS.md for the one clock
  discipliner rule.
- `build.yaml` removed; the Dockerfile pins the base image by digest and sets
  `io.hass.type="app"`.
