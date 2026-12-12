# Security

## Rating

The Supervisor's security rating for this app is 3 (start 5, -1 for
`host_network`, -1 for `NET_ADMIN`; `SYS_TIME` does not count, there is no
ingress and no custom AppArmor profile). The stock app rates 5. The table and
reasons are in `chrony/DOCS.md`; the rating rules are those of the
contributors documentation page "Security rating", read 2026-12-03.

## Privileges and why

| Grant | Used for | Exposure |
| --- | --- | --- |
| `host_network: true` | chronyd answers on the host's addresses; REDIRECT reaches it | chronyd binds UDP 123 on every host interface, including the upstream link; the `allow` list decides who gets an answer. The command port 323 binds the host's loopback, so other host-network processes can send read-only monitoring commands; `cmdallow 127.0.0.1` admits nothing else |
| `NET_ADMIN` | the redirect chain | The app could change any host firewall rule. Its code touches only the `CHRONY_NTP_REDIRECT` chain and one jump in nat `PREROUTING` |
| `SYS_TIME` | `set_system_clock: true` | Unchanged from upstream |
| `hassio_api: true` (default role) | bashio reads options and app info | Unchanged from upstream |

## Input validation

Options are written into `chrony.conf` and passed to `iptables`, so
`init-chrony` checks them before anything is written: `allow` entries must be
an address or CIDR subnet, `enforce_interfaces` entries an interface name of
at most 15 characters from `[A-Za-z0-9_.@-]`, `syslog_host` a host name or
address. A failing entry stops the app at start. Upstream's `ntp_server` and
`ntp_pool` are written as upstream writes them.

## What the redirect enforces and what it does not

Enforced: an IPv4 NTP request that arrives on a listed interface is answered
by this app, whatever destination the device used.

Not enforced:

- NTP over IPv6;
- NTS (chrony is built without NTS here) and any time source over another
  protocol, such as HTTPS date headers or GPS;
- traffic on interfaces that are not listed;
- in-flight flows that already have a conntrack entry, until it expires.

The redirect is the strongest of the layered controls in the source report
(redirect, DHCP option 42, DNS overrides, optional NTS-KE block). The others
are outside this app.

## Logs as evidence

The emitter's events and chrony's tracking log are time-correctness evidence
(NIST SP 800-53 AU-8). UDP syslog can lose messages; the app log is the
complete record.
