# Operations

## Tests

- `scripts/emitter_test.sh <image>` runs the emitter against a stub chronyc
  inside the image: first run, silence when nothing changed, stale and
  returned clients, stratum, leap and offset changes, chronyc failure, and
  log rotation.
- `scripts/smoke_test.sh <image>` runs the whole app under s6 on a private
  Docker network, with a static stand-in for the Supervisor API (bashio reads
  options from it), a second chronyd as the source, a client, a UDP syslog
  listener, and a container whose network namespace the app joins in place
  of the host's. It checks start, sync, log files, CLIENT_NEW in the app log
  and on syslog, the redirect of a request addressed to another server, the
  allow list, and removal of the chain when the app stops.
- `scripts/validate_app.py` checks option, schema and translation coverage,
  the exact privilege set, `host_network`, no `ports`, no `build.yaml`, a
  digest-pinned base and `io.hass.type="app"`.

Locally, with Docker (WSL on the workstation):

```bash
docker build -t chrony-fork:test chrony
scripts/emitter_test.sh chrony-fork:test
scripts/smoke_test.sh chrony-fork:test
python scripts/validate_app.py
```

## Releases

A merge to `main` is the release trigger (`release.yml`); the tag is
`v<version>` from `chrony/config.yaml`. `prepare-release.yml` opens the
CalVer bump PR after release-bearing changes under `chrony/` reach `main`; it
needs the release GitHub App variable and secret. Without them, bump the
version on a branch with `python scripts/set_version.py --next-from-tags`
and merge that PR. Upstream's `v6.x` tags remain in the repository and do not
collide with the CalVer tags.

The Supervisor builds the image locally from the tagged tree; there is no
published image and no `image:` key.

## Rebasing on upstream

```bash
git fetch upstream
git merge upstream/main
```

Expect conflicts in the five upstream files named in `design.md`. Upstream
Renovate bumps of the base image land in `build.yaml`, which this fork
deleted; carry the new tag into the Dockerfile `ARG BUILD_FROM` and re-pin
the digest with `docker buildx imagetools inspect`.

The base image pins `libssl3` and `libcrypto3` in its apk world, so
`apk upgrade` does not move them. When the Security workflow's Grype scan
reports a fixed OpenSSL, name the fixed release in the Dockerfile's
`apk add` line. Drop those two pins once a base release carries the fix.

## Before installing on the production host

The Home Assistant host is production (house DNS and the IoT gateway).
Installing or enabling this app there needs the owner's explicit yes and a
written rollback. Run these read-only checks first and record the results:

```bash
ha apps list | grep -i chrony
ha host info | grep -E 'use_ntp|dt_synchronized'
ip -br addr
iptables -V
iptables -t nat -S
ss -ulpn | grep ':123'
```

They answer: which interfaces carry the client networks, which iptables
backend the host uses, whether anything already forwards or filters UDP 123,
what holds port 123 today, and whether Home Assistant OS NTP is on (which
decides `set_system_clock`).
