"""Exercise all actual Gallery source files as clean source-installed consumers.

python3 pkg/liquidglass_ui_cli/integration/catalog_verify.py OUT
Requires the pinned Flutter SDK, cached dependencies, and Pillow for pixel comparison.
Uses disposable apps outside the checkout. No source editing in the upstream Gallery.
"""
from __future__ import annotations
import argparse, json, os, re, shutil, subprocess, sys, tempfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tool'))
from gallery_recipes import CLI, CORE, GALLERY, DEST, barrel, demo_files, gallery_routes, resolve
from build_registry import make_registry
def run(cmd,cwd,**kw):
    print('+',' '.join(map(str,cmd)),flush=True)
    return subprocess.run(list(map(str,cmd)),cwd=cwd,text=True,check=True,**kw)
def put(f,s):
    f.parent.mkdir(parents=True,exist_ok=True); f.write_text(s)
def make_app(app, package=False):
    put(app/'pubspec.yaml','name: catalog_owner\npublish_to: none\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\n'+('  intl: ^0.20.3\n  liquidglass_ui:\n    path: '+json.dumps(str(CORE))+'\n' if package else '')+'dev_dependencies:\n  flutter_test:\n    sdk: flutter\n')
def selected_source(app,mode,recipes):
    mode_import= re.compile(r"package:liquidglass_ui/(?:liquidglass_ui|widgets|src/controls/liquid_optical_submenu)\.dart")
    demos={}; by_path={p:c for _,p,c in gallery_routes()}
    for i,(path,ids) in enumerate(recipes.items()):
        key='r'+str(i)
        code=app/'lib'/key
        # An isolated recipe namespace makes every demo import ONLY its specific
        # install command's APIs, not an all-controls omnibus export.
        public='package:catalog_owner/'+key+'/exports.dart'
        if mode=='source':
            put(code/'exports.dart',''.join(f"export 'package:catalog_owner/{barrel(s)[4:]}';\n" for s in ids))
        for fp in demo_files(path):
            src=fp.read_text()
            # The live alarm uses DateTime.now() and can roll to a different
            # minute in the time between the two processes. Pin *only* the demo
            # clock in these capture-only copies. Neither product implementation
            # is rewritten; the Gallery originals retain their real clock.
            src=src.replace('DateTime.now()', 'DateTime(2026, 12, 24, 10, 24)')
            if mode=='source': src=mode_import.sub(public,src)
            put(code/fp.relative_to(GALLERY/'lib'),src)
        demos[key]=(path,by_path[path])
    imports='\n'.join(f"import '{key}/{p[4:]}' as {key};" for key,(p,_) in demos.items())
    put(app/'lib/main.dart',"import 'package:flutter/widgets.dart';\n"+imports+"\nfinal demos = <String, WidgetBuilder>{\n"+
        ''.join(f"  '{Path(p).stem}': (_) => const {key}.{c}(),\n" for key,(p,c) in demos.items())+
        "};\nvoid main() => runApp(WidgetsApp(color: const Color(0xff23252a), pageRouteBuilder:<T>(s,b)=>PageRouteBuilder<T>(settings:s,pageBuilder:(c,a,z)=>b(c)),home:Builder(builder:demos.values.first)));\n")
