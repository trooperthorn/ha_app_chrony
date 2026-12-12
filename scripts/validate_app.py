"""Check the app's config.yaml, translations and build layout against the rules in docs/operations.md."""

from pathlib import Path
import re
import sys

import yaml

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "chrony"
EXPECTED_PRIVILEGED = {"SYS_TIME", "NET_ADMIN"}
FORBIDDEN_KEYS = ("full_access", "docker_api", "host_pid", "host_uts", "kernel_modules", "apparmor", "hassio_role")


def main() -> int:
    errors: list[str] = []
    for path in (APP / "config.yaml", APP / "translations" / "en.yaml", ROOT / "repository.yaml"):
        yaml.safe_load(path.read_text(encoding="utf-8"))
    cfg = yaml.safe_load((APP / "config.yaml").read_text(encoding="utf-8"))
    tr = yaml.safe_load((APP / "translations" / "en.yaml").read_text(encoding="utf-8"))["configuration"]

    if cfg["slug"] != APP.name:
        errors.append(f"slug {cfg['slug']!r} does not match the directory {APP.name!r}")
    if not re.fullmatch(r"\d{4}\.\d{2}\.\d{2}\.\d+", str(cfg["version"])):
        errors.append(f"version {cfg['version']!r} is not CalVer YYYY.MM.DD.N")
    for key in cfg["options"]:
        if key not in cfg["schema"]:
            errors.append(f"option {key} has no schema")
    for key, rule in cfg["schema"].items():
        optional = isinstance(rule, str) and rule.endswith("?")
        if key not in cfg["options"] and not optional:
            errors.append(f"schema {key} has no default and is not optional")
        if key not in tr:
            errors.append(f"schema {key} has no translation")

    if cfg.get("host_network") is not True:
        errors.append("host_network must be true; the redirect and replies depend on it")
    if "ports" in cfg:
        errors.append("ports must not be set with host_network")
    if set(cfg.get("privileged", [])) != EXPECTED_PRIVILEGED:
        errors.append(f"privileged must be exactly {sorted(EXPECTED_PRIVILEGED)}")
    for key in FORBIDDEN_KEYS:
        if key in cfg:
            errors.append(f"{key} must not be set")

    if (APP / "build.yaml").exists() or (APP / "build.json").exists():
        errors.append("build.yaml is retired; FROM, ARG and LABEL belong in the Dockerfile")
    dockerfile = (APP / "Dockerfile").read_text(encoding="utf-8")
    if not re.search(r"^ARG BUILD_FROM=\S+@sha256:[0-9a-f]{64}$", dockerfile, re.M):
        errors.append("the Dockerfile must default BUILD_FROM to a digest-pinned base")
    if 'io.hass.type="app"' not in dockerfile:
        errors.append('the Dockerfile must label io.hass.type="app"')

    conf = (APP / "rootfs" / "etc" / "chrony" / "chrony.conf").read_text(encoding="utf-8")
    if re.search(r"^\s*allow\s+all\b", conf, re.M):
        errors.append("chrony.conf must not contain allow all")

    for error in errors:
        print(f"::error::{error}")
    if not errors:
        print("config, translations, privileges and build layout OK")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
