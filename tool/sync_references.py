"""Check exact research trees offline by default. Never rewrite an existing checkout."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FOLDERS = {
    "Original Liquid Glass": "original", "liquid_glass_renderer": "renderer",
    "g1455": "g1455", "liquid_glass_widgets": "widgets",
    "Liquidum": "liquidum", "liquid_glass_easy": "easy",
}


def git(path, *args):
    return subprocess.check_output(
        ["git", "-C", str(path), *args], text=True, timeout=180,
        env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1"},
    ).strip()


def verify(path, source):
    if not (path / ".git").exists():
        raise ValueError("missing checkout")
    if git(path, "remote", "get-url", "origin").removesuffix(".git") != source["url"]:
        raise ValueError("unexpected origin")
    if git(path, "rev-parse", "HEAD") != source["commit"]:
        raise ValueError("incorrect revision")
    if git(path, "status", "--porcelain"):
        raise ValueError("local changes, leaving checkout untouched")
    tree = git(path, "ls-tree", "-r", "HEAD").splitlines()
    blobs = {row.split()[2] for row in tree if row.split()[1] == "blob"}
    if not blobs or any(row.startswith("S ") for row in git(path, "ls-files", "-t").splitlines()):
        raise ValueError("empty or sparse checkout")
    git(path, "fsck", "--no-dangling", "--full")
    if "?" in git(path, "rev-list", "--objects", "--missing=print", "--no-object-names", "HEAD"):
        raise ValueError("incomplete object database")
    licenses = [row.split("\t")[-1] for row in tree
                if Path(row.split("\t")[-1]).name.upper().startswith("LICENSE")]
    if not licenses:
        raise ValueError("no license record")
    return {"blobs": len(blobs), "licenses": licenses}


def sync(source, restore, updates):
    path = ROOT / ".research" / FOLDERS[source["name"]]
    if restore and not path.exists():
        path.parent.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            stage = Path(tmp) / "checkout"
            stage.mkdir()
            git(stage, "init", "-q")
            git(stage, "remote", "add", "origin", source["url"])
            git(stage, "fetch", "-q", "--no-tags", "--depth=1", "origin", source["commit"])
            git(stage, "checkout", "-q", "--detach", source["commit"])
            verify(stage, source)
            stage.rename(path)
    result = verify(path, source)
    if updates:
        result["remoteHead"] = git(path, "ls-remote", "--exit-code", "origin", "HEAD").split()[0]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    for flag in ("check", "restore", "check-updates"):
        mode.add_argument("--" + flag, action="store_true")
    args = parser.parse_args()
    sources = json.loads((ROOT / "reference/upstream_manifest.json").read_text())["sources"]
    if len(sources) != len(FOLDERS) or {s["name"] for s in sources} != FOLDERS.keys():
        parser.error("update the research folder mapping")
    failed = False
    for source in sources:
        try:
            result = sync(source, args.restore, args.check_updates)
        except (ValueError, subprocess.SubprocessError, OSError) as exc:
            result = {"error": str(exc)}
            failed = True
        print(json.dumps({"name": source["name"], "commit": source["commit"], **result}), flush=True)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
