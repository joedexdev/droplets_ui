"""Build the release app and exercise its compiled shaders in Flutter Web tests."""
import argparse
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def run(*args):
    subprocess.run(["flutter", *args], cwd=ROOT, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", type=Path, help="Use an existing release directory")
    parser.add_argument("--wasm", action="store_true", help="Test the Wasm renderer")
    args = parser.parse_args()
    target_flags = ["--wasm"] if args.wasm else []
    build = args.build
    if build is None:
        run("build", "web", "--release", "--no-web-resources-cdn", "--no-pub", *target_flags)
        build = ROOT / "build/web"
    # Flutter 3.50's web test server serves test/ as the document root. The
    # tester's unit_test_assets contain native shaders, not CanvasKit JSON.
    # Stage only these generated assets and never overwrite app fixtures.
    source = build / "assets/packages/droplets_ui/shaders"
    target = ROOT / "test/assets/packages/droplets_ui/shaders"
    created = []
    for directory in (target, *target.parents):
        if directory.exists():
            break
        created.append(directory)
    target.mkdir(parents=True, exist_ok=False)
    staged = []
    try:
        for shader in source.glob("*.frag"):
            copy = target / shader.name
            shutil.copyfile(shader, copy)
            staged.append(copy)
        if not staged:
            raise RuntimeError("Release build contains no droplets_ui shaders")
        run("test", "--no-pub", "--platform", "chrome", "-r", "expanded", *target_flags,
            "test/painted_scene_test.dart", "test/shared_explicit_frost_test.dart",
            "test/gallery_adaptive_quality_test.dart")
    finally:
        for copy in staged:
            copy.unlink(missing_ok=True)
        for directory in created:
            if any(directory.iterdir()):
                break
            directory.rmdir()


if __name__ == "__main__":
    main()
