"""Check the explicitly scoped pure-Dart line coverage from Flutter LCOV."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys


CORE = (
    "lib/src/geometry/droplet_geometry.dart",
    "lib/src/physics/droplet_motion.dart",
    "lib/src/foundation/droplet_page_optics.dart",
    "lib/src/foundation/droplet_page_optics_controller.dart",
    "lib/src/controls/droplet_popup_stretch_history.dart",
)
TARGET = 85


def digest(data):
    return hashlib.sha256(data).hexdigest()


def source_name(name, package):
    # Flutter emits package-relative SF paths; accept absolute paths only
    # when they resolve to the actual package, never match by suffix alone.
    name = name.replace("\\", "/")
    if name.startswith("lib/"):
        return name
    path = Path(name)
    if path.is_absolute():
        try:
            return path.resolve().relative_to(package).as_posix()
        except ValueError:
            return None
    return None


def records(lcov, package):
    result = {}
    current = None
    active = False
    lines = {}
    totals = {}
    for number, row in enumerate(lcov.splitlines(), 1):
        if not row:
            continue
        if row.startswith("TN:") and not active:
            continue
        if row.startswith("SF:"):
            if active or not row[3:]:
                raise ValueError(f"Invalid SF at LCOV line {number}")
            active = True
            current = source_name(row[3:], package)
            lines, totals = {}, {}
        elif row == "end_of_record":
            if not active:
                raise ValueError(f"Unexpected record end at LCOV line {number}")
            if current in CORE:
                if current in result or not lines:
                    raise ValueError(f"Duplicate or empty scoped record: {current}")
                actual = {"LF": len(lines), "LH": sum(v > 0 for v in lines.values())}
                if any(actual[k] != v for k, v in totals.items()):
                    raise ValueError(f"Inconsistent LCOV totals: {current}")
                result[current] = lines
            active = False
        elif not active:
            raise ValueError(f"Unexpected LCOV data outside record at line {number}")
        elif current in CORE:
            if row.startswith("DA:"):
                match = re.fullmatch(r"DA:([1-9][0-9]*),([0-9]+)(?:,[^,\s]+)?", row)
                if not match:
                    raise ValueError(f"Malformed DA at LCOV line {number}")
                line, hits = map(int, match.groups())
                if line in lines:
                    raise ValueError(f"Duplicate DA for {current}:{line}")
                lines[line] = hits
            elif row.startswith(("LF:", "LH:")):
                key, value = row.split(":", 1)
                if key in totals or not re.fullmatch(r"[0-9]+", value):
                    raise ValueError(f"Malformed/duplicate {key} at LCOV line {number}")
                totals[key] = int(value)
            elif not row.startswith(("FN:", "FNDA:", "FNF:", "FNH:", "BRDA:", "BRF:", "BRH:")):
                raise ValueError(f"Unknown scoped LCOV record at line {number}")
    if active:
        raise ValueError("Unterminated LCOV record")
    missing = set(CORE) - result.keys()
    if missing:
        raise ValueError("Missing scoped LCOV records: " + ", ".join(sorted(missing)))
    return result


def assess(lcov_path, package):
    report = {"schema": 1, "status": "FAIL", "target_percent": TARGET,
              "scope": list(CORE), "files": [], "errors": []}
    try:
        package = package.resolve()
        raw = lcov_path.read_bytes()
        report["lcov_sha256"] = digest(raw)
        coverage = records(raw.decode("utf-8"), package)
        for name in CORE:
            source = (package / name).read_bytes()
            lines = coverage[name]
            if max(lines) > len(source.splitlines()):
                raise ValueError(f"Out-of-range source line: {name}")
            hit = sum(count > 0 for count in lines.values())
            report["files"].append({
                "path": name, "source_sha256": digest(source),
                "lines_found": len(lines), "lines_hit": hit,
                "percent": 100 * hit / len(lines),
                "uncovered_lines": sorted(line for line, count in lines.items() if not count),
            })
        found = sum(f["lines_found"] for f in report["files"])
        hit = sum(f["lines_hit"] for f in report["files"])
        report["aggregate"] = {"lines_found": found, "lines_hit": hit,
                               "percent": 100 * hit / found}
        if 100 * hit < TARGET * found:
            report["errors"].append("Scoped aggregate line coverage below target")
        else:
            report["status"] = "PASS"
    except (OSError, ValueError) as exc:
        report["errors"].append(str(exc))
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=Path, required=True)
    parser.add_argument("--lcov", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--test-outcome", choices=("success", "failure", "skipped", "cancelled"),
                        required=True, help="Outcome of the actual coverage-producing test run")
    args = parser.parse_args()
    report = assess(args.lcov, args.package)
    report["test_outcome"] = args.test_outcome
    if os.environ.get("GITHUB_SHA"):
        report["checkout_sha"] = os.environ["GITHUB_SHA"]
    if args.test_outcome != "success":
        report["status"] = "FAIL"
        report["errors"].append("Coverage-producing tests did not succeed")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report.get("aggregate", {})), report["status"])
    for error in report["errors"]:
        print(error, file=sys.stderr)
    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
