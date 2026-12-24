#!/usr/bin/env python3
"""Freeze the actual package_config resolution and resolved package bytes."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import stat
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse


PIN = "54339a38f2c8df4fd52243ece1e813cc4eeeaa86"
EXCLUDED_DIRS = {".dart_tool", ".git", "build", "node_modules"}
REPARSE = 0x400


def read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8-sig"))


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def is_reparse(path: Path) -> bool:
    info = path.lstat()
    if stat.S_ISLNK(info.st_mode):
        return True
    return bool(getattr(info, "st_file_attributes", 0) & REPARSE)


def checked_path(path: Path) -> Path:
    # Normalize URI dot segments without dereferencing filesystem links.
    # Path.resolve() would otherwise erase a junction from the recorded root.
    absolute = Path(os.path.abspath(path))
    for part in (*reversed(absolute.parents), absolute):
        if part.exists() or part.is_symlink():
            if is_reparse(part):
                raise ValueError(f"Reparse point in resolved dependency path: {part}")
    return absolute


def local_uri_path(uri: str, base: Path) -> Path:
    parsed = urlparse(uri)
    if parsed.scheme not in ("", "file"):
        raise ValueError(f"Non-local package root URI is unsupported: {uri}")
    if parsed.scheme == "file":
        raw = unquote(parsed.path)
        if os.name == "nt" and re.match(r"^/[A-Za-z]:/", raw):
            raw = raw[1:]
        if parsed.netloc and parsed.netloc.lower() != "localhost":
            raise ValueError(f"Non-local package root URI is unsupported: {uri}")
        result = Path(raw)
    else:
        result = base / unquote(parsed.path)
    if parsed.query or parsed.fragment:
        raise ValueError(f"Unexpected query or fragment in package root URI: {uri}")
    return checked_path(result)


def package_files(root: Path) -> list[dict]:
    root = checked_path(root)
    if not root.is_dir() or is_reparse(root):
        raise ValueError(f"Resolved package root is missing or a reparse point: {root}")
    records: list[dict] = []
    for current, directories, filenames in os.walk(root, topdown=True, followlinks=False):
        current_path = Path(current)
        kept: list[str] = []
        for name in sorted(directories):
            child = current_path / name
            if name in EXCLUDED_DIRS:
                continue
            if is_reparse(child):
                raise ValueError(f"Reparse directory in resolved package: {child}")
            kept.append(name)
        directories[:] = kept
        for name in sorted(filenames):
            path = current_path / name
            if is_reparse(path):
                raise ValueError(f"Reparse file in resolved package: {path}")
            records.append(
                {
                    "relativePath": path.relative_to(root).as_posix(),
                    "path": str(path.resolve()),
                    "bytes": path.stat().st_size,
                    "sha256": sha256_file(path),
                }
            )
    records.sort(key=lambda row: row["relativePath"])
    return records


def build_manifest(
    package_config: Path,
    pubspec: Path,
    lock: Path,
    source_identity_path: Path,
) -> dict:
    source_identity_path = checked_path(source_identity_path)
    package_config = checked_path(package_config)
    pubspec = checked_path(pubspec)
    lock = checked_path(lock)
    identity = read_json(source_identity_path)
    if identity.get("pin") != PIN:
        raise ValueError("Source identity does not contain the exact upstream pin")
    staged = checked_path(Path(identity["staged"]))
    expected_example = (staged / "example").resolve()
    if package_config.resolve().parent.parent != expected_example:
        raise ValueError("package_config.json must be the staged example/.dart_tool/package_config.json")
    if pubspec.resolve().parent != expected_example or lock.resolve().parent != expected_example:
        raise ValueError("pubspec.yaml and pubspec.lock must belong to the staged example")
    for path in (package_config, pubspec, lock):
        if not path.is_file() or is_reparse(path):
            raise ValueError(f"Dependency input is missing or a reparse point: {path}")
    identity_files = identity.get("files", {})
    for key, path in (
        ("example/pubspec.yaml", pubspec),
        ("example/pubspec.lock", lock),
    ):
        if identity_files.get(key) != sha256_file(path):
            raise ValueError(f"{key} does not match the frozen source identity")

    config = read_json(package_config)
    packages = config.get("packages")
    if not isinstance(packages, list) or not packages:
        raise ValueError("package_config.json contains no resolved packages")
    names = [item.get("name") for item in packages]
    if any(not isinstance(name, str) or not name for name in names) or len(set(names)) != len(names):
        raise ValueError("Resolved package names must be unique and non-empty")

    resolved: list[dict] = []
    canonical: list[str] = []
    total_bytes = 0
    total_files = 0
    for item in sorted(packages, key=lambda value: value["name"]):
        name = item["name"]
        root = local_uri_path(item["rootUri"], package_config.parent)
        files = package_files(root)
        root_canonical = "\n".join(
            f"{row['relativePath']}\t{row['bytes']}\t{row['sha256']}" for row in files
        )
        root_digest = hashlib.sha256(root_canonical.encode("utf-8")).hexdigest()
        resolved.append(
            {
                "name": name,
                "rootPath": str(root),
                "packageUri": item.get("packageUri"),
                "languageVersion": item.get("languageVersion"),
                "fileCount": len(files),
                "bytes": sum(row["bytes"] for row in files),
                "sha256": root_digest,
                "files": files,
            }
        )
        for row in files:
            canonical.append(f"{name}\t{row['relativePath']}\t{row['bytes']}\t{row['sha256']}")
            total_bytes += row["bytes"]
            total_files += 1

    digest = hashlib.sha256("\n".join(canonical).encode("utf-8")).hexdigest()
    return {
        "schema": 1,
        "pin": PIN,
        "sourceDigest": identity["sourceDigest"],
        "staged": str(staged),
        "packageConfigPath": str(package_config.resolve()),
        "packageConfigSha256": sha256_file(package_config),
        "packageConfigVersion": config.get("configVersion"),
        "pubspecPath": str(pubspec.resolve()),
        "pubspecSha256": sha256_file(pubspec),
        "lockPath": str(lock.resolve()),
        "lockSha256": sha256_file(lock),
        "packageCount": len(resolved),
        "fileCount": total_files,
        "bytes": total_bytes,
        "resolvedPackagesSha256": digest,
        "packages": resolved,
    }


def verify_build_transition(before: dict, after: dict, identity: dict) -> dict:
    """Compare actual resolutions across a build, retaining generated deltas.

    Native Flutter generates runner inputs in the local project; they are not
    changes to the externally resolved dependency tree. Both complete byte
    inventories are retained, with only the known generated paths classified.
    """
    for key in ("pin", "sourceDigest", "staged", "packageConfigSha256",
                "pubspecSha256", "lockSha256", "packageConfigVersion"):
        if before[key] != after[key]:
            raise ValueError(f"Build changed dependency identity: {key}")
    if identity["sourceDigest"] != after["sourceDigest"]:
        raise ValueError("Transition source identity mismatch")
    old = {p["name"]: p for p in before["packages"]}
    new = {p["name"]: p for p in after["packages"]}
    if old.keys() != new.keys():
        raise ValueError("Build changed resolved package names")
    authored = identity["files"]
    generated = []
    external = []
    local_names = {"liquidglass_ui": "", "liquidglass_ui_example": "example/"}
    known_generated = {
        "example/.flutter-plugins-dependencies",
        "example/windows/flutter/generated_plugin_registrant.cc",
        "example/windows/flutter/generated_plugin_registrant.h",
        "example/windows/flutter/generated_plugins.cmake",
    }
    for name, current in new.items():
        previous = old[name]
        for key in ("rootPath", "packageUri", "languageVersion"):
            if current[key] != previous[key]:
                raise ValueError(f"Build changed resolved package metadata: {name}/{key}")
        if name not in local_names:
            if current != previous:
                raise ValueError(f"Build changed external dependency bytes: {name}")
            external.append({"name": name, "sha256": current["sha256"]})
            continue
        prefix = local_names[name]
        expected_root = Path(identity["staged"]) / prefix
        if Path(current["rootPath"]) != expected_root:
            raise ValueError(f"Local package outside frozen stage: {name}")
        a = {prefix + f["relativePath"]: f for f in previous["files"]}
        b = {prefix + f["relativePath"]: f for f in current["files"]}
        for path, digest in authored.items():
            if path.startswith(prefix) and (path not in a or path not in b or
                    a[path]["sha256"] != digest or b[path]["sha256"] != digest):
                raise ValueError(f"Frozen authored file changed: {path}")
        for path in sorted(a.keys() | b.keys()):
            if path in authored:
                continue
            if path not in known_generated and not path.startswith("example/windows/flutter/ephemeral/"):
                raise ValueError(f"Unmanifested local package file: {path}")
            if a.get(path) != b.get(path):
                generated.append({"package": name, "path": path,
                                  "before": a.get(path), "after": b.get(path)})
    if not set(local_names).issubset(new):
        raise ValueError("Resolved package closure lacks both staged local packages")
    return {"status": "verified", "sourceDigest": identity["sourceDigest"],
            "beforeClosure": before["resolvedPackagesSha256"],
            "afterClosure": after["resolvedPackagesSha256"],
            "externalPackages": external, "generatedLocalDeltas": generated}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-config", required=True, type=Path)
    parser.add_argument("--pubspec", required=True, type=Path)
    parser.add_argument("--lock", required=True, type=Path)
    parser.add_argument("--source-identity", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--verify-build-from", type=Path)
    args = parser.parse_args()
    try:
        result = build_manifest(
            args.package_config,
            args.pubspec,
            args.lock,
            args.source_identity,
        )
        if args.out.exists():
            raise ValueError(f"Refusing to overwrite dependency manifest: {args.out}")
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
        if args.verify_build_from:
            transition = verify_build_transition(read_json(args.verify_build_from), result,
                                                 read_json(args.source_identity))
            transition_path = args.out.with_name(args.out.stem + "-transition.json")
            with transition_path.open("x", encoding="utf-8") as stream:
                json.dump(transition, stream, indent=2)
                stream.write("\n")
        print(
            f"DEPENDENCY_MANIFEST_OK packages={result['packageCount']} "
            f"files={result['fileCount']} bytes={result['bytes']} "
            f"sha256={result['resolvedPackagesSha256']}"
        )
        return 0
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as error:
        print(f"DEPENDENCY_MANIFEST_FAILED {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
