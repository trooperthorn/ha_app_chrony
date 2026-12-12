# chrony (local NTP with logging)

A local NTP server for the networks the Home Assistant host routes. It is a
fork of the Home Assistant Community App `hassio-addons/app-chrony` (v6.1.0,
chrony 4.8 on Alpine) that adds three things the stock app cannot do:

- it logs chrony's sync status (tracking, measurements and statistics files
  under `/data`);
- it reports NTP clients and sync-status changes to the app log and, when
  configured, as RFC 5424 syslog to a receiver such as the HA SOC Probe;
- it can force NTP on chosen interfaces to itself with one firewall chain it
  owns and removes when it stops.

This app is marked experimental: it has passed its container tests, but it
has not yet run on a live Home Assistant OS host.

## Rules before you install

### Exactly one clock discipliner

Only one program may steer the host clock. Home Assistant OS runs its own NTP
client (`systemd-timesyncd`). If this app also steers the clock, two daemons
fight over one clock and the offset you log is no longer trustworthy.

- Leave `set_system_clock` at `false` (the default) when Home Assistant OS
  NTP is on. The app then serves time and logs, but never touches the clock.
- Set it to `true` only after turning Home Assistant OS NTP off, and then
  point this app at a good source. Check with `ha host info` that
  `use_ntp` reports what you intended.

The upstream app defaults `set_system_clock` to `true`. This fork defaults it
to `false` for the reason above.

### Stop the stock chrony app first

With `host_network: true` this app binds UDP 123 on the host itself. The stock
app publishes the same port through Docker. Both cannot hold it, so stop the
stock app (or any other NTP server on the host) before starting this one.

### Security rating 3

The Supervisor rates every app from 1 to 8, starting at 5. This app's
settings change it as follows:

| Setting | Why the app needs it | Effect |
| --- | --- | --- |
| `host_network: true` | chrony must answer on the host's own addresses, and a redirect to a local port only reaches a process in the host's network namespace | -1 |
| `privileged: NET_ADMIN` | creating and removing the redirect chain | -1 |
| `privileged: SYS_TIME` | setting the clock when `set_system_clock` is on | 0 |
| no custom AppArmor profile | not written yet; see `docs/backlog.md` | 0 |

The result is **3**. The stock app rates 5. `NET_ADMIN` is granted whether or
not `enforce_interfaces` is used, because privileges in `config.yaml` cannot
depend on an option. The reasoning is in `docs/security.md` in the
repository.

## Installation

1. Add this repository to the app store:
   [![Add repository][repo-badge]][repo-link]
2. Stop the stock chrony app if it runs.
3. Install "chrony (local NTP with logging)", set the options below, and
   start it.
4. Read the app log: it shows `Starting chronyd...` and, after one emitter
   interval, a `SYNC_STATUS` line.

## Options

Example for a Stratum 2 server that follows one local Stratum 1 source and
serves two networks:

```yaml
set_system_clock: false
mode: server
ntp_server:
  - 10.0.0.2
allow:
  - 192.168.10.0/24
  - 192.168.20.0/24
emitter_interval_seconds: 60
client_stale_minutes: 60
offset_threshold_ms: 10
syslog_host: 192.168.10.5
syslog_port: 5514
enforce_interfaces: []
```

### `log_level`, `set_system_clock`, `mode`, `ntp_pool`, `ntp_server`

As in the upstream app. `mode: pool` uses `ntp_pool`; `mode: server` uses the
`ntp_server` list. `set_system_clock` is covered above.

### `allow`

Networks chrony answers, as addresses or CIDR subnets. This replaces the
upstream `allow all`. A client outside the list gets no reply. The default is
`192.168.0.0/16`. An entry that is not an address or subnet stops the app at
start with an error.

### `emitter_interval_seconds`

How often the emitter reads `chronyc -c tracking` and `chronyc -c clients`
and compares them with the previous read. Default 60, range 10 to 3600.

### `client_stale_minutes`

A client that has sent nothing for this long is logged once as stale.
Default 60. Most devices poll every 1 to 17 minutes; a longer value suits
devices that poll daily.

### `offset_threshold_ms`

An absolute system clock offset above this many milliseconds is logged as a
warning, and its return below it as a recovery. Default 10.

### `syslog_host` and `syslog_port`

