#!/usr/bin/env python3
"""Fail if any UI/source Unicode character lacks a bundled offline font glyph.

Uses fontTools when available; otherwise a dependency-free TrueType/OpenType
cmap reader parses the same Unicode subtables. This is cmap coverage, not a
claim that every glyph was visually inspected.
"""
from __future__ import annotations

import argparse
import importlib.util
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[4]
EXAMPLE = ROOT / "pkg/droplets_ui/example"
FONTS = (
    EXAMPLE / "assets/fonts/Geist.ttf",
    EXAMPLE / "assets/fonts/GeistMono.ttf",
    EXAMPLE / "assets/fonts/CalSans.ttf",
    EXAMPLE / "assets/fonts/NotoSansSymbols.ttf",
    EXAMPLE / "assets/fonts/NotoSansSymbols2.ttf",
)
SOURCE_ROOTS = (EXAMPLE / "lib", ROOT / "pkg/droplets_ui/lib")


def _cmap_stdlib(path: Path) -> set[int]:
    data = path.read_bytes()
    tables_count = struct.unpack(">H", data[4:6])[0]
    tables = {}
    for index in range(tables_count):
        tag = data[12 + index * 16 : 16 + index * 16].decode("latin1")
        offset, length = struct.unpack(">II", data[20 + index * 16 : 28 + index * 16])
        tables[tag] = (offset, length)
    offset, length = tables["cmap"]
    table = data[offset : offset + length]
    count = struct.unpack(">H", table[2:4])[0]
    found: set[int] = set()
    for index in range(count):
        _, _, sub_offset = struct.unpack(">HHI", table[4 + index * 8 : 12 + index * 8])
        fmt = struct.unpack(">H", table[sub_offset : sub_offset + 2])[0]
        if fmt == 4:
            seg_count = struct.unpack(">H", table[sub_offset + 6 : sub_offset + 8])[0] // 2
            end = struct.unpack(
                f">{seg_count}H", table[sub_offset + 14 : sub_offset + 14 + 2 * seg_count]
            )
            start = struct.unpack(
                f">{seg_count}H",
                table[
                    sub_offset + 16 + 2 * seg_count : sub_offset + 16 + 4 * seg_count
                ],
            )
            delta = struct.unpack(
                f">{seg_count}h",
                table[
                    sub_offset + 16 + 4 * seg_count : sub_offset + 16 + 6 * seg_count
                ],
            )
            range_pos = sub_offset + 16 + 6 * seg_count
            range_off = struct.unpack(
                f">{seg_count}H", table[range_pos : range_pos + 2 * seg_count]
            )
            for seg, (first, last, offset_delta, ro) in enumerate(
                zip(start, end, delta, range_off)
            ):
                for cp in range(first, min(last, 0xFFFF) + 1):
                    if ro == 0:
                        gid = (cp + offset_delta) & 0xFFFF
                    else:
                        addr = range_pos + 2 * seg + ro + 2 * (cp - first)
                        gid = (
                            struct.unpack(">H", table[addr : addr + 2])[0]
                            if addr + 2 <= len(table)
                            else 0
                        )
                        if gid:
                            gid = (gid + offset_delta) & 0xFFFF
                    if gid:
                        found.add(cp)
        elif fmt == 12:
            groups = struct.unpack(">I", table[sub_offset + 12 : sub_offset + 16])[0]
            for group in range(groups):
                first, last, _ = struct.unpack(
                    ">III",
                    table[
                        sub_offset + 16 + group * 12 : sub_offset + 28 + group * 12
                    ],
                )
                found.update(range(first, min(last, 0x10FFFF) + 1))
    return found


def cmap(path: Path) -> set[int]:
    try:
        from fontTools.ttLib import TTFont  # type: ignore
    except ImportError:
        return _cmap_stdlib(path)
    with TTFont(str(path), lazy=True) as font:
        return set(font.getBestCmap() or {})


def source_codepoints(roots=SOURCE_ROOTS):
    points: dict[int, list[str]] = {}
    for root in roots:
        for path in sorted(root.rglob("*.dart")):
            if path.name.endswith(".g.dart"):
                continue
            for line_number, line in enumerate(
                path.read_text(encoding="utf-8").splitlines(), 1
            ):
                for char in line:
                    if ord(char) > 0x7F:
                        points.setdefault(ord(char), []).append(
                            f"{path.relative_to(ROOT).as_posix()}:{line_number}"
                        )
    return points


def check(fonts=FONTS, roots=SOURCE_ROOTS):
    covered: set[int] = set()
    missing_fonts = []
    for font in fonts:
        if not font.is_file():
            missing_fonts.append(font.relative_to(ROOT).as_posix())
            continue
        covered |= cmap(font)
    if missing_fonts:
        raise ValueError("Missing bundled font assets: " + ", ".join(missing_fonts))
    points = source_codepoints(roots)
    missing = {
        cp: locations
        for cp, locations in points.items()
        if cp not in covered
    }
    if missing:
        details = ", ".join(
            f"U+{cp:04X} ({chr(cp)!r}) at {locs[0]}"
            for cp, locs in sorted(missing.items())
        )
        raise ValueError("Characters lack bundled offline glyphs: " + details)
    return len(points), len(covered)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.parse_args()
    try:
        chars, glyphs = check()
    except (OSError, ValueError, KeyError) as error:
        print(f"FONT COVERAGE FAIL: {error}", file=sys.stderr)
        return 1
    backend = "fontTools" if importlib.util.find_spec("fontTools") else "stdlib-cmap"
    print(
        f"FONT COVERAGE PASS ({backend}): {chars} non-ASCII codepoints in UI "
        f"and displayed Dart source resolve in {len(FONTS)} bundled fonts "
        f"({glyphs} total cmap codepoints)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
