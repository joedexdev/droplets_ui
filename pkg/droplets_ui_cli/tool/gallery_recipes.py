"""Resolve exact source-mode commands for the current Gallery's Dart examples.
The independent integration/catalog_verify.py compiles the result with Flutter.
"""
from __future__ import annotations
import functools, json, re, sys
from pathlib import Path
from build_registry import CLI, CORE, SRC, ROOTS, DIRECTIVE, barrel, make_registry
GALLERY = CORE/'example'
DEST = CLI/'gallery_commands.json'
SYMBOL = re.compile(r'\b(?:Droplet[A-Z]\w*|Page(?:Point|Rect|Gather\w*|Optical\w*|Sweep\w*|Wave\w*)|showDroplet\w*)\b')
def cleaned(s):
    return re.sub(r'^\s*//[^\n]*|/\*.*?\*/','',s,flags=re.M|re.S)
@functools.lru_cache(None)
def api(path:Path):
    src=cleaned(path.read_text())
    names=set(re.findall(r'^(?:(?:abstract |final |base |sealed |interface )*(?:class|typedef|enum|mixin|extension(?: type)?)\s+(\w+)|[\w<>?, ]+\s+(showDroplet\w+)\s*[(<])',src,re.M))
    result={a or b for a,b in names}
    for verb,uri,tail in re.findall(r"^\s*(export|part)\s+['\"]([^'\"]+)['\"]([^;]*);",src,re.M):
        if ':' in uri: continue
        vals=api((path.parent/uri).resolve())
        if 'show' in tail: vals=vals & set(re.findall(r'\w+',tail.split('show')[-1]))
        result|=vals
    return result
def gallery_routes():
    raw=(GALLERY/'lib/component_catalog.dart').read_text().split('const _catalogEntries = [')[1].split('\n];')[0]
    parent=None; result=[]
    for m in re.finditer(r"^(  |      )_Entry\(\n(?:[^\n]+\n){4}\s*'([^']+)',\n\s*(\w+)\(\),\n(?:\s*sourcePath:\s*'([^']+)',\n)?",raw,re.M):
        indent,slug,widget,path=m.groups()
        title=m[0].split('\n')[1].strip()[1:-2]
        if indent=='  ':
            parent={'Floating Tab Bar':'tabs'}.get(title,title.lower().replace(' ','-'))
        owner='button-group' if title=='Menu · Button group' else parent
        result.append((owner,path or 'lib/catalog_demos/'+slug+'.dart',widget))
    assert len(result)>=92 and len({s for s,_,_ in result})==32, result
    return result
def demo_files(path):
    paths=set(); stack=[(GALLERY/path).resolve()]
    while stack:
        fp=stack.pop()
        if fp in paths: continue
        assert fp.is_relative_to((GALLERY/'lib').resolve()), fp
        paths.add(fp)
        for kind,uri in DIRECTIVE.findall(fp.read_text()):
            if ':' not in uri: stack.append((fp.parent/uri).resolve())
    return paths
def resolve():
    items=make_registry()['items']
    exports=re.findall(r"^export 'src/([^']+)'([^;]*);", (CORE/'lib/widgets.dart').read_text(),re.M)
    exports.append(('controls/droplet_optical_submenu.dart', ' show DropletOpticalSubmenu'))
    libraries={}
    for rel,tail in exports:
        classes=api((SRC/rel).resolve())
        if 'show' in tail: classes&=set(re.findall(r'\w+',tail.split('show')[-1]))
        libraries[rel]=libraries.get(rel,set())|classes
    universe=set().union(*libraries.values())
    # Every entry barrel re-exports the public canonical APIs in its own closure.
    from build_registry import dart_target
    ids={slug:set().union(*(libraries[r] for r in libraries if dart_target(r) in data['files'])) for slug,data in items.items()}
    out={}
    for slug,path,_ in gallery_routes():
        need=set().union(*(set(SYMBOL.findall(cleaned(p.read_text()))) for p in demo_files(path))) & universe
        left=need-ids[slug]; extras=[]
        while left:
            candidates=[s for s in ids if ids[s]&left and items[s]['type']!='block']
            if not candidates: raise ValueError(f'{path}: missing {left}')
            # Prefer owning library over incidentally available transitive APIs.
            def score(s):
                owns=set().union(*(libraries.get(r,set()) for r in ROOTS[s]))
                return (len(owns&left),len(ids[s]&left),-len(items[s]['files']))
            chosen=max(candidates,key=score);extras.append(chosen);left-=ids[chosen]
        # Prune redundant supplements after wider controls resolved other names.
        for candidate in extras[:]:
            remaining=[slug]+[s for s in extras if s!=candidate]
            if need<=set().union(*(ids[s] for s in remaining)): extras.remove(candidate)
        entry=[slug]+extras
        if path in out and out[path]!=entry: raise ValueError(f'ambiguous route: {path},{entry},{out[path]}')
        out[path]=entry
    return dict(sorted(out.items()))
if __name__=='__main__':
    data=json.dumps(resolve(),indent=2)+'\n'
    if '--check' in sys.argv:
        if not DEST.exists() or DEST.read_text()!=data: sys.exit('Gallery command manifest is stale')
    else: DEST.write_text(data)
