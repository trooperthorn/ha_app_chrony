# ha_app_chrony

Home Assistant app: fork of `hassio-addons/app-chrony` v6.1.0 that logs
chrony's sync status and clients and can redirect NTP on chosen host
interfaces to itself. Read `docs/README.md` first; `docs/decisions.md` holds
the reasons behind every deviation from upstream.

- The Home Assistant host is production (house DNS and IoT gateway). Never
  install, start or reconfigure this app there without the owner's explicit
  yes and a written rollback (`chrony/DOCS.md`, Rollback).
- `chrony/config.yaml` `version` is the only version field (`.release.json`).
- Gate: `scripts/validate_app.py`, then build the image and run
  `scripts/emitter_test.sh` and `scripts/smoke_test.sh` (Docker in WSL on the
  workstation).
- Keep upstream's file layout so `git merge upstream/main` stays small.

House rules: no em dashes, no attribution footers, no model names in
committed files. Complete sentences; label unverified things as unverified.
