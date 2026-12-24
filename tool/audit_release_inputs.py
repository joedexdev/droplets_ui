#!/usr/bin/env python3
"""Offline custody checks for CI SDKs, actual bundles and internal source previews.

No publication, signing, registry access, legal decision or pub archive emulation.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import zipfile

import check_notice_custody as custody

ROOT = Path(__file__).resolve().parents[1]
SDK = {
    "frameworkVersion": "3.50.4", "dartSdkVersion": "3.14.4",
    "frameworkRevision": "fd84ba6db81a704a5cc59ea539c3ecc244c930b3",
    "engineRevision": "9cd60c2018612c4602571f959abc20236181c996",
}
STAMPS = {
    "bin/internal/engine.version": SDK["engineRevision"],
    "bin/cache/engine.stamp": SDK["engineRevision"],
    "bin/cache/engine-dart-sdk.stamp": SDK["engineRevision"],
    "bin/cache/dart-sdk/version": SDK["dartSdkVersion"],
}
ASSET_PATHS = ("NOTICE.md", *custody.ASSETS)
BUNDLE_PATTERNS = {
    "windows": "windows/*/runner/Release/data/flutter_assets",
    "linux": "linux/*/release/bundle/data/flutter_assets",
    "macos": "macos/Build/Products/Release/*.app/Contents/Frameworks/App.framework/Resources/flutter_assets",
    "ios": "ios/iphoneos/*.app/Frameworks/App.framework/flutter_assets",
}
PACKAGES = ("liquidglass_ui", "liquidglass_ui_gpu")
PAYLOAD_ROOTS = {"README.md", "CHANGELOG.md", "LICENSE", "NOTICE.md",
                 "pubspec.yaml", "pubspec.lock"}
EXCLUDED_ROOTS = {".gitignore", ".metadata", ".pubignore", "analysis_options.yaml",
                  "test", "example", "tool"}
SHADER_SUFFIXES = {".frag", ".vert", ".json", ".shaderbundle"}
# Narrow high-confidence markers only: not a comprehensive secret scanner.
SECRET = re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----"
                    rb"|\b(?:ghp_|github_pat_)[A-Za-z0-9_]{30,}"
                    rb"|\bAKIA[A-Z0-9]{16}\b")


def need(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def report(path, obj):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def verify_version(version, root):
    for key, expected in SDK.items():
        need(version.get(key) == expected, f"SDK {key} mismatch: {version.get(key)}")
    need(isinstance(version.get("flutterRoot"), str)
         and Path(version["flutterRoot"]).resolve() == root,
         "Machine-reported SDK root differs from launcher")


def sdk_identity(root, launcher):
    head = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"],
                          check=True, capture_output=True, text=True).stdout.strip()
    need(head == SDK["frameworkRevision"], "SDK Git HEAD mismatch")
    files = {launcher.relative_to(root).as_posix(): file_hash(launcher)}
    for name, expected in STAMPS.items():
        path = root / name
        need(path.read_text(encoding="utf-8").strip() == expected, f"SDK stamp mismatch: {name}")
        files[name] = file_hash(path)
    for name in ("bin/cache/flutter_tools.snapshot",
                 "bin/cache/dart-sdk/bin/dart" + (".exe" if os.name == "nt" else "")):
        files[name] = file_hash(root / name)
    return {"root": str(root), "head": head, "pin": SDK, "fileHashes": files}


def sdk_check(out, before=None):
    launcher = shutil.which("flutter")
    need(launcher is not None, "Flutter launcher missing")
    launcher = Path(launcher).resolve()
    root = launcher.parent.parent
    # The setup action already installed the SDK. Check stamps/HEAD before
    # invoking the selected launcher, so an unexpected SDK cannot bootstrap.
    identity = sdk_identity(root, launcher)
    if before is not None:
        need(json.loads(before.read_text(encoding="utf-8"))["identity"] == identity,
             "SDK identity or monitored bytes changed since preflight")
    actual = subprocess.run([str(launcher), "--version", "--machine"],
                            check=True, capture_output=True, text=True)
    version = json.loads(actual.stdout)
    verify_version(version, root)
    after = sdk_identity(root, launcher)
    need(identity == after, "SDK changed while reading actual machine version")
    report(out, {"identity": after, "actualMachineVersion": version,
                 "scope": "Selected identity/stamps/launcher/VM/tools snapshot only"})


def audit_assets(expected, read):
    rows = []
    for name, data in expected.items():
        actual = read(name)
        need(actual == data, f"Built asset bytes changed: {name}")
        rows.append({"path": name, "bytes": len(actual), "sha256": sha(actual)})
    return rows


def bundle_check(root, build, target):
    expected = {name: (root / custody.EXAMPLE / name).read_bytes() for name in ASSET_PATHS}
    custody.notice_blocks(expected["NOTICE.md"], custody.EXAMPLE_BLOCKS, "example source notice")
    for name, expected_sha in custody.ASSETS.items():
        data = custody.normalized(expected[name]) if name.endswith(".txt") else expected[name]
        need(sha(data) == expected_sha, f"Known source asset hash changed: {name}")
    if target == "apk":
        paths = [build / "app/outputs/flutter-apk/app-release.apk"]
        apk = paths[0]
        with zipfile.ZipFile(apk) as archive:
            names = archive.namelist()
            need(len(names) == len(set(names)), "APK contains duplicate members")
            rows = audit_assets(expected, lambda name: archive.read("assets/flutter_assets/" + name))
        return {"target": target, "artifact": str(apk), "artifactSha256": file_hash(apk),
                "assets": rows}
    paths = [build / "assets"] if target == "web" else list(build.glob(BUNDLE_PATTERNS[target]))
    need(len(paths) == 1 and paths[0].is_dir(), f"Expected exactly one {target} asset root: {paths}")
    assets = paths[0].resolve()
    need(assets.is_relative_to(build.resolve()), "Asset root escapes build")

    def read_asset(name):
        path = (assets / name).resolve()
        need(path.is_relative_to(assets), f"Asset escapes bundle: {name}")
        return path.read_bytes()

    rows = audit_assets(expected, read_asset)
    return {"target": target, "assetRoot": str(assets), "assets": rows}


def safe_member(name):
    p = PurePosixPath(name)
    need(bool(p.parts) and p.as_posix() == name and not p.is_absolute()
         and all(part not in (".", "..") and ":" not in part and "\\" not in part
                 for part in p.parts), f"Unsafe source path: {name}")
    return p


def payload_member(name):
    p = safe_member(name)
    if len(p.parts) == 1 and name in PAYLOAD_ROOTS:
        return True
    if p.parts[0] in EXCLUDED_ROOTS:
        return False
    need(len(p.parts) >= 2 and not any(part.startswith(".") for part in p.parts),
         f"Unreviewed source path: {name}")
    need((p.parts[0] == "lib" and p.suffix == ".dart")
         or (p.parts[0] == "shaders" and p.suffix in SHADER_SUFFIXES),
         f"Unreviewed source path: {name}")
    return True


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + b"\0" + data).hexdigest()


def checkout_matches_blob(name, data, oid):
    if git_blob(data) == oid:
        return True
    # A Windows checkout may have converted textual LF to CRLF. Never
    # normalize binary shader bundles, non-UTF8 data, or arbitrary bytes.
    if PurePosixPath(name).suffix == ".shaderbundle" or b"\0" in data:
        return False
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return git_blob(data.replace(b"\r\n", b"\n")) == oid


def tracked_objects(root, head, relative):
    raw = subprocess.run(["git", "ls-tree", "-r", "-z", head, "--", relative],
                         cwd=root, check=True, capture_output=True).stdout
    objects = {}
    for record in raw.split(b"\0"):
        if not record:
            continue
        meta, encoded = record.split(b"\t", 1)
        mode, kind, oid = meta.decode("ascii").split()
        name = encoded.decode("utf-8")
        need(name.startswith(relative + "/") and kind == "blob"
             and mode in ("100644", "100755") and re.fullmatch(r"[a-f0-9]{40}", oid),
             f"Unexpected tracked object: {name}")
        name = name[len(relative) + 1:]
        safe_member(name)
        need(name not in objects, f"Duplicate committed path: {name}")
        objects[name] = oid
    need(objects and len(objects) == len({n.casefold() for n in objects}),
         f"Missing or case-colliding committed paths: {relative}")
    return objects


def read_payload(package, name):
    path = package / name
    for p in (path, *path.parents):
        if p == package.parent:
            break
        info = p.lstat()
        need(not stat.S_ISLNK(info.st_mode) and not (getattr(info, "st_file_attributes", 0) & 0x400),
             f"Reparse/symlink in payload: {name}")
    need(path.is_file(), f"Missing payload: {name}")
    return path.read_bytes()


def build_preview(package, names, destination, *, git_objects=None):
    """An intentionally restricted internal source archive, NOT a pub archive."""
    selected = [name for name in sorted(names) if payload_member(name)]
    need(len(selected) == len({name.casefold() for name in selected}),
         "Duplicate/case-colliding source paths")
    need({"pubspec.yaml", "pubspec.lock", "NOTICE.md", "README.md"}.issubset(selected),
         "Required package source metadata missing")
    rows = []
    members = {}
    for name in selected:
        data = read_payload(package, name)
        if git_objects is not None:
            need(checkout_matches_blob(name, data, git_objects[name]),
                 f"Checkout payload differs from committed Git blob: {name}")
        need(not SECRET.search(data), f"Potential credential marker in source: {name}")
        members[name] = data
        row = {"path": name, "bytes": len(data), "sha256": sha(data)}
        if git_objects is not None:
            row["gitBlob"] = git_objects[name]
            row["checkoutLineEndingsDiffer"] = git_blob(data) != git_objects[name]
        rows.append(row)
    spec = members["pubspec.yaml"].decode("utf-8")
    guarded = re.search(r"(?m)^publish_to: none\s*$", spec) is not None
    approved_public = (
        not re.search(r"(?m)^publish_to:", spec)
        and re.search(r"(?m)^name: liquidglass_ui$", spec)
        and re.search(r"(?m)^version: [^\s]+$", spec)
        and re.search(r"(?m)^repository: https://github\.com/joedexdev/liquidglass_ui$", spec)
    )
    need(guarded or approved_public, "Publication guard changed")
    declared = re.findall(r"(?m)^\s+- (shaders/[^\s]+)\s*$", spec)
    need(declared and set(declared).issubset(members), "Declared shader missing from payload")
    custody.notice_blocks(members["NOTICE.md"], custody.CORE_BLOCKS, str(package))
    # Fixed timestamp, permissions, ordering and uncompressed entries make
    # the internal preview reproducible for identical input bytes.
    with zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_STORED) as archive:
        for name, data in members.items():
            info = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = (stat.S_IFREG | 0o644) << 16
            archive.writestr(info, data)
    with zipfile.ZipFile(destination) as archive:
        need(archive.namelist() == list(members), "Preview member inventory differs")
        need(all(archive.read(name) == data for name, data in members.items()),
             "Preview source bytes differ")
    need(all(read_payload(package, name) == data for name, data in members.items()),
         "Checkout payload changed during preview construction")
    blockers = ["publish_to: none (intentional)"] if guarded else []
    if "LICENSE" not in members or b"has not" in members["LICENSE"]:
        blockers.append("Original-code LICENSE absent or placeholder")
    if "CHANGELOG.md" not in members:
        blockers.append("CHANGELOG.md absent")
    if not re.search(r"(?m)^(?:repository|homepage):\s*\S", spec):
        blockers.append("Repository/homepage metadata absent")
    if re.search(r"(?m)^\s+path:\s", spec):
        blockers.append("Local path dependency requires release strategy")
    if re.search(r"(?m)^\s+flutter_gpu:\s*$", spec):
        blockers.append("Experimental SDK dependency requires independent release review")
    return {"package": package.name, "previewSha256": file_hash(destination),
            "members": rows, "excludedTrackedPaths": sorted(set(names) - set(selected)),
            "publicationBlockers": blockers,
            "scope": "Internal source-only ZIP; not pub packaging or publication authorization"}


def check_source_inventory(root, relative, names):
    package = root / relative
    for folder in ("lib", "shaders"):
        actual = {p.relative_to(package).as_posix() for p in (package / folder).rglob("*")
                  if p.is_file() or p.is_symlink()}
        need(actual == {n for n in names if n.startswith(folder + "/")},
             f"Tracked/actual source inventory differs: {relative}/{folder}")
    subprocess.run(["git", "diff", "--exit-code", "HEAD", "--", relative],
                   cwd=root, check=True)


def source_check(root, out):
    root, out = root.resolve(), out.resolve()
    need(not out.is_relative_to(root) and not root.is_relative_to(out),
         "Preview output must be separate from the checkout")
    head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=root, check=True,
                          capture_output=True, text=True).stdout.strip()
    need(re.fullmatch(r"[a-f0-9]{40}", head), "Expected exact Git SHA-1 commit")
    out.mkdir(parents=True, exist_ok=False)
    reports = []
    for name in PACKAGES:
        relative = f"pkg/{name}"
        package = root / relative
        objects = tracked_objects(root, head, relative)
        check_source_inventory(root, relative, objects)
        reports.append(build_preview(package, objects, out / (name + "-internal-preview.zip"),
                                     git_objects=objects))
    # Recheck both packages and archives after the whole batch, not just
    # immediately after each individual archive was written.
    for row in reports:
        name = row["package"]
        relative = f"pkg/{name}"
        objects = tracked_objects(root, head, relative)
        check_source_inventory(root, relative, objects)
        for member in row["members"]:
            path = member["path"]
            need(objects[path] == member["gitBlob"]
                 and sha(read_payload(root / relative, path)) == member["sha256"],
                 f"Preview input drift: {relative}/{path}")
        need(file_hash(out / (name + "-internal-preview.zip")) == row["previewSha256"],
             f"Preview archive drift: {name}")
    need(subprocess.run(["git", "rev-parse", "HEAD"], cwd=root, check=True,
                        capture_output=True, text=True).stdout.strip() == head,
         "Checkout HEAD changed during preview")
    report(out / "source-preview-report.json", {"schema": 2, "gitHead": head,
           "packages": reports, "publishable": False})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="mode", required=True)
    sdk = sub.add_parser("sdk")
    sdk.add_argument("--out", type=Path, required=True)
    sdk.add_argument("--before", type=Path)
    bundle = sub.add_parser("bundle")
    bundle.add_argument("--build", type=Path, required=True)
    bundle.add_argument("--target", choices=("apk", "web", *BUNDLE_PATTERNS), required=True)
    bundle.add_argument("--out", type=Path, required=True)
    source = sub.add_parser("source")
    source.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.mode == "sdk":
            sdk_check(args.out, args.before)
        elif args.mode == "bundle":
            report(args.out, bundle_check(ROOT, args.build, args.target))
        else:
            source_check(ROOT, args.out)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, zipfile.BadZipFile) as exc:
        print(f"RELEASE INPUT AUDIT FAIL: {exc}", file=sys.stderr)
        return 1
    print(f"RELEASE INPUT AUDIT PASS ({args.mode} scope only; no distribution approval)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
