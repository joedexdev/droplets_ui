#!/usr/bin/env python3
"""Generate/check the Gallery's synchronous view of the local CLI registry.

Default input is the sibling CLI's canonical, independently tested command
manifest. No network lookups or cross-package runtime dependencies.
"""
import argparse
import json
from pathlib import Path

example = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--manifest", type=Path, default=example.parent.parent / "liquidglass_ui_cli/gallery_commands.json")
parser.add_argument("--check", action="store_true")
args = parser.parse_args()
data = json.loads(args.manifest.read_text())
out = example / "lib/catalog_cli_commands.g.dart"
lines = ["// Generated from pkg/liquidglass_ui_cli/gallery_commands.json. Do not edit.",
         "// Run python3 tool/sync_cli_commands.py from the example folder.", "",
         "const catalogCliItemsBySource = <String, List<String>>{"]
for path, ids in sorted(data.items()):
    if not path.startswith("lib/catalog_") or not (example / path).is_file() or not ids or len(set(ids)) != len(ids):
        raise SystemExit(f"Invalid CLI demo entry: {path} {ids}")
    command = ", ".join(repr(x) for x in ids)
    line = f"  '{path}': [{command}],"
    if len(line) <= 80:
        lines.append(line)
    else:
        lines.append(f"  '{path}': [")
        lines.extend(f"    {item!r}," for item in ids)
        lines.append("  ],")
lines += ["};", ""]
result="\n".join(lines)
if args.check:
    if not out.is_file() or out.read_text() != result:
        raise SystemExit("Stale Gallery CLI commands; run tool/sync_cli_commands.py")
else:
    out.write_text(result)
print(f"{'Verified' if args.check else 'Generated'} commands for {len(data)} distinct demo source files.")
