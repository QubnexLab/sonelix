"""Generate a CycloneDX SBOM for Sonelix from the committed lockfiles.

The mobile app ships a Flutter/Dart layer plus two Rust layers (the core engine
and the FFI bridge), so one SBOM has to merge Cargo and Pub packages. Nothing
here talks to the network: every component comes from a lockfile that is already
in the repository, which keeps the release job reproducible and offline-safe.

Usage (from the repository root):

    python mobile/tool/generate_sbom.py \
        --cargo-lock Cargo.lock \
        --cargo-lock mobile/rust/Cargo.lock \
        --cargo-lock mobile/ffi/Cargo.lock \
        --pubspec-lock mobile/app/pubspec.lock \
        --app-pubspec mobile/app/pubspec.yaml \
        --output sbom.cdx.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import uuid
from pathlib import Path

# A fixed namespace keeps the serial number stable for identical inventories:
# regenerating the SBOM from the same lockfiles yields the same document.
SERIAL_NAMESPACE = uuid.UUID("6f9619ff-8b86-d011-b42d-00c04fc964ff")

_CARGO_PACKAGE = re.compile(r"^\[\[package\]\]$")
_CARGO_NAME = re.compile(r'^name\s*=\s*"([^"]+)"$')
_CARGO_VERSION = re.compile(r'^version\s*=\s*"([^"]+)"$')
_CARGO_SOURCE = re.compile(r'^source\s*=\s*"([^"]+)"$')
_PUB_PACKAGE = re.compile(r"^  ([A-Za-z0-9_]+):$")
_PUB_VERSION = re.compile(r'^    version:\s*"([^"]+)"$')
_PUB_SOURCE = re.compile(r"^    source:\s*(\S+)$")
_PUBSPEC_VERSION = re.compile(r"^version:\s*(\S+)\s*$")


def parse_cargo_lock(path: Path) -> list[dict]:
    """Return registry packages from a Cargo.lock.

    Workspace members and path dependencies have no ``source`` and are left
    out: they are the code being shipped, not third-party components.
    """
    packages: list[dict] = []
    current: dict = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if _CARGO_PACKAGE.match(stripped):
            current = {}
            continue
        if match := _CARGO_NAME.match(stripped):
            current["name"] = match.group(1)
        elif match := _CARGO_VERSION.match(stripped):
            current["version"] = match.group(1)
        elif match := _CARGO_SOURCE.match(stripped):
            current["source"] = match.group(1)
            if "registry" in match.group(1) and "name" in current and "version" in current:
                packages.append({
                    "name": current["name"],
                    "version": current["version"],
                    "ecosystem": "cargo",
                })
    return packages


def parse_pubspec_lock(path: Path) -> list[dict]:
    """Return hosted Pub packages from a pubspec.lock.

    The lockfile is small YAML, and only the ``packages:`` map is needed, so a
    line-oriented reader avoids depending on PyYAML on the runner.
    """
    packages: list[dict] = []
    in_packages = False
    current: dict | None = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.rstrip() == "packages:":
            in_packages = True
            continue
        if not in_packages:
            continue
        if line and not line.startswith(" "):
            in_packages = False  # reached `sdks:` or the end
            continue
        if match := _PUB_PACKAGE.match(line):
            current = {"name": match.group(1)}
            continue
        if current is None:
            continue
        if match := _PUB_VERSION.match(line):
            current["version"] = match.group(1)
        elif match := _PUB_SOURCE.match(line):
            current["source"] = match.group(1)
        # `source` comes before `version` in pubspec.lock, so wait for both.
        if current.get("source") == "hosted" and "version" in current:
            packages.append({
                "name": current["name"],
                "version": current["version"],
                "ecosystem": "pub",
            })
            current = None
    return packages


def app_version(pubspec: Path) -> str:
    for line in pubspec.read_text(encoding="utf-8").splitlines():
        if match := _PUBSPEC_VERSION.match(line):
            return match.group(1)
    raise ValueError(f"{pubspec}: no version")


def _purl(component: dict) -> str:
    return f"pkg:{component['ecosystem']}/{component['name']}@{component['version']}"


def build_bom(components: list[dict], version: str, timestamp: str) -> dict:
    unique = {}
    for component in components:
        purl = _purl(component)
        unique[purl] = {
            "type": "library",
            "bom-ref": purl,
            "name": component["name"],
            "version": component["version"],
            "purl": purl,
        }
    ordered = [unique[key] for key in sorted(unique)]
    serial = uuid.uuid5(SERIAL_NAMESPACE, "\n".join(ordered_component["purl"] for ordered_component in ordered))
    return {
        "bomFormat": "CycloneDX",
        "specVersion": "1.5",
        "serialNumber": f"urn:uuid:{serial}",
        "version": 1,
        "metadata": {
            "timestamp": timestamp,
            "tools": {"components": [{
                "type": "application",
                "name": "generate_sbom.py",
                "version": "1",
                "vendor": "QubnexLab",
            }]},
            "component": {
                "type": "application",
                "bom-ref": f"pkg:generic/sonelix@{version}",
                "name": "Sonelix",
                "version": version,
            },
        },
        "components": ordered,
    }


def default_timestamp() -> str:
    epoch = os.environ.get("SOURCE_DATE_EPOCH")
    if epoch:
        from datetime import datetime, timezone
        return datetime.fromtimestamp(int(epoch), timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    from datetime import datetime, timezone
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cargo-lock", action="append", default=[], type=Path)
    parser.add_argument("--pubspec-lock", action="append", default=[], type=Path)
    parser.add_argument("--app-pubspec", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--timestamp", default=None)
    args = parser.parse_args(argv)

    components: list[dict] = []
    for path in args.cargo_lock:
        components.extend(parse_cargo_lock(path))
    for path in args.pubspec_lock:
        components.extend(parse_pubspec_lock(path))

    bom = build_bom(components, app_version(args.app_pubspec), args.timestamp or default_timestamp())
    text = json.dumps(bom, indent=2, sort_keys=True) + "\n"
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(text, encoding="utf-8", newline="\n")
    digest = hashlib.sha256(text.encode("utf-8")).hexdigest()
    print(f"{args.output}: {len(bom['components'])} components, sha256 {digest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
