"""Build an offline, AOT-safe Dart registry from the reviewed source (no template copies)."""
import argparse, base64, hashlib, json, posixpath, re, sys, textwrap, zlib
from pathlib import Path

CLI = Path(__file__).resolve().parents[1]
CORE = CLI.parent / 'liquidglass_ui'
SRC = (CORE / 'lib/src').resolve()
TARGET = CLI / 'lib/src/registry.g.dart'
# Public Gallery ids; entries are actual canonical libraries, not wrappers
# depending on package:liquidglass_ui. A part belongs to its declaring library.
def controls(*names): return tuple('controls/liquid_'+name+'.dart' for name in names)
def foundation(*names): return tuple('foundation/liquid_'+name+'.dart' for name in names)
ROOTS = {
    'button': controls('button'),
    'date-reel': controls('date_reel'),
    'action-button': controls('action_button'),
    'tabs': controls('sliding_segmented_control', 'lens'),
    'badge': controls('badge'),
    'slide-to-confirm': controls('slide_to_confirm'),
    'card': foundation('card'),
    'slider': controls('slider'),
    'switch': controls('switch'),
    'checkbox': controls('checkbox'),
    'select': controls('dropdown_menu'),
    'button-group': controls('button_group'),
    'dropdown-menu': controls('popup_menu_button'),
    'menu': controls('menu_anchor','optical_submenu'),
    'popover': controls('menu_anchor'),
    'search': controls('search_bar'),
    'input': controls('editable_text', 'text_field', 'input_feedback', 'selection'),
    'dialog': controls('dialog'),
    'accordion': controls('expansion_tile'),
    'toast': controls('toast','snack_bar'),
    'sweep': foundation('page_optics_host','sweep_transition'),
    'range-slider': controls('range_slider'),
    # Other independently useful controls used in compound Gallery recipes.
    'app-bar': controls('app_bar'),
    'group': foundation('group'),
    'progress': controls('progress_indicator'),
    'action-target': controls('action_target'),
    'tooltip': controls('control_action'),
    'glyph': controls('glyph'),
}
# Preserve installed paths from the two-item pilot, including paths of its
# shared dependencies, so adding other controls cannot split Dart type identity.
PILOT_ENTRIES = {'controls/liquid_button.dart', 'controls/liquid_date_reel.dart'}
# Public import is stable even when a component is internally organized as part files.
def barrel(slug): return 'lib/ui/liquid/'+slug.replace('-', '_')+'.dart'
DIRECTIVE = re.compile(r"^\s*(import|export|part of|part)\s+['\"]([^'\"]+)['\"]", re.M)
PREFIX = "packages/liquidglass_ui/shaders/"

def dart_target(rel):
    # The editable public component lives at the import that the CLI prints.
    # Package-private helpers stay under lib/src (required by Dart @internal).
    prefix = 'lib/ui/liquid/' if rel in PILOT_ENTRIES else 'lib/src/liquid/'
    return prefix + rel