CHECK=r"""import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:catalog_owner/main.dart' as app;

void main() {
  const names=<String>SHADERS;
  const out=OUT;
  testWidgets('load each required fragment program', (tester) async {
    await tester.runAsync(() async {
      for(final name in names){await ui.FragmentProgram.fromAsset(name);}
    });
  });
  for(final e in app.demos.entries){
    testWidgets('mount and render: ${e.key}', (tester) async {
      await tester.view.resetPhysicalSizeLater();
      await tester.runAsync(()async{
        const fonts=<String,String>WITNESS_FONTS;
        for(final e in fonts.entries) {
          final loader=FontLoader(e.key);
          loader.addFont(Future.value(ByteData.sublistView(await File(e.value).readAsBytes())));
          await loader.load();
        }
      });
      final k=GlobalKey();
      final widget=WidgetsApp(debugShowCheckedModeBanner:false, color:const Color(0xffececee),
        pageRouteBuilder:<T>(s,b)=>PageRouteBuilder<T>(settings:s,pageBuilder:(c,a,z)=>b(c)),
        home: ColoredBox(color:const Color(0xffececee),child:Center(child:
          RepaintBoundary(key:k,child:SizedBox(width:700,height:580,child:
            ColoredBox(color:const Color(0xffececee),child:DefaultTextStyle(
              style:const TextStyle(fontFamily:'Geist', fontSize:14,color:Color(0xff16171a)),
              child:Center(child:Builder(builder:e.value)))))))));
      await tester.pumpWidget(widget);
      for(final ms in [16,32,48,80,96]){await tester.pump(Duration(milliseconds:ms));}
      expect(tester.takeException(),isNull,reason:e.key);
      final box=k.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(()async {
        // A live ticker may schedule the next paint from a post-frame callback.
        // Read the composited layer we just painted, not a promised future frame.
        final img=await (box.layer! as OffsetLayer).toImage(Offset.zero & box.size, pixelRatio:1);
        final data=await img.toByteData(format:ui.ImageByteFormat.png);
        await File('$out/${e.key}.png').writeAsBytes(data!.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
        img.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink()); await tester.pump();
    });
  }
}
extension FrameSize on TestFlutterView {
  Future<void> resetPhysicalSizeLater() async {physicalSize=const Size(900,700);devicePixelRatio=1; addTearDown(resetPhysicalSize);addTearDown(resetDevicePixelRatio);}
}
"""
def main(out,workspace=None):
    recipes=resolve();assert json.loads(DEST.read_text())==recipes
    tmp=workspace or Path(tempfile.mkdtemp(prefix='liquid-catalog-owned-'));print('Temporary apps:',tmp,flush=True);out.mkdir(parents=True,exist_ok=True)
    registry=make_registry(); items=registry['items']; exe=tmp/('liquid.exe' if os.name=='nt' else 'liquid')
    run(['dart','pub','get','--offline'],CLI)
    run(['dart','compile','exe','bin/liquid.dart','-o',exe],CLI)
    ids=run([exe,'list'],tmp,capture_output=True).stdout.splitlines(); assert set(ids)==set(items)
    # Real one-command bootstrap from an empty consumer for every recipe; ensure
    # planned paths/shaders are exactly written (no dependency on a prior add).
    distinct={tuple(v) for v in recipes.values()}
    for i,recipe in enumerate(sorted(distinct)):
        app=tmp/f'isolated-{i}';make_app(app)
        run([exe,'add',*recipe,'--no-pub'],app,capture_output=True)
        receipt=json.loads((app/'.liquid/registry.lock.json').read_text())
        expected=set().union(*(set(items[s]['files']) for s in recipe));assert set(receipt['files'])==expected
        assert all((app/f).is_file() for f in expected)
        # Rewritten local part/import/export targets must exist in this exact install.
        from build_registry import DIRECTIVE
        for f in expected:
            if not f.endswith('.dart'):continue
            src=(app/f).read_text(); assert 'package:liquidglass_ui/' not in src and 'packages/liquidglass_ui/shaders/' not in src
            for _,uri in DIRECTIVE.findall(src):
                if ':' not in uri: assert ((app/f).parent/uri).is_file(),(recipe,f,uri)
    modes=('source','package'); summary={'components':ids,'route_placements':len(gallery_routes()),'unique_demo_sources':len(recipes),'isolated_commands':len(distinct)}
    for mode in modes:
        app=tmp/mode;make_app(app,mode=='package')
        if mode=='source':
            run([exe,'add',*ids,'--no-pub'],app,capture_output=True)
            owned=app/'lib/ui/liquid/controls/liquid_button.dart'
            owned.write_text(owned.read_text()+'\n// Private consumer edit.\n')
            before=(owned.read_bytes(),(app/'pubspec.yaml').read_bytes(),(app/'.liquid/registry.lock.json').read_bytes())
            msg=run([exe,'add',*reversed(ids),'--no-pub'],app,capture_output=True).stdout
            assert '0 file change(s)' in msg and before==(owned.read_bytes(),(app/'pubspec.yaml').read_bytes(),(app/'.liquid/registry.lock.json').read_bytes())
        run(['flutter','pub','get','--offline'],app)
        if mode=='source':
            config=json.loads((app/'.dart_tool/package_config.json').read_text())
            packages={p['name'] for p in config['packages']}
            assert not {'liquidglass_ui','liquidglass_ui_cli','material_ui','cupertino_ui','shiki_flutter'} & packages
        selected_source(app,mode,recipes)
        dest=out/mode;dest.mkdir(exist_ok=True)
        shaders=sorted(set().union(*(set(v['shaders']) for v in items.values())))
        if mode=='package': shaders=[s.replace('shaders/liquid/','packages/liquidglass_ui/shaders/') for s in shaders]
        # Fixture-only assets: match the Gallery's explicit Geist families and icon
        # font. Without those, flutter_test substitutes Ahem rectangles. No font or
        # Material widget library is installed by the component CLI.
        fonts_dir=GALLERY/'assets/fonts'
        fonts={name:str(fonts_dir/file) for name,file in {
            'Geist':'Geist.ttf','Geist Mono':'GeistMono.ttf','Cal Sans':'CalSans.ttf'
        }.items()}
        flutter_bin=Path(shutil.which('flutter')).resolve().parent
        fonts['MaterialIcons']=str(flutter_bin/'cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        assert all(Path(f).is_file() for f in fonts.values()), fonts
        put(app/'test/gallery_test.dart',CHECK.replace('SHADERS',json.dumps(shaders)).replace('OUT',json.dumps(str(dest))).replace('WITNESS_FONTS',json.dumps(fonts)))
        run(['flutter','test','--no-pub','--reporter','expanded','test/gallery_test.dart'],app)
        summary['shader_programs_per_consumer']=len(shaders)
    # A frame match at one deterministic instant is not an interaction or performance claim.
    metrics={}
    try:
        from PIL import Image,ImageChops,ImageDraw,ImageFont
    except ImportError:raise SystemExit('Pillow required to compare recorded frames; keep existing workspace.')
    ordered={s:Path(p).stem for s,p,c in reversed(gallery_routes())}
    board=Image.new('RGB',(1200,((len(ordered)+3)//4)*246),(238,239,242));draw=ImageDraw.Draw(board)
    font=ImageFont.truetype(str(CORE/'example/assets/fonts/Geist.ttf'),18)
    for k in sorted(recipes):
        name=Path(k).stem
        a=Image.open(out/'package'/(name+'.png')).convert('RGB'); b=Image.open(out/'source'/(name+'.png')).convert('RGB')
        diff=ImageChops.difference(a,b);diffpx=sum(1 for pixel in diff.getdata() if any(pixel))
        metrics[name]={'different_pixels':diffpx,'pixels':a.width*a.height}
    for i,(s,name) in enumerate(ordered.items()):
        src=Image.open(out/'source'/(name+'.png')).convert('RGB');src.thumbnail((292,206))
        x=(i%4)*300;y=(i//4)*246;board.paste(src,(x+(300-src.width)//2,y));draw.text((x+10,y+208),s,font=font,fill='#172334')
    board.save(out/'source-catalog.jpg',quality=90)
    summary.update({'fixed_frame':metrics,'zero_pixel_pairs':sum(m['different_pixels']==0 for m in metrics.values()),'demo_clock':'2026-12-24 10:24 (test fixture only)', 'scope':'Native Flutter test-renderer after 272ms. Gallery fonts loaded; display clock fixed in both demo fixtures. Not React or full interaction acceptance.'})
    (out/'metrics.json').write_text(json.dumps(summary,indent=2)+'\n');print(json.dumps({k:v for k,v in summary.items() if k!='fixed_frame'},indent=2))
    assert summary['zero_pixel_pairs']==len(metrics), 'Package/local difference: inspect the recorded frames.'
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('output',type=Path);a=p.parse_args();main(a.output.resolve())
