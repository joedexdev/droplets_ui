#!/usr/bin/env python3
"""Validate an independent Flutter consumer against a frozen package snapshot."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "experiments" / "clean_consumer"
HELPER = ROOT / "tool" / "competitive_benchmark" / "create_dependency_manifest.py"
sys.dont_write_bytecode = True
sys.path.insert(0, str(HELPER.parent))
from create_dependency_manifest import (  # noqa: E402
    PIN, checked_path, is_reparse, local_uri_path, package_files, sha256_file,
)

FIXTURE_ROOT_FILES = {"pubspec.yaml", "analysis_options.yaml", "README.md"}
FIXTURE_DIRS = {"lib", "test"}
GENERATED_DIRS = {".dart_tool", "build", ".git", "node_modules"}
GENERATED_FILES = {".flutter-plugins", ".flutter-plugins-dependencies"}
SHA = re.compile(r"[0-9a-f]{64}")
FRAMEWORK_REVISION = "fd84ba6db81a704a5cc59ea539c3ecc244c930b3"
ENGINE_REVISION = "9cd60c2018612c4602571f959abc20236181c996"
SDK_VERSION = {"frameworkVersion": "3.50.4", "dartSdkVersion": "3.14.4",
               "frameworkRevision": FRAMEWORK_REVISION, "engineRevision": ENGINE_REVISION}
SDK_STAMPS = {
    "bin/internal/engine.version": ENGINE_REVISION,
    "bin/cache/engine.stamp": ENGINE_REVISION,
    "bin/cache/engine-dart-sdk.stamp": ENGINE_REVISION,
    "bin/cache/dart-sdk/version": "3.14.4",
}
SDK_FILES = ("bin/flutter.bat", "bin/cache/dart-sdk/bin/dart.exe",
             "bin/cache/flutter_tools.snapshot", *SDK_STAMPS)
SDK_PACKAGES = {"flutter", "flutter_test", "flutter_web_plugins", "flutter_localizations",
                "integration_test", "flutter_driver", "sky_engine"}


def utc() -> str:
    return datetime.now(timezone.utc).isoformat()


def canonical_digest(value: object) -> str:
    return hashlib.sha256(
        json.dumps(value, sort_keys=True, separators=(",", ":")).encode()
    ).hexdigest()


def write_json(path: Path, value: object) -> None:
    # Checkpoints survive ordinary command failures without a half-written JSON.
    pending = path.with_suffix(path.suffix + ".tmp")
    pending.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")
    pending.replace(path)


def read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8-sig"))


def file_path(root: Path, name: str) -> Path:
    parts = PurePosixPath(name).parts
    if (
        not parts or PurePosixPath(name).is_absolute()
        or any(p in ("", ".", "..") or ":" in p or "\\" in p for p in parts)
        or PurePosixPath(name).as_posix() != name
    ):
        raise ValueError(f"Invalid relative manifest path: {name!r}")
    path = checked_path(root.joinpath(*parts))
    if not path.is_relative_to(root):
        raise ValueError(f"Manifest path escapes root: {name}")
    return path


def observe(root: Path, files: dict) -> dict:
    result = {}
    for name in sorted(files):
        path = file_path(root, name)
        result[name] = sha256_file(path) if path.is_file() else None
    return result


def fixture_inventory(root: Path) -> dict:
    root = checked_path(root)
    if not root.is_dir():
        raise ValueError(f"Missing fixture: {root}")
    paths = []
    required = FIXTURE_ROOT_FILES | FIXTURE_DIRS
    for name in required:
        path = file_path(root, name)
        if (name in FIXTURE_DIRS and not path.is_dir()) or (
            name in FIXTURE_ROOT_FILES and not path.is_file()
        ):
            raise ValueError(f"Missing fixture input: {path}")
    for entry in sorted(root.iterdir()):
        name = entry.name
        if name in GENERATED_DIRS | GENERATED_FILES:
            continue
        if is_reparse(entry):
            raise ValueError(f"Reparse fixture input: {entry}")
        if name in FIXTURE_ROOT_FILES or name == "pubspec.lock":
            if not entry.is_file():
                raise ValueError(f"Fixture input is not a file: {entry}")
            paths.append(entry)
        elif name in FIXTURE_DIRS:
            for row in package_files(entry):
                paths.append(Path(row["path"]))
        else:
            raise ValueError(f"Unclassified fixture input: {entry}")
    return {
        p.relative_to(root).as_posix(): sha256_file(p)
        for p in sorted(paths)
    }


def validate_identity(snapshot: Path, expected_digest: str) -> tuple[Path, dict]:
    identity_path = file_path(snapshot, "source-identity.json")
    identity = read_json(identity_path)
    source = checked_path(snapshot / "liquidglass_ui")
    files = identity["files"]
    if (
        identity["pin"] != PIN
        or checked_path(Path(identity["staged"])) != source
        or not isinstance(files, dict)
        or len(files) != identity["sourceCount"]
        or not files
        or len({name.casefold() for name in files}) != len(files)
        or any(not isinstance(v, str) or not SHA.fullmatch(v) for v in files.values())
        or canonical_digest(files) != identity["sourceDigest"]
        or identity["sourceDigest"] != expected_digest
    ):
        raise ValueError("Snapshot identity, manifest digest, or expected pin mismatch")
    if not {"pubspec.yaml", "lib/liquidglass_ui.dart"}.issubset(files):
        raise ValueError("Snapshot lacks production package inputs")
    if observe(source, files) != files:
        raise ValueError("Frozen snapshot bytes differ from the source manifest")
    return source, identity


def copy_exact(source: Path, destination: Path, files: dict) -> None:
    destination.mkdir(parents=True, exist_ok=False)
    for name, digest in sorted(files.items()):
        original = file_path(source, name)
        copied = file_path(destination, name)
        if not original.is_file() or sha256_file(original) != digest:
            raise ValueError(f"Input changed before copy: {original}")
        copied.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(original, copied)
        if sha256_file(copied) != digest or sha256_file(original) != digest:
            raise ValueError(f"Input changed during copy: {original}")


def sdk_identity(sdk: Path, env: dict) -> dict:
    # Read-only identity checks before launching any Flutter/Dart process.
    # HEAD alone is not a full SDK worktree attestation.
    head = subprocess.run(
        ["git", "-C", str(sdk), "rev-parse", "HEAD"], env=env,
        stdin=subprocess.DEVNULL, capture_output=True, text=True, check=True,
    ).stdout.strip()
    if head != FRAMEWORK_REVISION:
        raise ValueError(f"Pinned framework HEAD mismatch: {head}")
    stamps = {}
    for name, expected in SDK_STAMPS.items():
        actual = file_path(sdk, name).read_text(encoding="utf-8-sig").strip()
        if actual != expected:
            raise ValueError(f"Pinned SDK stamp mismatch: {name}: {actual}")
        stamps[name] = actual
    return {"root": str(sdk), "frameworkHead": head, "stamps": stamps,
            "fileHashes": {name: sha256_file(file_path(sdk, name)) for name in SDK_FILES}}


def verify_machine_version(version: dict, sdk: Path) -> None:
    for key, expected in SDK_VERSION.items():
        if version.get(key) != expected:
            raise ValueError(f"Actual SDK {key} differs from pin: {version.get(key)}")
    actual_root = version.get("flutterRoot")
    if not isinstance(actual_root, str) or not actual_root or checked_path(Path(actual_root)) != sdk:
        raise ValueError(f"Actual Flutter root differs from selected SDK: {actual_root}")


def verify_sdk_roots(config: dict, config_path: Path, sdk: Path, lock: Path) -> None:
    # Inspect every SDK dependency named by the actual generated consumer lock,
    # not merely a convenient subset of Flutter packages.
    text = lock.read_text(encoding="utf-8")
    package_section = re.search(r"^packages:\n(.*?)^sdks:\n", text, re.M | re.S)
    if not package_section:
        raise ValueError("Cannot identify SDK dependencies in consumer lock")
    parts = re.split(r"^  ([a-zA-Z0-9_]+):\n", package_section[1], flags=re.M)
    sdk_names = {name for name, body in zip(parts[1::2], parts[2::2])
                 if re.search(r"^    source: sdk$", body, re.M)}
    if not {"flutter", "flutter_test", "sky_engine"}.issubset(sdk_names):
        raise ValueError(f"Consumer lock lacks expected SDK dependencies: {sorted(sdk_names)}")
    if not sdk_names.issubset(SDK_PACKAGES):
        raise ValueError(f"Unreviewed SDK dependencies: {sorted(sdk_names - SDK_PACKAGES)}")
    roots = {entry["name"]: local_uri_path(entry["rootUri"], config_path.parent)
             for entry in config["packages"]}
    package_uris = {entry["name"]: entry.get("packageUri") for entry in config["packages"]}
    for name in sdk_names | (SDK_PACKAGES & roots.keys()):
        expected = sdk / ("bin/cache/pkg/sky_engine" if name == "sky_engine" else f"packages/{name}")
        if (name not in sdk_names or roots.get(name) != checked_path(expected)
                or package_uris.get(name) != "lib/"):
            raise ValueError(f"Unexpected SDK package root or lock source: {name}: {roots.get(name)}")
    if "flutterRoot" in config:
        if local_uri_path(config["flutterRoot"], config_path.parent) != sdk:
            raise ValueError("Resolved configuration identifies a different Flutter SDK")
    if "flutterVersion" in config and config["flutterVersion"] != SDK_VERSION["frameworkVersion"]:
        raise ValueError("Resolved configuration identifies a different Flutter version")


def capture_closure(
    consumer: Path, package: Path, package_expected: dict, consumer_expected: dict,
    sdk: Path,
) -> dict:
    config_path = file_path(consumer, ".dart_tool/package_config.json")
    config = read_json(config_path)
    entries = config["packages"]
    if not isinstance(entries, list) or not entries:
        raise ValueError("No resolved packages in package_config.json")
    names = [entry["name"] for entry in entries]
    if len(set(names)) != len(names) or any(not n for n in names):
        raise ValueError("Invalid or duplicate resolved package names")
    local = {
        "liquidglass_ui": (package, package_expected),
        "liquidglass_ui_clean_consumer": (consumer, consumer_expected),
    }
    if not set(local).issubset(names) or "liquidglass_ui_gpu" in names:
        raise ValueError("Unexpected independent consumer package closure")
    verify_sdk_roots(config, config_path, sdk, file_path(consumer, "pubspec.lock"))
    result = []
    for entry in sorted(entries, key=lambda item: item["name"]):
        name = entry["name"]
        root = local_uri_path(entry["rootUri"], config_path.parent)
        rows = package_files(root)
        if name in local:
            expected_root, expected = local[name]
            if root != expected_root or entry.get("packageUri") != "lib/":
                raise ValueError(f"Unexpected resolved local package root: {name}: {root}")
            actual = {row["relativePath"]: row["sha256"] for row in rows}
            if any(actual.get(k) != v for k, v in expected.items()):
                raise ValueError(f"Resolved local source bytes differ: {name}")
            unexpected = set(actual) - set(expected)
            if name == "liquidglass_ui_clean_consumer":
                unexpected -= GENERATED_FILES
            if unexpected:
                raise ValueError(f"Unexpected local package files: {name}: {sorted(unexpected)}")
        result.append({
            "name": name,
            "rootPath": str(root),
            "packageUri": entry.get("packageUri"),
            "languageVersion": entry.get("languageVersion"),
            "fileCount": len(rows),
            "bytes": sum(row["bytes"] for row in rows),
            "sha256": canonical_digest([
                [r["relativePath"], r["bytes"], r["sha256"]] for r in rows
            ]),
            "files": rows,
        })
    return {
        "packageConfigSha256": sha256_file(config_path),
        "packageConfigVersion": config.get("configVersion"),
        "flutterRoot": str(sdk),
        "pubspecSha256": sha256_file(consumer / "pubspec.yaml"),
        "lockSha256": sha256_file(consumer / "pubspec.lock"),
        "packageCount": len(result),
        "fileCount": sum(p["fileCount"] for p in result),
        "resolvedPackagesSha256": canonical_digest([
            [p["name"], p["sha256"]] for p in result
        ]),
        "packages": result,
        "scope": (
            "Actual package_config roots and installed files, excluding "
            ".dart_tool, .git, build and node_modules; not an SDK engine, "
            "native toolchain, or network provenance inventory."
        ),
    }


def validate(snapshot: Path, expected_digest: str, out: Path, flutter_root: Path) -> int:
    snapshot = checked_path(snapshot)
    out = checked_path(out)
    sdk = checked_path(flutter_root)
    if (
        snapshot.drive.upper() != "D:" or out.drive.upper() != "D:"
        or out == Path(out.anchor) or out.exists()
        or out.is_relative_to(snapshot) or snapshot.is_relative_to(out)
        or out.is_relative_to(ROOT) or ROOT.is_relative_to(out)
        or sdk.drive.upper() != "D:" or sdk == Path(sdk.anchor)
        or not sdk.is_dir()
        or any(a.is_relative_to(b) or b.is_relative_to(a)
               for a, b in ((sdk, out), (sdk, snapshot), (sdk, ROOT)))
        or not SHA.fullmatch(expected_digest)
    ):
        raise ValueError("Use an existing D: snapshot, exact digest, isolated D: SDK and fresh disjoint D: output")
    if not snapshot.is_dir():
        raise ValueError(f"Missing snapshot: {snapshot}")
    flutter = str(file_path(sdk, "bin/flutter.bat"))
    dart = str(file_path(sdk, "bin/cache/dart-sdk/bin/dart.exe"))
    out.mkdir(parents=True, exist_ok=False)
    evidence = out / "evidence"
    evidence.mkdir()
    package = out / "pkg" / "liquidglass_ui"
    consumer = out / "experiments" / "clean_consumer"
    report = {
        "schema": 2, "status": "running", "startedUtc": utc(),
        "snapshot": str(snapshot), "sourceDigest": expected_digest,
        "pin": PIN, "fixtureSource": str(FIXTURE), "stagedPackage": str(package),
        "stagedConsumer": str(consumer), "steps": [], "errors": [],
        "validatorSha256": sha256_file(Path(__file__)),
        "dependencyHelperSha256": sha256_file(HELPER),
        "dependencyCustody": {"status": "not-captured"},
        "flutterRoot": str(sdk), "sdkCustody": {"status": "not-captured"},
    }

    def checkpoint() -> None:
        write_json(evidence / "validation.json", report)

    checkpoint()
    source = None
    identity = None
    fixture_before = None
    lock_digest = None
    source_identity_sha = None
    before_closure = None
    after_closure = None
    sdk_before = None

    def source_observations() -> dict:
        observed = {
            "snapshotIdentitySha256": sha256_file(snapshot / "source-identity.json"),
            "snapshot": observe(source, identity["files"]),
            "packageCopy": observe(package, identity["files"]),
            "fixtureOriginal": fixture_inventory(FIXTURE),
            "consumerCopy": fixture_inventory(consumer),
        }
        return observed

    def assert_sources() -> None:
        observed = source_observations()
        expected_consumer = dict(fixture_before)
        if lock_digest is not None:
            expected_consumer["pubspec.lock"] = lock_digest
        if (
            observed["snapshotIdentitySha256"] != source_identity_sha
            or observed["snapshot"] != identity["files"]
            or observed["packageCopy"] != identity["files"]
            or observed["fixtureOriginal"] != fixture_before
            or observed["consumerCopy"] != expected_consumer
        ):
            write_json(evidence / "source-drift.json", observed)
            raise ValueError("Source, copied fixture, or enforced lock identity changed")

    def assert_sdk() -> dict:
        actual = sdk_identity(sdk, env)
        if actual != sdk_before:
            write_json(evidence / "sdk-drift.json", actual)
            raise ValueError("Selected SDK identity or monitored bytes changed")
        return actual

    def run(name: str, args: list[str], *, check_sources: bool = True,
            executable: str = flutter) -> int:
        assert_sdk()
        if check_sources:
            assert_sources()
        path = evidence / (name + ".log")
        entry = {
            "name": name, "cwd": str(consumer), "argv": [executable, *args],
            "startedUtc": utc(), "exitCode": None, "log": str(path),
        }
        report["steps"].append(entry)
        checkpoint()
        print(f"[clean-consumer] {name}", flush=True)
        try:
            with path.open("xb") as log:
                completed = subprocess.run(
                    entry["argv"], cwd=consumer, env=env,
                    stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                    check=False,
                )
                entry["exitCode"] = completed.returncode
        finally:
            entry["finishedUtc"] = utc()
            entry["sha256"] = sha256_file(path) if path.is_file() else None
            checkpoint()
        assert_sdk()
        if check_sources:
            assert_sources()
        return entry["exitCode"]

    def require(name: str, args: list[str], *, check_sources: bool = True,
                executable: str = flutter) -> None:
        code = run(name, args, check_sources=check_sources, executable=executable)
        if code != 0:
            raise RuntimeError(f"{name} failed with exit {code}")

    def capture(name: str) -> dict:
        try:
            assert_sources()
            expected_consumer = dict(fixture_before, **{"pubspec.lock": lock_digest})
            manifest = capture_closure(
                consumer, package, identity["files"], expected_consumer, sdk
            )
            manifest["pin"] = PIN
            manifest["sourceDigest"] = expected_digest
            manifest["fixtureDigest"] = canonical_digest(fixture_before)
            manifest["capturedUtc"] = utc()
            path = evidence / (name + ".json")
            write_json(path, manifest)
            report["dependencyCustody"][name] = {
                "path": str(path), "sha256": sha256_file(path),
                "resolvedPackagesSha256": manifest["resolvedPackagesSha256"],
            }
            checkpoint()
            return manifest
        except Exception as exc:
            report["dependencyCustody"]["status"] = "incomplete"
            report["dependencyCustody"]["limitation"] = str(exc)
            checkpoint()
            raise

    try:
        source, identity = validate_identity(snapshot, expected_digest)
        source_identity_sha = sha256_file(snapshot / "source-identity.json")
        shutil.copy2(snapshot / "source-identity.json", evidence / "source-identity.json")
        if sha256_file(evidence / "source-identity.json") != source_identity_sha:
            raise ValueError("Source identity changed during copy")
        fixture_before = fixture_inventory(FIXTURE)
        report["fixtureDigest"] = canonical_digest(fixture_before)
        report["snapshotIdentitySha256"] = source_identity_sha
        write_json(evidence / "source-before.json", {
            "snapshotIdentitySha256": source_identity_sha,
            "snapshot": identity["files"], "fixtureOriginal": fixture_before,
        })
        copy_exact(source, package, identity["files"])
        copy_exact(FIXTURE, consumer, fixture_before)
        lock_digest = fixture_before.get("pubspec.lock")
        report["lockOrigin"] = "authored-fixture" if lock_digest else "offline-first-resolution"
        assert_sources()
        write_json(evidence / "source-staged.json", source_observations())

        report["flutterExecutable"] = flutter
        report["flutterExecutableSha256"] = sha256_file(Path(flutter))
        temp = out / "temp"
        temp.mkdir()
        env = dict(os.environ, TEMP=str(temp), TMP=str(temp),
                   FLUTTER_SUPPRESS_ANALYTICS="true", CI="true",
                   FLUTTER_ROOT=str(sdk))
        env["PATH"] = str(sdk / "bin") + os.pathsep + env.get("PATH", "")
        sdk_before = sdk_identity(sdk, env)
        report["sdkCustody"]["before"] = sdk_before
        report["flutterExecutableSha256"] = sdk_before["fileHashes"]["bin/flutter.bat"]
        report["dartExecutable"] = dart
        report["dartExecutableSha256"] = sdk_before["fileHashes"]["bin/cache/dart-sdk/bin/dart.exe"]
        checkpoint()

        def check_versions(suffix: str) -> dict:
            require("flutter-version" + suffix, ["--version", "--machine"])
            version = read_json(evidence / ("flutter-version" + suffix + ".log"))
            verify_machine_version(version, sdk)
            require("dart-version" + suffix, ["--version"], executable=dart)
            output = (evidence / ("dart-version" + suffix + ".log")).read_text(encoding="utf-8-sig")
            if not re.search(r"Dart SDK version:\s+3\.14\.4\s+\(", output):
                raise ValueError("Actual Dart executable version differs from pin")
            return version

        report["flutterVersion"] = check_versions("")
        if lock_digest is None:
            # Only this step may create a lock. Original fixture remains unchanged.
            require("consumer-first-lock", ["pub", "get", "--offline"], check_sources=False)
            lock = file_path(consumer, "pubspec.lock")
            if not lock.is_file():
                raise ValueError("Offline resolution did not generate the fixture lock")
            lock_digest = sha256_file(lock)
            assert_sources()
        report["lockSha256"] = lock_digest
        retained_lock = evidence / "consumer-pubspec.lock"
        shutil.copy2(consumer / "pubspec.lock", retained_lock)
        if sha256_file(retained_lock) != lock_digest:
            raise ValueError("Retained lock differs from the resolved lock")
        checkpoint()
        require("consumer-enforce-lock", ["pub", "get", "--offline", "--enforce-lockfile"])
        before_closure = capture("dependency-before")
        for name, args in (
            ("consumer-analyze", ["analyze", "--no-pub"]),
            ("consumer-test", ["test", "--no-pub", "--reporter", "expanded"]),
        ):
            code = run(name, args)
            if code != 0:
                report["errors"].append(f"{name} failed with exit {code}")
                checkpoint()
        report["flutterVersionAfter"] = check_versions("-after")
        after_closure = capture("dependency-after")
        # The package config and external resolved bytes must remain identical.
        for key in ("packageConfigSha256", "packageConfigVersion", "flutterRoot", "pubspecSha256", "lockSha256"):
            if before_closure[key] != after_closure[key]:
                raise ValueError(f"Dependency resolution changed: {key}")
        old = {p["name"]: p for p in before_closure["packages"]}
        new = {p["name"]: p for p in after_closure["packages"]}
        if old.keys() != new.keys():
            raise ValueError("Resolved package names changed")
        generated_deltas = []
        for name in old:
            if old[name] == new[name]:
                continue
            if name != "liquidglass_ui_clean_consumer":
                raise ValueError(f"Resolved dependency bytes or metadata changed: {name}")
            a, b = old[name], new[name]
            if any(a[k] != b[k] for k in ("rootPath", "packageUri", "languageVersion")):
                raise ValueError("Local consumer resolution metadata changed")
            af = {r["relativePath"]: r for r in a["files"]}
            bf = {r["relativePath"]: r for r in b["files"]}
            for path in sorted(af.keys() | bf.keys()):
                if af.get(path) != bf.get(path):
                    if path not in GENERATED_FILES:
                        raise ValueError(f"Unclassified consumer byte change: {path}")
                    generated_deltas.append({"path": path, "before": af.get(path), "after": bf.get(path)})
        report["dependencyCustody"].update(
            status="verified", generatedConsumerDeltas=generated_deltas
        )
    except (Exception, KeyboardInterrupt) as exc:
        report["errors"].append(f"{type(exc).__name__}: {exc}")
    finally:
        if sdk_before is not None:
            try:
                report["sdkCustody"]["after"] = assert_sdk()
                report["sdkCustody"]["status"] = "verified" if "flutterVersionAfter" in report else "incomplete"
            except Exception as exc:
                report["sdkCustody"]["status"] = "incomplete"
                report["errors"].append(f"Final SDK verification: {exc}")
        if source is not None and identity is not None and fixture_before is not None:
            try:
                write_json(evidence / "source-after.json", source_observations())
                assert_sources()
                report["sourceCustody"] = "verified"
            except Exception as exc:
                report["sourceCustody"] = "incomplete"
                report["errors"].append(f"Final source verification: {exc}")
        if report["dependencyCustody"]["status"] != "verified":
            report["dependencyCustody"].setdefault(
                "limitation", "Full pre/post installed dependency custody was not verified."
            )
        report["status"] = "failed" if report["errors"] else "passed"
        report["finishedUtc"] = utc()
        checkpoint()
    print(f"[clean-consumer] {report['status']}: {evidence / 'validation.json'}", flush=True)
    return 0 if report["status"] == "passed" else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", type=Path, required=True)
    parser.add_argument("--source-digest", required=True, help="Expected frozen sourceDigest")
    parser.add_argument("--out", type=Path, required=True, help="Fresh independent D: directory")
    parser.add_argument("--flutter-root", type=Path, required=True,
                        help="Restored isolated D: Flutter 3.50.4 SDK root")
    args = parser.parse_args()
    try:
        return validate(args.snapshot, args.source_digest, args.out, args.flutter_root)
    except (OSError, ValueError) as exc:
        print(f"clean-consumer preflight failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