def make_registry():
    # All the current common shader variants are chosen dynamically. Explicit
    # families, not guessing literals like surface_${mode.name}_${frost}.frag.
    shader_groups = {
        'liquid_shader_programs.dart': lambda n: n.startswith('surface'),
        'liquid_auto_merge.dart': lambda n: n.startswith('cohesion_edge_'),
        'liquid_cohesion_surface.dart': lambda n: n.startswith('cohesion_edge_'),
        'liquid_merged_surface.dart': lambda n: n == 'merged_edge.frag',
        'liquid_sweep_prefilter.dart': lambda n: n == 'page_sweep_prepare.frag',
        'liquid_sweep_surface.dart': lambda n: n == 'page_sweep.frag',
        'liquid_gather_surface.dart': lambda n: n == 'page_gather.frag',
        'liquid_button_shadow.dart': lambda n: n == 'button_shadow.frag',
    }
    spec=(CORE/'pubspec.yaml').read_text()
    declared = set(re.findall(r'^    - shaders/([^\s]+\.frag)\s*$', spec, re.M))
    if not declared: raise ValueError('No canonical shader declarations')
    payload={}; items={}
    # Only re-export the subset of the real public API present in this closure.
    # Preserve 'show' filters on canonical exports (do not leak internal APIs).
    exports = re.findall(r"^export 'src/([^']+)'([^;]*);", (CORE/'lib/widgets.dart').read_text(), re.M)
    exports.append(('controls/liquid_optical_submenu.dart', ' show LiquidOpticalSubmenu'))
    for slug, roots in ROOTS.items():
        pending=[SRC/r for r in roots]; seen=set(); paths=set(); pub={}; shaders=set()
        while pending:
            f=pending.pop().resolve()
            if f in seen: continue
            if not f.is_relative_to(SRC): raise ValueError(f'Escaping source: {f}')
            seen.add(f); source=f.read_text()
            if re.search(r"^(?:import|export)\s+[^;]+?\bif\s*\(", source, re.M):
                raise ValueError(f'New conditional directive in {f}; declare all branches before shipping')
            for kind, uri in DIRECTIVE.findall(source):
                if uri.startswith('dart:') or uri.startswith('package:flutter/'): continue
                if uri.startswith('package:intl/'):
                    pub['intl']=re.search(r'^  intl: (\S+)', spec, re.M).group(1)
                elif ':' in uri: raise ValueError(f'Unmodeled URI: {f}: {uri}')
                else: pending.append(f.parent/uri)
            if PREFIX in source:
                if f.name not in shader_groups: raise ValueError(f'Unmodeled asset family: {f}')
                family={n for n in declared if shader_groups[f.name](n)}
                if not family: raise ValueError(f'Unresolved shader family: {f}')
                shaders.update(family)
            dest=dart_target(f.relative_to(SRC).as_posix())
            def rebase(match):
                uri=match.group(2)
                if ':' in uri: return match.group()
                dep=(f.parent/uri).resolve().relative_to(SRC).as_posix()
                path=posixpath.relpath(dart_target(dep),posixpath.dirname(dest))
                return match.group()[:match.start(2)-match.start()]+path+match.group()[match.end(2)-match.start():]
            payload[dest]=DIRECTIVE.sub(rebase,source).replace(PREFIX,'shaders/liquid/')
            paths.add(dest)
        # The featured Card example renders localized dates using intl, even
        # though the underlying visual primitive itself is language-agnostic.
        if slug=='card':
            pub['intl']=re.search(r'^  intl: (\S+)', spec, re.M).group(1)
        for n in shaders:
            dest='shaders/liquid/'+n
            payload[dest]=(CORE/'shaders'/n).read_text()
            paths.add(dest)
        for name in ('NOTICE.md', 'LICENSE', 'Credits.md'):
            target='lib/ui/liquid/'+name
            payload[target]=(CORE/name).read_text(); paths.add(target)
        export_lines=[]
        for rel, suffix in exports:
            if SRC/rel not in seen: continue
            target=posixpath.relpath(dart_target(rel), 'lib/ui/liquid')
            export_lines.append(f"export '{target}'{suffix};")
        entry=barrel(slug)
        payload[entry]='// Editable local API for the '+slug+' component.\n'+'\n'.join(export_lines)+'\n'
        paths.add(entry)
        items[slug]={'entry':entry, 'files': sorted(paths), 'pub':pub,
                     'shaders':sorted('shaders/liquid/'+n for n in shaders)}
    manifest=json.loads((CORE.parents[1]/'reference/upstream_manifest.json').read_text())
    return {'schema':1,'reference':manifest['sources'][0]['commit'],
            'items':items,'payload':payload}

def encode(registry):
    data=json.dumps(registry,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()
    packed=base64.b64encode(zlib.compress(data,9)).decode()
    return '// Generated from pkg/liquidglass_ui by tool/build_registry.py. Do not edit.\n' + \
        "const registryRevision =\n    '"+hashlib.sha256(data).hexdigest()+"';\n" + \
        'const registryArchive =\n'+ '\n'.join("    '"+l+"'" for l in textwrap.wrap(packed,100)) + ';\n'

if __name__=='__main__':
    p=argparse.ArgumentParser(); p.add_argument('--check',action='store_true'); args=p.parse_args()
    built=encode(make_registry())
    if args.check:
        if not TARGET.exists() or TARGET.read_text()!=built: sys.exit('Registry is stale; regenerate it.')
    else:
        TARGET.parent.mkdir(parents=True,exist_ok=True); TARGET.write_text(built)
