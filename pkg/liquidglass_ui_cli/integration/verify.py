"""Rebuild two independent clean consumers, capture identical state and compare pixels.
Run: python3 pkg/liquidglass_ui_cli/integration/verify.py OUT (creates new temp apps).
Requires the repo Flutter/Dart SDK and Pillow for the contact sheet.
"""
import argparse, hashlib, json, os, subprocess, tempfile
from pathlib import Path

HERE=Path(__file__).resolve().parent
CLI=HERE.parent; CORE=CLI.parent/'liquidglass_ui'
def cmd(args,cwd):
    print('+',' '.join(map(str,args)),flush=True);subprocess.run(list(map(str,args)),cwd=cwd,check=True)
def digest(f): return hashlib.sha256(f.read_bytes()).hexdigest()

def build(out):
    from PIL import Image,ImageDraw,ImageFont
    tmp=Path(tempfile.mkdtemp(prefix='liquid-install-proof-'))
    print('Fixture workspace:',tmp,flush=True); out.mkdir(parents=True,exist_ok=True)
    executable=tmp/('liquid.exe' if os.name=='nt' else 'liquid')
    cmd(['dart','compile','exe','bin/liquid.dart','-o',executable],CLI)
    manifest={}
    for mode in ('package','source'):
        app=tmp/mode; app.mkdir(); (app/'lib').mkdir(); (app/'test').mkdir()
        spec='name: witness_app\npublish_to: none\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\n'
        if mode=='package': spec+='  liquidglass_ui:\n    path: '+json.dumps(str(CORE))+'\n'
        spec+='dev_dependencies:\n  flutter_test:\n    sdk: flutter\n'
        (app/'pubspec.yaml').write_text(spec)
        if mode=='source':
            cmd([executable,'add','button','date-reel'],app)
            cmd([executable,'add','button','date-reel'],app)
            lock=json.loads((app/'.liquid/registry.lock.json').read_text())
            manifest['installed_files']=len(lock['files'])
            importroot='package:witness_app/ui/liquid/'
        else: importroot='package:liquidglass_ui/src/'
        cmd(['flutter','pub','get','--offline'],app)
        if mode=='source':
            config=json.loads((app/'.dart_tool/package_config.json').read_text())
            names={p['name'] for p in config['packages']}
            assert not {'liquidglass_ui','liquidglass_ui_cli','material_ui','cupertino_ui','shiki_flutter'} & names, names
        fixture=(HERE/'witness.dart.in').read_text().replace('SOURCE_PREFIX/',importroot).replace('FOUNDATION_PREFIX/',('package:witness_app/src/liquid/' if mode=='source' else importroot)+'foundation/')
        (app/'lib/main.dart').write_text(fixture)
        assets=sorted(f.name for f in (CORE/'shaders').glob('*.frag') if not f.name.startswith('page_'))
        if mode=='source': assert sorted(f.name for f in (app/'shaders/liquid').glob('*.frag'))==assets
        prefix='packages/liquidglass_ui/shaders/' if mode=='package' else 'shaders/liquid/'
        font=str(CORE/'example/assets/fonts/Geist.ttf')
        test=(HERE/'capture.dart.in').read_text().replace('SHADER_LIST',json.dumps([prefix+n for n in assets])).replace('FONT_PATH',json.dumps(font)).replace('OUTPUT_ROOT',json.dumps(str(out))).replace('MODE_LABEL',json.dumps(mode))
        (app/'test/capture_test.dart').write_text(test)
        cmd(['flutter','analyze','--no-pub'],app)
        cmd(['flutter','test','--no-pub','--reporter','expanded','test/capture_test.dart'],app)
        manifest['programs_each']=len(assets)
    for phase in ('rest','press'):
        a=Image.open(out/f'package-{phase}.png').convert('RGBA')
        b=Image.open(out/f'source-{phase}.png').convert('RGBA')
        assert a.size==b.size
        mismatch=sum(x!=y for x,y in zip(a.getdata(),b.getdata()))
        manifest[phase]={'pixels':a.width*a.height,'different':mismatch,'reference_sha256':digest(out/f'package-{phase}.png'),'installed_sha256':digest(out/f'source-{phase}.png')}
    a=Image.open(out/'source-rest.png').convert('RGB'); b=Image.open(out/'source-press.png').convert('RGB')
    manifest['changed_by_press']=sum(x!=y for x,y in zip(a.getdata(),b.getdata()))
    assert manifest['changed_by_press']>0, 'Press witness must actually change rendered pixels'
    (out/'metrics.json').write_text(json.dumps(manifest,indent=2)+'\n')
    width,height=a.size; margin=22
    board=Image.new('RGB',(2*width+3*margin,2*height+178),(17,24,38))
    d=ImageDraw.Draw(board)
    try:
        font=ImageFont.truetype(str(CORE/'example/assets/fonts/Geist.ttf'),23)
        small=ImageFont.truetype(str(CORE/'example/assets/fonts/Geist.ttf'),16)
    except OSError: font=small=None
    d.text((margin,12),'Liquid Glass  /  Source install proof',fill='white',font=font)
    for i,kind in enumerate(['package','source']):
        x=margin+i*(width+margin)
        d.text((x,56),'Package import' if i==0 else 'Editable files installed with liquid add',fill='#93ebd2',font=small)
        for j,ph in enumerate(['rest','press']):
            y=90+j*(height+32)
            image=Image.open(out/(kind+'-'+ph+'.png')).convert('RGB')
            board.paste(image,(x,y))
            d.text((x,y+height+3),('Rest' if j==0 else 'Held press, 96 ms'),fill='#bbc9d7',font=small)
    board.save(out/'cli-source-parity.png',optimize=True)
    print(json.dumps(manifest,indent=2),flush=True)
    assert all(manifest[ph]['different']==0 for ph in ('rest','press')), 'Visual difference; see captures'
    return tmp
if __name__=='__main__':
    p=argparse.ArgumentParser(); p.add_argument('output',type=Path); build(p.parse_args().output.resolve())
