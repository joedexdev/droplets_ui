"""Optional browser parity smoke for verify.py's pair of temporary clean consumers.
    python web_verify.py /path/to/liquid-install-proof-... /path/to/captures
Requires Flutter, Node and Playwright/Chromium for the capture (not app runtime).
"""
import json, os, shutil, subprocess, sys
from pathlib import Path

base=Path(sys.argv[1]).resolve(); output=Path(sys.argv[2]).resolve()
here=Path(__file__).resolve().parent
font=here.parents[1]/'liquidglass_ui/example/assets/fonts/Geist.ttf'
output.mkdir(parents=True,exist_ok=True)
for name in ('package','source'):
    app=base/name
    (app/'web').mkdir(exist_ok=True)
    (app/'web/index.html').write_text('<!doctype html><html><head><base href="/"><meta charset="utf-8"></head><body><script src="flutter_bootstrap.js" async></script></body></html>')
    (app/'assets').mkdir(exist_ok=True); shutil.copyfile(font,app/'assets/Geist.ttf')
    # Use a real, identical typeface on both surfaces. Existing Flutter section
    # in the source install also contains shader declarations: leave it intact.
    f=app/'pubspec.yaml'; s=f.read_text()
    if 'family: ProofGeist' not in s:
        spec="  fonts:\n    - family: ProofGeist\n      fonts:\n        - asset: assets/Geist.ttf\n"
        s=s.replace('\nflutter:\n','\nflutter:\n'+spec,1) if '\nflutter:\n' in s else s+'\nflutter:\n'+spec
        f.write_text(s)
    dart=app/'lib/main.dart'; s=dart.read_text()
    if '_webWitnessStart' not in s:
        s=s.replace("import 'package:flutter/widgets.dart';","import 'package:flutter/widgets.dart';\nimport 'package:flutter/semantics.dart';\nimport 'dart:ui' as ui;")
        keys=sorted(p.name for p in (base/'source/shaders/liquid').glob('*.frag'))
        prefix='packages/liquidglass_ui/shaders/' if name=='package' else 'shaders/liquid/'
        insert="void main() => _webWitnessStart();\nFuture<void> _webWitnessStart() async {\n  WidgetsFlutterBinding.ensureInitialized();\n  SemanticsBinding.instance.ensureSemantics();\n  for (final key in const <String>"+json.dumps([prefix+n for n in keys])+") { await ui.FragmentProgram.fromAsset(key); }\n  runApp(witness(onSave: (){}, boundary: GlobalKey()));\n}"
        s=s.replace("void main() => runApp(witness(onSave: (){}, boundary: GlobalKey()));",insert)
        dart.write_text(s)
    subprocess.run(['flutter','build','web','--release','--no-pub','--no-web-resources-cdn'],cwd=app,check=True)
subprocess.run(['node',str(here/'web_witness.cjs'),str(base),str(output)],check=True)