When `syslog_host` is set, every event is also sent as one RFC 5424 message
over UDP to that host and port. The HA SOC Probe's receiver listens on UDP
5514 by default. Empty sends nothing. UDP gives no delivery guarantee; the
app log always has every event.

### `enforce_interfaces`

Host interfaces whose inbound NTP (UDP 123) is redirected to this app,
whatever server the device asked for. This catches devices with hard-coded
NTP servers. Empty (the default) adds no firewall rule.

- List only interfaces that carry client networks. Leave out the interface
  that reaches your upstream source, so that tier is never redirected.
- Find the names with `ip -br addr` on the host.
- Requests already in flight to another server keep going there until their
  connection-tracking entry expires (about a minute or two for UDP).
- IPv4 only. NTP over IPv6 is not redirected.

## What the app does to the host

With `enforce_interfaces` empty, nothing is changed on the host beyond the
listening socket.

With `enforce_interfaces` set, at start the app creates one nat chain,
`CHRONY_NTP_REDIRECT`, with one rule per interface
(`-i <iface> -p udp --dport 123 -j REDIRECT --to-ports 123`), and inserts one
jump to it at the top of `PREROUTING`. It first removes any copy left from an
earlier run. When chronyd stops, for any reason, the service's finish script
removes the jump and the chain. Nothing is written to persistent host
storage: the app's start is what makes the rule exist.

### Rollback

1. Stop the app. The finish script removes the chain.
2. If the app was killed without running its finish script (for example a
   forced kill or a power loss), the rule does not survive a host reboot
   either. To remove it at once, on the host:

   ```bash
   iptables -t nat -D PREROUTING -j CHRONY_NTP_REDIRECT
   iptables -t nat -F CHRONY_NTP_REDIRECT
   iptables -t nat -X CHRONY_NTP_REDIRECT
   ```

3. Start the stock chrony app again if you want it back.

Unverified: whether the host's iptables uses the nft or the legacy backend.
The app uses the nft backend. Check on the host with `iptables -V` and
`iptables -t nat -S` before enabling enforcement.

## Events

Each event is one line in the app log, `<SEVERITY>: <EVENT> key=value...`,
and with syslog configured one RFC 5424 message with facility 12 (NTP),
APP-NAME `chrony` and MSGID set to the event name.

| Event | Severity | When |
| --- | --- | --- |
| `SYNC_STATUS` | info | First read after start: reference, stratum, leap status, offset |
| `STRATUM_CHANGE` | notice | Stratum differs from the previous read |
| `LEAP_CHANGE` | warning, or notice when it returns to `Normal` | Leap status changes, including to and from `Not synchronised` |
| `OFFSET_HIGH` / `OFFSET_OK` | warning / notice | The offset crosses `offset_threshold_ms` |
| `CLIENT_NEW` | info | An address chrony has served appears for the first time |
| `CLIENT_STALE` | notice | A client has been silent for `client_stale_minutes` |
| `CLIENT_RETURNED` | info | A stale client is heard again |
| `CHRONYC_UNAVAILABLE` / `CHRONYC_AVAILABLE` | warning / notice | The emitter cannot read chronyd, and when it can again |

chrony keeps its client table in memory, so after a restart every client is
reported as new again. The table holds up to about 1 MiB of entries
(`clientloglimit`).

## Files under `/data`

| Path | Content |
| --- | --- |
| `/data/chrony/chrony.drift` | Frequency correction, so a restart converges faster |
| `/data/chrony/log/tracking.log` | One line per clock update: reference, stratum, offset, frequency |
| `/data/chrony/log/measurements.log` | Raw measurements per source |
| `/data/chrony/log/statistics.log` | Regression statistics per source |

The emitter rotates each log above 5 MiB to `<name>.log.1` (one generation).
The log directory is left out of app backups.

## Reading chrony directly

chronyd's command socket is bound to `127.0.0.1` only, and `cmdallow`
admits only that address. Inside the app container:

```bash
chronyc tracking
chronyc sources -v
chronyc clients
chronyc serverstats
```

## License

MIT. The original app is Copyright (c) 2019-2026 Paul Sinclair; see
`LICENSE.md` in the repository.

[repo-badge]: https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg
[repo-link]: https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2Ftrooperthorn%2Fha_app_chrony
