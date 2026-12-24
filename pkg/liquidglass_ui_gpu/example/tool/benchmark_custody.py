#!/usr/bin/env python3
"""Read-only detached GPU benchmark custody; no Flutter/Dart invocation."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
from urllib.parse import unquote, urljoin, urlsplit

FRAMEWORK = "fd84ba6db81a704a5cc59ea539c3ecc244c930b3"
ENGINE = "9cd60c2018612c4602571f959abc20236181c996"
STAMPS = {"bin/internal/engine.version": ENGINE, "bin/cache/engine.stamp": ENGINE,
          "bin/cache/engine-dart-sdk.stamp": ENGINE, "bin/cache/dart-sdk/version": "3.14.4"}
SDK_FILES = ("bin/flutter.bat", "bin/cache/dart-sdk/bin/dart.exe",
             "bin/cache/flutter_tools.snapshot", *STAMPS)
SDK_NAMES = {"flutter", "flutter_driver", "flutter_gpu", "flutter_localizations",
             "flutter_test", "fuchsia_remote_debug_protocol", "integration_test", "sky_engine"}
LOCAL = {"liquidglass_ui": "pkg/liquidglass_ui", "liquidglass_ui_gpu": "pkg/liquidglass_ui_gpu",
         "liquidglass_ui_gpu_example": "pkg/liquidglass_ui_gpu/example"}
LOCKS = tuple(p + "/pubspec.lock" for p in LOCAL.values())


def need(ok, message):
    if not ok:
        raise ValueError(message)


def checked(path):
    path = Path(os.path.abspath(path))
    for part in (path, *path.parents):
        if part.exists() or part.is_symlink():
            info = part.lstat()
            need(not stat.S_ISLNK(info.st_mode) and not (getattr(info, "st_file_attributes", 0) & 0x400),
                 f"Reparse path: {part}")
    return path


def sha(path):
    with checked(path).open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def json_file(path):
    return json.loads(checked(path).read_text(encoding="utf-8-sig"))


def relative(root, name):
    p = PurePosixPath(name)
    need(p.parts and p.as_posix() == name and not p.is_absolute()
         and not any(x in (".", "..") or ":" in x or "\\" in x for x in p.parts),
         f"Invalid manifest member: {name}")
    return checked(root.joinpath(*p.parts))


def tree(root, exclude=()):
    root = checked(root)
    need(root.is_dir(), f"Missing tree: {root}")
    rows = {}
    for base, dirs, files in os.walk(root, followlinks=False):
        dirs[:] = sorted(d for d in dirs if d not in exclude)
        for d in dirs:
            checked(Path(base) / d)
        for name in sorted(files):
            path = checked(Path(base) / name)
            rel = path.relative_to(root).as_posix()
            rows[rel] = {"bytes": path.stat().st_size, "sha256": sha(path)}
    return rows


def stage_inputs(stage, marker_sha):
    marker_path = stage / ".gpu-native-stage.json"
    need(sha(marker_path) == marker_sha, "Native stage marker hash mismatch")
    marker = json_file(marker_path)
    need(marker["schema"] == 1 and marker["purpose"] == "optional-gpu-native-writable-stage"
         and checked(marker["stageRoot"]) == stage and marker["distributionApproved"] is False,
         "Not a reviewed writable native stage")
    files = marker["files"]
    need(set(LOCKS).issubset(files) and
         {"pkg/liquidglass_ui_gpu/example/tool/run_production_benchmark.ps1",
          "pkg/liquidglass_ui_gpu/example/tool/benchmark_custody.py"}.issubset(files),
         "Missing benchmark inputs or lock identities")
    need(len(files) == len({n.casefold() for n in files}), "Case-colliding manifest")
    for name, expected in files.items():
        need(sha(relative(stage, name)) == expected, f"Authored stage drift: {name}")
    # Unlisted source/shader files cannot silently become build inputs.
    for root in LOCAL.values():
        for folder in ("lib", "shaders"):
            path = stage / root / folder
            if path.exists():
                prefix = root + "/" + folder + "/"
                actual = {prefix + n for n in tree(path)}
                need(actual == {n for n in files if n.startswith(prefix)},
                     f"Unlisted or missing source files: {prefix}")
    need(sha(marker_path) == marker_sha, "Stage marker changed during verification")
    return {"markerSha256": marker_sha, "sourceDigest": marker["sourceDigest"],
            "gpuHead": marker["gpuHead"], "sourceOrigin": marker.get("sourceOrigin"),
            "files": files}


def sdk_identity(sdk):
    head = subprocess.run(["git", "-C", str(sdk), "rev-parse", "HEAD"],
                          check=True, capture_output=True, text=True).stdout.strip()
    need(head == FRAMEWORK, "SDK framework HEAD mismatch")
    for name, value in STAMPS.items():
        need(relative(sdk, name).read_text(encoding="utf-8-sig").strip() == value,
             f"Wrong SDK stamp: {name}")
    return {"root": str(sdk), "framework": head, "engine": ENGINE, "dart": "3.14.4",
            "files": {name: sha(relative(sdk, name)) for name in SDK_FILES}}


def lock_entries(path):
    text = checked(path).read_text(encoding="utf-8-sig")
    section = re.search(r"^packages:\n(.*?)^sdks:\n", text, re.M | re.S)
    need(text.startswith("# Generated by pub\n") and section, "Unexpected pub lock format")
    parts = re.split(r"^  ([a-zA-Z0-9_]+):\n", section[1], flags=re.M)
    need(parts[0] == "" and len(parts) >= 3, "Malformed pub lock entries")
    result = {}
    for name, body in zip(parts[1::2], parts[2::2]):
        def field(key, indent=4):
            values = re.findall(r"^" + " " * indent + key + r": (.+)$", body, re.M)
            need(len(values) == 1, f"Invalid lock field: {name}.{key}")
            return values[0].strip("'\"")
        need(name not in result, "Duplicate lock package")
        source, version = field("source"), field("version")
        need(re.fullmatch(r"[0-9A-Za-z.+-]+", version), f"Invalid locked version: {name}")
        row = {"source": source, "version": version}
        if source == "hosted":
            need(field("name", 6) == name and field("url", 6) == "https://pub.dev"
                 and re.fullmatch(r"[a-f0-9]{64}", field("sha256", 6)), f"Unreviewed hosted lock: {name}")
            row["archiveSha256"] = field("sha256", 6)
        elif source == "sdk":
            need(name in SDK_NAMES and field("description") == "flutter", f"Unreviewed SDK lock: {name}")
        elif source == "path":
            need(name in ("liquidglass_ui", "liquidglass_ui_gpu") and field("relative", 6) == "true",
                 f"Unreviewed path lock: {name}")
            row["path"] = field("path", 6)
        else:
            raise ValueError(f"Unsupported lock source: {source}")
        result[name] = row
    return result


def uri_path(uri, base):
    parsed = urlsplit(urljoin(base.as_uri(), uri))
    need(parsed.scheme == "file" and not parsed.netloc and not parsed.query and not parsed.fragment,
         f"Nonlocal package URI: {uri}")
    path = unquote(parsed.path)
    if os.name == "nt" and re.match(r"^/[A-Za-z]:", path):
        path = path[1:]
    return checked(path)


def resolution(stage, sdk, cache):
    project = stage / LOCAL["liquidglass_ui_gpu_example"]
    lock, conf = project / "pubspec.lock", project / ".dart_tool/package_config.json"
    lock_sha, conf_sha = sha(lock), sha(conf)
    locked, config = lock_entries(lock), json_file(conf)
    need(config["configVersion"] == 2 and config["flutterVersion"] == "3.50.4"
         and config["generatorVersion"] == "3.14.4"
         and uri_path(config["flutterRoot"], conf) == sdk
         and uri_path(config["pubCache"], conf) == cache, "Wrong resolved SDK/cache metadata")
    names = [p["name"] for p in config["packages"]]
    need(len(names) == len(set(names)) and set(names) == set(locked) | {"liquidglass_ui_gpu_example"}
         and {"flutter", "flutter_gpu", "sky_engine", "liquidglass_ui", "liquidglass_ui_gpu"}.issubset(locked),
         "Resolved closure does not match lock")
    result = {}
    for entry in sorted(config["packages"], key=lambda p: p["name"]):
        name = entry["name"]
        row = locked.get(name, {"source": "project"})
        root = uri_path(entry["rootUri"], conf)
        if row["source"] == "sdk":
            expected = sdk / ("bin/cache/pkg" if name in ("flutter_gpu", "sky_engine") else "packages") / name
        elif row["source"] == "hosted":
            expected = cache / "hosted/pub.dev" / (name + "-" + row["version"])
        else:
            need(name in LOCAL, f"Unknown local package: {name}")
            expected = stage / LOCAL[name]
            if row["source"] == "path":
                need(checked(project / row["path"]) == checked(expected), f"Wrong lock path: {name}")
        need(root == checked(expected) and entry["packageUri"] == "lib/", f"Wrong resolved root: {name}")
        spec = (root / "pubspec.yaml").read_text(encoding="utf-8-sig")
        need(re.search(r"(?m)^name:\s*['\"]?" + re.escape(name) + r"['\"]?\s*$", spec),
             f"Resolved pubspec name mismatch: {name}")
        if row["source"] == "hosted":
            need(re.search(r"(?m)^version:\s*['\"]?" + re.escape(row["version"]) + r"['\"]?\s*$", spec),
                 f"Resolved pubspec version mismatch: {name}")
        result[name] = {"root": str(root), **row}
        if row["source"] in ("sdk", "hosted"):
            result[name]["files"] = tree(root, (".dart_tool", ".git", "build", "node_modules"))
    need(sha(lock) == lock_sha and sha(conf) == conf_sha, "Resolution changed during capture")
    return {"lockSha256": lock_sha, "configSha256": conf_sha, "packages": result}


def capture(stage, marker_sha, sdk, cache, phase):
    result = {"inputs": stage_inputs(stage, marker_sha), "sdk": sdk_identity(sdk),
              "cache": str(cache)}
    if phase == "resolved":
        result["resolution"] = resolution(stage, sdk, cache)
        example = stage / LOCAL["liquidglass_ui_gpu_example"]
        result["runner"] = {"files": tree(example / "windows/runner"),
                            "cmake": {n: sha(example / n) for n in
                                      ("windows/CMakeLists.txt", "windows/flutter/CMakeLists.txt")},
                            "generatedPluginInputs": {
                                n: sha(example / n) if (example / n).exists() else None
                                for n in ("windows/flutter/generated_plugin_registrant.cc",
                                          "windows/flutter/generated_plugin_registrant.h",
                                          "windows/flutter/generated_plugins.cmake",
                                          ".flutter-plugins-dependencies")}}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("stage", "sdk", "cache", "out"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--marker-sha256", required=True)
    parser.add_argument("--phase", choices=("inputs", "resolved"), required=True)
    parser.add_argument("--before", type=Path)
    args = parser.parse_args()
    try:
        stage, sdk, cache, out = map(checked, (args.stage, args.sdk, args.cache, args.out))
        need(stage.drive.upper() == "D:" and stage != Path(stage.anchor), "Require isolated D: stage")
        need(all(not stage.is_relative_to(p) and not p.is_relative_to(stage) for p in (sdk, cache)),
             "Stage overlaps SDK/cache")
        need(out.is_relative_to(stage / "native-evidence") and not out.exists(),
             "Require fresh benchmark evidence file in native stage")
        data = capture(stage, args.marker_sha256, sdk, cache, args.phase)
        with out.open("x", encoding="utf-8") as stream:
            json.dump(data, stream, indent=2, sort_keys=True)
            stream.write("\n")
        if args.before is not None:
            need(data == json_file(args.before), "Benchmark custody changed")
        print(f"Benchmark {args.phase} custody verified")
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        print(f"Benchmark custody failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
