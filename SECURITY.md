# Security Policy

## Reporting a vulnerability

Do not open a public issue containing exploit details, credentials, private
addresses, or logs. Use GitHub's private vulnerability-reporting feature for
this repository. If private reporting is unavailable, open a minimal issue
asking the maintainer to establish a private channel; omit technical details.

Include the affected version/commit, prerequisites, impact, a minimal
reproduction, and suggested remediation. Remove tokens, API keys, cookies,
usernames, and private network details.

## Response targets

These are project targets, not an SLA: acknowledge critical/high reports in
three business days, establish severity and containment in seven, and publish
a coordinated fix/advisory as soon as safely validated. Lower-severity issues
are prioritized by exploitability and impact.

## Supported version

Only the latest published release and the default branch receive security
fixes. Operators should update Home Assistant and this app promptly and keep
a tested rollback.

## Security boundaries

This app runs on the host network with `NET_ADMIN` and `SYS_TIME`. It serves
NTP to the networks in its `allow` option and, when configured, redirects
inbound NTP on listed interfaces to itself. It is not a firewall: it does not
stop NTP over IPv6, NTS, or other time sources. Its client and sync-status
events are evidence inputs, not proof that every device uses local time. See
`docs/security.md`.
