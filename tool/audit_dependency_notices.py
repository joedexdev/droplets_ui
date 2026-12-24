#!/usr/bin/env python3
"""Read-only verification of notice bytes from a retained dependency manifest.

Writes a new evidence directory only. Not a license opinion, runtime shipment
inventory, upstream archive verification, or publication decision.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys

import check_notice_custody as custody

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent / "competitive_benchmark"))
from create_dependency_manifest import checked_path, PIN  # noqa: E402

FRAMEWORK = "fd84ba6db81a704a5cc59ea539c3ecc244c930b3"
NOTICE = re.compile(r"^(?:licen[cs]e|copying|copyright|notice|patents|"
                    r"third[_-]?party[_-]?(?:notices?|licenses?))(?:[._-].*)?$", re.I)
SHA = re.compile(r"[a-f0-9]{64}")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def need(ok, message):
    if not ok:
        raise ValueError(message)


def read_exact(path, sha):
    data = checked_path(path).read_bytes()
    need(isinstance(sha, str) and SHA.fullmatch(sha) and digest(data) == sha,
         f"Retained byte identity mismatch: {path}")
    return data


def member(root, row):
    name = row["relativePath"]
    p = PurePosixPath(name)
    need(p.parts and p.as_posix() == name and not p.is_absolute()
         and not any(x in (".", "..") or ":" in x or "\\" in x for x in p.parts),
         f"Unsafe manifest member: {name}")
    path = checked_path(root.joinpath(*p.parts))
    need(path == checked_path(Path(row["path"])), f"Manifest member path mismatch: {name}")
    data = read_exact(path, row["sha256"])
    need(len(data) == row["bytes"], f"Manifest byte length mismatch: {name}")
    return data


def lock_records(data, project):
    text = data.decode("utf-8-sig").replace("\r\n", "\n")
    label = {
        "liquidglass_ui_clean_consumer": custody.CONSUMER_LOCK,
        "liquidglass_ui_widgets_consumer": custody.WIDGETS_LOCK,
        "liquid_production_gpu_candidate": custody.GPU_CANDIDATE_LOCK,
        "liquidglass_ui_api_snapshot": custody.API_LOCK,
        "liquidglass_ui_cli": custody.CLI_LOCK,
    }.get(project, "retained lock")
    entries = custody.lock_entries(text, label)
    section = re.search(r"^packages:\n(.*?)^sdks:\n", text, re.M | re.S)[1]
    parts = re.split(r"^  ([a-zA-Z0-9_]+):\n", section, flags=re.M)
    result = {}
    for name, body in zip(parts[1::2], parts[2::2]):
        fields = {}
        for key in ("dependency", "source"):
            found = re.findall(r"^    " + key + r": (.+)$", body, re.M)
            need(len(found) == 1, f"Missing/duplicate lock {name}.{key}")
            fields[key] = found[0].strip("'\"")
        version, archive = entries[name]
        fields.update(version=version, lockedArchiveSha256=archive)
        if fields["source"] == "path":
            fields["relativePath"] = re.search(r"^      path: (.+)$", body, re.M)[1].strip("'\"")
        result[name] = fields
    return result


def sdk_license(sdk):
    head = subprocess.run(["git", "-C", str(sdk), "rev-parse", "HEAD"],
                          check=True, capture_output=True).stdout.decode().strip()
    need(head == FRAMEWORK, "SDK framework HEAD differs from pin")
    pinned = subprocess.run(["git", "-C", str(sdk), "show", FRAMEWORK + ":LICENSE"],
                            check=True, capture_output=True).stdout
    local = checked_path(sdk / "LICENSE").read_bytes()
    need(custody.normalized(local) == custody.normalized(pinned),
         "SDK root license differs from pinned Git object")
    return local, digest(pinned)


def sdk_package_root(sdk, name):
    # Flutter GPU is an engine-cache package, just like sky_engine. It is
    # not a framework package under packages/. Never accept both roots.
    if name in ("sky_engine", "flutter_gpu"):
        return checked_path(sdk / "bin/cache/pkg" / name)
    return checked_path(sdk / "packages" / name)


def inspect(manifest, lock, project, sdk, retain):
    packages = manifest["packages"]
    need(isinstance(packages, list) and packages, "Missing resolved packages")
    names = [p["name"] for p in packages]
    need(len(names) == len(set(names)), "Duplicate resolved package names")
    need(set(names) == set(lock) | {project} and project not in lock,
         "Resolved package names differ from exact lock plus project")
    project_root = checked_path(Path(next(p["rootPath"] for p in packages if p["name"] == project)))
    if "packageCount" in manifest:
        need(manifest["packageCount"] == len(packages), "Manifest package count mismatch")
    if "resolvedPackagesSha256" in manifest:
        canonical = lambda x: digest(json.dumps(x, sort_keys=True, separators=(",", ":")).encode())
        if manifest.get("schema") == 1 and "staged" in manifest:
            computed = digest("\n".join(
                f"{p['name']}\t{f['relativePath']}\t{f['bytes']}\t{f['sha256']}"
                for p in packages for f in p["files"]).encode())
        else:
            computed = canonical([[p["name"], p["sha256"]] for p in packages])
        need(computed == manifest["resolvedPackagesSha256"], "Resolved package manifest digest mismatch")
    sdk_data = None
    result = []
    for p in packages:
        name = p["name"]
        root = checked_path(Path(p["rootPath"]))
        locked = lock.get(name, {"source": "project", "dependency": "project",
                                 "version": None, "lockedArchiveSha256": None})
        source = locked["source"]
        rows = p["files"]
        files = {f["relativePath"]: f for f in rows}
        need(len(files) == len(rows) == len({n.casefold() for n in files}),
             f"Duplicate package files: {name}")
        if "fileCount" in p:
            need(p["fileCount"] == len(rows), f"Package file count mismatch: {name}")
        if source == "sdk":
            need(root == sdk_package_root(sdk, name), f"Wrong SDK dependency root: {name}")
        elif source == "hosted":
            need(root.name == f"{name}-{locked['version']}" and root.parent.name == "pub.dev"
                 and root.parent.parent.name == "hosted", f"Wrong hosted root: {name}")
        elif source == "path":
            need(root == checked_path(project_root / locked["relativePath"]),
                 f"Wrong local dependency root: {name}")
        else:
            need(source == "project", f"Unknown lock source: {source}")
        spec = member(root, files["pubspec.yaml"]).decode("utf-8-sig")
        fields = {}
        for field in ("name", "version"):
            match = re.search(r"(?m)^" + field + r":\s*['\"]?([^\s'\"]+)", spec)
            fields[field] = match[1] if match else None
        need(fields["name"] == name, f"Actual pubspec name mismatch: {name}")
        if source == "hosted":
            need(fields["version"] == locked["version"], f"Actual pubspec version mismatch: {name}")
        notices = []
        for relative, row in sorted(files.items()):
            if NOTICE.fullmatch(PurePosixPath(relative).name):
                data = member(root, row)
                need(bool(data), f"Empty notice file: {name}/{relative}")
                retain(row["sha256"], data)
                notices.append({"path": relative, "sha256": row["sha256"], "bytes": len(data)})
        root_license = any("/" not in n["path"] and
                           re.match(r"^(?:licen[cs]e|copying)(?:[._-].*)?$", n["path"], re.I)
                           for n in notices)
        if source == "hosted":
            need(root_license, f"Hosted dependency root license missing: {name}")
        inheritance = None
        if source == "sdk" and not root_license:
            if sdk_data is None:
                sdk_data = sdk_license(sdk)
            data, git_sha = sdk_data
            retain(digest(data), data)
            inheritance = {"path": str(sdk / "LICENSE"), "sha256": digest(data),
                           "pinnedGitTextSha256": git_sha,
                           "status": "verified parent license candidate; applicability review pending"}
        result.append({"name": name, "rootPath": str(root), **locked,
                       "actualPubspecVersion": fields["version"],
                       "noticeFiles": notices, "rootLicensePresent": root_license,
                       "sdkParentLicenseCandidate": inheritance,
                       "reviewStatus": "owner/original-code review pending" if source in ("project", "path")
                       else "license applicability review pending"})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--manifest-sha256", required=True)
    parser.add_argument("--section", choices=("tool", "target"))
    parser.add_argument("--lock", type=Path, required=True)
    parser.add_argument("--project", required=True)
    parser.add_argument("--sdk-root", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    try:
        out, sdk = checked_path(args.out), checked_path(args.sdk_root)
        need(out.drive.upper() == "D:" and out != Path(out.anchor) and not out.exists(),
             "Require a fresh D: evidence directory")
        need(not out.is_relative_to(sdk), "Output must be outside selected SDK")
        raw = read_exact(args.manifest, args.manifest_sha256)
        obj = json.loads(raw.decode("utf-8-sig"))
        manifest = obj[args.section] if args.section else obj
        if "pin" in manifest:
            need(manifest["pin"] == PIN, "Unexpected upstream source pin")
        lock = lock_records(read_exact(args.lock, manifest["lockSha256"]), args.project)
        # Verify first and retain only successful evidence, not an apparent
        # complete report on a partial failure.
        retained = {}
        rows = inspect(manifest, lock, args.project, sdk,
                       lambda h, data: retained.setdefault(h, data))
        need(not any(out.is_relative_to(Path(r["rootPath"])) for r in rows),
             "Output must be outside all resolved dependency roots")
        out.mkdir(parents=True, exist_ok=False)
        for h, data in retained.items():
            (out / (h + ".txt")).write_bytes(data)
            need(digest((out / (h + ".txt")).read_bytes()) == h, "Retained notice copy mismatch")
        report = {"manifest": str(args.manifest), "manifestSha256": args.manifest_sha256,
                  "section": args.section, "sourceDigest": manifest.get("sourceDigest"),
                  "lock": str(args.lock), "lockSha256": manifest["lockSha256"],
                  "project": args.project, "sdkRoot": str(sdk), "packages": rows,
                  "uniqueNoticeBytes": len(retained), "inventoryVerified": True,
                  "distributionApproved": False,
                  "scope": "Manifest-bound license-name candidates and pubspec bytes only; "
                           "locked archive hashes are declarations, not reconstructed archives; "
                           "no runtime shipment, legal applicability or full SDK closure inference."}
        (out / "inventory.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(f"NOTICE INVENTORY VERIFIED: {len(rows)} resolved packages, {len(retained)} exact text blobs; distribution not approved")
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        print(f"NOTICE INVENTORY FAIL: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
