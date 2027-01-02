#!/usr/bin/env python3
"""Create a fresh writable GPU native stage; never invoke Flutter or Dart."""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import subprocess
import sys

from validate_gpu_dependency_custody import (
    ROOT, GPU, PROBE, BASELINE, checked_path, committed_inputs, checkout_matches,
    canonical_digest, copy_exact, file_path, need, git, observe, read_json,
    sha256_file, validate_identity, write_json,
)

ROOT_SUPPORT = (
    "shaders/optics.glsl",
    "tool/generate_shaders.dart",
    "tool/frost_optimization/efficient_arithmetic.dart",
)


def support_inputs(head):
    result = {}
    objects = {}
    for relative in ROOT_SUPPORT:
        oid = git("rev-parse", head + ":" + relative).decode().strip()
        data = file_path(ROOT, relative).read_bytes()
        need(checkout_matches(relative, data, oid), f"Root shader input differs from reviewed Git object: {relative}")
        result[relative] = hashlib.sha256(data).hexdigest()
        objects[relative] = oid
    return result, objects


def stage_native(snapshot, digest, head, out, *, checkout_baseline=False):
    out = checked_path(out)
    if snapshot is not None:
        snapshot = checked_path(snapshot)
    need(out.drive.upper() == "D:" and out != Path(out.anchor) and not out.exists()
         and (snapshot is None or snapshot.drive.upper() == "D:"),
         "Require a fresh D: native stage and, when supplied, a frozen D: snapshot")
    for root in (ROOT, *([snapshot] if snapshot is not None else [])):
        need(not out.is_relative_to(root) and not root.is_relative_to(out),
             f"Native stage overlaps source: {root}")
    for parent in out.parents:
        need(not any((parent / marker).exists() for marker in
                     ("source-identity.json", ".gpu-native-stage.json",
                      "evidence/report.json", "bin/cache/flutter_tools.snapshot")),
             f"Native stage cannot be nested inside historical evidence or SDK: {parent}")
    baseline_objects = {}
    if checkout_baseline:
        need(snapshot is None and digest is None, "Checkout mode is separate from a frozen snapshot")
        source = ROOT / BASELINE
        baseline_files, baseline_objects = committed_inputs(head, BASELINE)
        digest = canonical_digest(baseline_files)
        identity_sha = None
    else:
        need(snapshot is not None and digest is not None, "Frozen snapshot and digest required")
        source, identity = validate_identity(snapshot, digest)
        baseline_files = identity["files"]
        identity_sha = sha256_file(snapshot / "source-identity.json")
    gpu, gpu_objects = committed_inputs(head, GPU)
    probe, probe_objects = committed_inputs(head, PROBE)
    support, support_objects = support_inputs(head)
    need("pubspec.lock" in baseline_files and "example/pubspec.lock" in gpu,
         "Required baseline or GPU example lock absent")
    # The revised preparation script must be reviewed/committed with the
    # staged GPU inputs. Never fall back to an older implicit PATH launcher.
    prep = (ROOT / GPU / "example/tool/prepare_windows.ps1").read_text(encoding="utf-8-sig")
    need("optional-gpu-native-writable-stage" in prep and "--enforce-lockfile" in prep,
         "Selected commit does not contain hardened native preparation")
    need(not any(n.startswith("example/windows/") for n in gpu),
         "Expected a fresh optional example without a tracked Windows runner")
    out.mkdir(parents=True, exist_ok=False)
    copy_exact(source, out / BASELINE, baseline_files)
    copy_exact(ROOT / GPU, out / GPU, gpu)
    copy_exact(ROOT / PROBE, out / PROBE, probe)
    for name, sha in support.items():
        destination = file_path(out, name)
        destination.parent.mkdir(parents=True, exist_ok=True)
        data = file_path(ROOT, name).read_bytes()
        need(hashlib.sha256(data).hexdigest() == sha, f"Root support changed: {name}")
        destination.write_bytes(data)
    files = {
        **{BASELINE + "/" + k: v for k, v in baseline_files.items()},
        **{GPU + "/" + k: v for k, v in gpu.items()},
        **{PROBE + "/" + k: v for k, v in probe.items()},
        **support,
    }
    need(observe(out, files) == files, "Staged input mismatch")
    need(observe(source, baseline_files) == baseline_files, "Baseline source changed during staging")
    if snapshot is not None:
        need(sha256_file(snapshot / "source-identity.json") == identity_sha,
             "Frozen source identity changed during staging")
    need(observe(ROOT / GPU, gpu) == gpu and observe(ROOT / PROBE, probe) == probe
         and observe(ROOT, support) == support, "Tracked inputs changed during staging")
    (out / "native-temp").mkdir()
    (out / "native-evidence").mkdir()
    marker = {
        "schema": 1, "purpose": "optional-gpu-native-writable-stage", "stageRoot": str(out),
        "sourceOrigin": "reviewed-git-checkout" if checkout_baseline else "frozen-snapshot",
        "snapshot": str(snapshot) if snapshot is not None else None,
        "sourceDigest": digest, "sourceIdentitySha256": identity_sha,
        "gpuHead": head, "files": files,
        "gitObjects": {BASELINE: baseline_objects, GPU: gpu_objects,
                       PROBE: probe_objects, "rootSupport": support_objects},
        "distributionApproved": False,
    }
    # Marker is created last; an interrupted copy is never executable.
    write_json(out / ".gpu-native-stage.json", marker)
    print(f"Prepared fresh writable native stage: {out}; no SDK command run")


def verify_stage(stage, marker_sha):
    stage = checked_path(stage)
    need(stage.drive.upper() == "D:" and stage != Path(stage.anchor), "Require a D: native stage")
    marker_path = file_path(stage, ".gpu-native-stage.json")
    need(sha256_file(marker_path) == marker_sha, "Native stage marker changed")
    marker = read_json(marker_path)
    need(marker["schema"] == 1 and marker["purpose"] == "optional-gpu-native-writable-stage"
         and checked_path(Path(marker["stageRoot"])) == stage, "Invalid native stage identity")
    files = marker["files"]
    need({BASELINE + "/pubspec.lock", GPU + "/pubspec.lock",
          GPU + "/example/pubspec.lock"}.issubset(files), "Missing authored lock identity")
    need(observe(stage, files) == files and sha256_file(marker_path) == marker_sha,
         "Native stage authored input or lock drift")
    print(f"Verified {len(files)} native stage authored files and locks")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--snapshot", type=Path)
    mode.add_argument("--checkout-baseline", action="store_true",
                      help="Stage baseline from the same exact reviewed Git commit (CI)")
    mode.add_argument("--verify-stage", type=Path)
    parser.add_argument("--source-digest")
    parser.add_argument("--gpu-head")
    parser.add_argument("--out", type=Path)
    parser.add_argument("--marker-sha256")
    args = parser.parse_args()
    try:
        if args.verify_stage is not None:
            need(args.marker_sha256 and not any((args.snapshot, args.source_digest, args.gpu_head, args.out)),
                 "Verification requires only --verify-stage and --marker-sha256")
            verify_stage(args.verify_stage, args.marker_sha256)
        else:
            need(args.gpu_head and args.out and not args.marker_sha256, "Source commit and fresh output required")
            stage_native(args.snapshot, args.source_digest, args.gpu_head, args.out,
                         checkout_baseline=args.checkout_baseline)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        print(f"GPU native staging failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
