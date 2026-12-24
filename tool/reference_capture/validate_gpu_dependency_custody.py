#!/usr/bin/env python3
"""Isolated pinned GPU dependency resolution and notice evidence, not release approval."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from validate_clean_consumer import (
    ROOT, PIN, canonical_digest, checked_path, copy_exact, file_path,
    local_uri_path, observe, package_files, read_json, sdk_identity,
    sha256_file, utc, validate_identity, verify_machine_version, write_json,
)

sys.path.insert(0, str(ROOT / "tool"))
import audit_dependency_notices as notices  # noqa: E402

GPU = "pkg/liquidglass_ui_gpu"
PROBE = "experiments/flutter_gpu_probe"
BASELINE = "pkg/liquidglass_ui"
PROJECTS = {
    GPU: "liquidglass_ui_gpu",
    GPU + "/example": "liquidglass_ui_gpu_example",
    PROBE: "liquid_gpu_probe",
}
KNOWN_GENERATED = {".flutter-plugins", ".flutter-plugins-dependencies"}


def need(condition, message):
    if not condition:
        raise ValueError(message)


def git(*args):
    return subprocess.run(["git", "-C", str(ROOT), *args], check=True,
                          capture_output=True).stdout


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def checkout_matches(data, oid):
    if git_blob(data) == oid:
        return True
    if b"\0" in data:
        return False
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return git_blob(data.replace(b"\r\n", b"\n")) == oid


def committed_inputs(head, relative):
    """Read tracked source from the actual checkout, bound to chosen Git blobs."""
    need(re.fullmatch(r"[0-9a-f]{40}", head), "Expected explicit 40-digit GPU source commit")
    need(git("rev-parse", head + "^{commit}").decode().strip() == head,
         "GPU source commit unavailable")
    entries = {}
    objects = {}
    for row in git("ls-tree", "-r", "-z", head, "--", relative).split(b"\0"):
        if not row:
            continue
        meta, name = row.split(b"\t", 1)
        mode, kind, oid = meta.decode().split()
        path = name.decode("utf-8")
        need(mode in ("100644", "100755") and kind == "blob"
             and path.startswith(relative + "/"), f"Unexpected tracked object: {path}")
        local = path[len(relative) + 1:]
        data = file_path(ROOT / relative, local).read_bytes()
        # Windows text checkout may differ from committed LF; only that
        # transformation is accepted, never a changed source expression.
        need(checkout_matches(data, oid),
             f"Checkout bytes differ from chosen Git source: {path}")
        entries[local] = hashlib.sha256(data).hexdigest()
        objects[local] = oid
    need("pubspec.yaml" in entries and "pubspec.lock" in entries,
         f"Missing tracked package and lock: {relative}")
    need(len(entries) == len({n.casefold() for n in entries}), "Case-colliding source paths")
    return entries, objects


def capture(project, name, sdk, cache, stage, source_maps):
    conf = file_path(project, ".dart_tool/package_config.json")
    lock = file_path(project, "pubspec.lock")
    config_sha = sha256_file(conf)
    lock_sha = sha256_file(lock)
    config = read_json(conf)
    need(config.get("configVersion") == 2, "Unexpected package_config schema")
    locked = notices.lock_records(lock.read_bytes(), name)
    entries = config["packages"]
    names = [entry["name"] for entry in entries]
    need(len(names) == len(set(names)) and set(names) == set(locked) | {name},
         f"Resolved names differ from locked closure: {name}")
    need({"flutter", "flutter_gpu", "sky_engine"}.issubset(locked),
         f"GPU SDK dependency absent: {name}")
    need(config.get("flutterRoot") and local_uri_path(config["flutterRoot"], conf.parent) == sdk,
         "Resolved Flutter root differs from selected SDK")
    need(config.get("flutterVersion") == "3.50.4" and config.get("generatorVersion") == "3.14.4",
         "Unexpected actual package_config SDK identity")
    need(config.get("pubCache") and local_uri_path(config["pubCache"], conf.parent) == cache,
         "Resolved pub cache differs from selected cache")
    expected_local = {
        "liquidglass_ui": stage / BASELINE,
        **{n: stage / p for p, n in PROJECTS.items()},
    }
    resolved = []
    for entry in sorted(entries, key=lambda x: x["name"]):
        package = entry["name"]
        root = local_uri_path(entry["rootUri"], conf.parent)
        rec = locked.get(package, {"source": "project"})
        if rec["source"] == "hosted":
            expected = cache / "hosted/pub.dev" / f"{package}-{rec['version']}"
        elif rec["source"] == "sdk":
            expected = notices.sdk_package_root(sdk, package)
        elif rec["source"] in ("path", "project"):
            need(package in expected_local, f"Unexpected local package: {package}")
            expected = expected_local[package]
            if rec["source"] == "path":
                need(checked_path(project / rec["relativePath"]) == expected,
                     f"Lock path differs from staged layout: {package}")
        else:
            raise ValueError(f"Unreviewed package source: {package}")
        need(root == checked_path(expected) and entry.get("packageUri") == "lib/",
             f"Wrong actual package root/URI: {package}: {root}")
        rows = package_files(root)
        if rec["source"] in ("path", "project"):
            relative = root.relative_to(stage).as_posix()
            expected_files = source_maps.get(relative)
            if expected_files is None and relative == GPU + "/example":
                expected_files = {k[len("example/"):]: v for k, v in source_maps[GPU].items()
                                  if k.startswith("example/")}
            need(expected_files is not None, f"Untracked local package root: {package}")
            actual = {r["relativePath"]: r["sha256"] for r in rows}
            need(all(actual.get(k) == v for k, v in expected_files.items()),
                 f"Staged authored dependency changed: {package}")
            extra = set(actual) - set(expected_files)
            allowed = KNOWN_GENERATED | {"example/" + n for n in KNOWN_GENERATED}
            need(extra.issubset(allowed), f"Unclassified local package bytes: {package}: {sorted(extra)}")
        resolved.append({
            "name": package, "rootPath": str(root), "packageUri": entry["packageUri"],
            "languageVersion": entry.get("languageVersion"), "files": rows,
            "fileCount": len(rows), "bytes": sum(r["bytes"] for r in rows),
            "sha256": canonical_digest([[r["relativePath"], r["bytes"], r["sha256"]] for r in rows]),
        })
    need(sha256_file(conf) == config_sha and sha256_file(lock) == lock_sha,
         "Resolution changed during byte inventory")
    manifest = {
        "pin": PIN, "project": name, "flutterRoot": str(sdk),
        "packageConfigPath": str(conf), "packageConfigSha256": config_sha,
        "packageConfigVersion": config["configVersion"],
        "lockPath": str(lock), "lockSha256": lock_sha,
        "pubspecSha256": sha256_file(project / "pubspec.yaml"),
        "packageCount": len(resolved),
        "fileCount": sum(p["fileCount"] for p in resolved),
        "resolvedPackagesSha256": canonical_digest([[p["name"], p["sha256"]] for p in resolved]),
        "packages": resolved,
    }
    return manifest, locked


def run(args):
    snapshot, sdk, cache, out = map(checked_path, (args.snapshot, args.flutter_root, args.pub_cache, args.out))
    need(snapshot.drive.upper() == sdk.drive.upper() == out.drive.upper() == "D:"
         and out != Path(out.anchor) and not out.exists() and cache.is_dir(),
         "Require existing D: snapshot and SDK, actual pub cache, fresh D: output")
    for root in (ROOT, snapshot, sdk, cache):
        need(not out.is_relative_to(root) and not root.is_relative_to(out),
             f"Output overlaps source, SDK or pub cache: {root}")
    source, identity = validate_identity(snapshot, args.source_digest)
    identity_sha = sha256_file(snapshot / "source-identity.json")
    need("pubspec.lock" in identity["files"], "Frozen baseline lock missing")
    gpu_files, gpu_objects = committed_inputs(args.gpu_head, GPU)
    need({"example/pubspec.yaml", "example/pubspec.lock"}.issubset(gpu_files),
         "Tracked optional example/lock missing")
    source_maps = {BASELINE: identity["files"], GPU: gpu_files}
    objects = {GPU: gpu_objects}
    if args.include_probe:
        source_maps[PROBE], objects[PROBE] = committed_inputs(args.gpu_head, PROBE)
    stage = out / "stage"
    out.mkdir(parents=True, exist_ok=False)
    evidence = out / "evidence"
    evidence.mkdir()
    temp = out / "temp"
    temp.mkdir()
    env = dict(os.environ, TEMP=str(temp), TMP=str(temp), FLUTTER_ROOT=str(sdk),
               PUB_CACHE=str(cache), FLUTTER_SUPPRESS_ANALYTICS="true", CI="true")
    env["PATH"] = str(sdk / "bin") + os.pathsep + env.get("PATH", "")
    report = {"status": "running", "startedUtc": utc(), "sourceDigest": args.source_digest,
              "sourceIdentitySha256": identity_sha, "snapshot": str(snapshot),
              "gpuHead": args.gpu_head, "sourceMaps": source_maps, "gitObjects": objects,
              "sdk": str(sdk), "pubCache": str(cache), "stage": str(stage),
              "runnerSha256": sha256_file(Path(__file__)),
              "noticeAuditorSha256": sha256_file(Path(notices.__file__)),
              "commands": [], "closures": {}, "errors": [], "distributionApproved": False}

    def save():
        write_json(evidence / "report.json", report)

    sdk_before = None
    staged = False

    def assert_sources():
        need(sha256_file(snapshot / "source-identity.json") == identity_sha
             and observe(source, identity["files"]) == identity["files"], "Frozen input drift")
        for rel, expected in source_maps.items():
            if rel != BASELINE:
                need(observe(ROOT / rel, expected) == expected, f"Tracked checkout drift: {rel}")
            need(observe(stage / rel, expected) == expected, f"Staged source/lock drift: {rel}")

    def assert_sdk():
        need(sdk_identity(sdk, env) == sdk_before, "SDK identity or monitored bytes changed")

    def command(label, executable, arguments, cwd):
        assert_sources()
        assert_sdk()
        log = evidence / (label + ".log")
        row = {"name": label, "argv": [str(executable), *arguments], "cwd": str(cwd),
               "startedUtc": utc(), "exitCode": None}
        report["commands"].append(row)
        save()
        try:
            with log.open("xb") as stream:
                row["exitCode"] = subprocess.run(row["argv"], cwd=cwd, env=env,
                                                 stdin=subprocess.DEVNULL, stdout=stream,
                                                 stderr=subprocess.STDOUT, check=False).returncode
        finally:
            row["finishedUtc"] = utc()
            row["logSha256"] = sha256_file(log) if log.is_file() else None
            save()
        assert_sdk()
        assert_sources()
        need(row["exitCode"] == 0, f"{label} failed: {row['exitCode']}")
        return log

    def versions(suffix):
        flutter = file_path(sdk, "bin/flutter.bat")
        dart = file_path(sdk, "bin/cache/dart-sdk/bin/dart.exe")
        version = read_json(command("flutter-version" + suffix, flutter,
                                    ["--version", "--machine"], stage))
        verify_machine_version(version, sdk)
        dart_output = command("dart-version" + suffix, dart, ["--version"], stage).read_text(encoding="utf-8-sig")
        need(re.search(r"Dart SDK version:\s+3\.14\.4\s+\(", dart_output),
             "Actual Dart executable version mismatch")
        return version

    save()
    try:
        retained_identity = evidence / "source-identity.json"
        retained_identity.write_bytes((snapshot / "source-identity.json").read_bytes())
        need(sha256_file(retained_identity) == identity_sha, "Retained source identity mismatch")
        # Copy only approved authored bytes; no existing generated resolution.
        for rel, files in source_maps.items():
            copy_exact(source if rel == BASELINE else ROOT / rel, stage / rel, files)
        staged = True
        assert_sources()
        sdk_before = sdk_identity(sdk, env)
        report["sdkBefore"] = sdk_before
        report["versionBefore"] = versions("")
        projects = [GPU, GPU + "/example"] + ([PROBE] if args.include_probe else [])
        for rel in projects:
            command(PROJECTS[rel] + "-pub", file_path(sdk, "bin/flutter.bat"),
                    ["pub", "get", "--offline", "--enforce-lockfile"], stage / rel)
        # Capture the actual resolved roots after all enforced resolutions.
        for rel in projects:
            name = PROJECTS[rel]
            assert_sources()
            assert_sdk()
            manifest, locked = capture(stage / rel, name, sdk, cache, stage, source_maps)
            manifest["sourceDigest"] = args.source_digest
            manifest["gpuHead"] = args.gpu_head
            manifest_path = evidence / (name + "-dependency.json")
            write_json(manifest_path, manifest)
            retained = {}
            inventory = notices.inspect(manifest, locked, name, sdk,
                                        lambda h, data: retained.setdefault(h, data))
            notice_dir = evidence / (name + "-notices")
            notice_dir.mkdir()
            for h, data in retained.items():
                path = notice_dir / (h + ".txt")
                path.write_bytes(data)
                need(sha256_file(path) == h, "Retained notice copy mismatch")
            inv_path = notice_dir / "inventory.json"
            write_json(inv_path, {"packages": inventory, "manifestSha256": sha256_file(manifest_path),
                                  "lockSha256": manifest["lockSha256"], "distributionApproved": False})
            report["closures"][name] = {
                "manifest": str(manifest_path), "manifestSha256": sha256_file(manifest_path),
                "noticeInventory": str(inv_path), "noticeInventorySha256": sha256_file(inv_path),
                "packageCount": manifest["packageCount"], "noticeBlobCount": len(retained),
                "lockSha256": manifest["lockSha256"],
                "noticeBlobHashes": sorted(retained),
            }
            save()
        report["versionAfter"] = versions("-after")
        # Re-read each actual resolution and byte inventory to detect drift.
        for rel in projects:
            name = PROJECTS[rel]
            current, _ = capture(stage / rel, name, sdk, cache, stage, source_maps)
            current["sourceDigest"] = args.source_digest
            current["gpuHead"] = args.gpu_head
            row = report["closures"][name]
            need(current == read_json(Path(row["manifest"])), f"Resolved dependency drift: {name}")
            need(sha256_file(Path(row["manifest"])) == row["manifestSha256"]
                 and sha256_file(Path(row["noticeInventory"])) == row["noticeInventorySha256"],
                 f"Retained evidence drift: {name}")
            for h in row["noticeBlobHashes"]:
                need(sha256_file(Path(row["noticeInventory"]).parent / (h + ".txt")) == h,
                     f"Retained notice text drift: {name}/{h}")
        report["status"] = "passed"
    except (Exception, KeyboardInterrupt) as exc:
        report["errors"].append(f"{type(exc).__name__}: {exc}")
    finally:
        try:
            if staged:
                assert_sources()
            if sdk_before is not None:
                assert_sdk()
                report["sdkAfter"] = sdk_identity(sdk, env)
        except Exception as exc:
            report["errors"].append(f"Final custody: {exc}")
        if report["errors"]:
            report["status"] = "failed"
        report["finishedUtc"] = utc()
        save()
    print(f"GPU dependency/notice custody: {report['status']} ({evidence / 'report.json'})")
    return 0 if report["status"] == "passed" else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", type=Path, required=True)
    parser.add_argument("--source-digest", required=True)
    parser.add_argument("--gpu-head", required=True, help="Exact reviewed tracked GPU/probe Git commit")
    parser.add_argument("--flutter-root", type=Path, required=True)
    parser.add_argument("--pub-cache", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--include-probe", action="store_true", help="Also resolve tracked GPU probe, no native build")
    args = parser.parse_args()
    try:
        return run(args)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        print(f"GPU custody preflight failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
