"""Stage exact current Flutter docs sources on a separate volume.

No dependency resolution, compilation or deletion. The caller owns the
exclusive build slot, then runs offline lock-enforced pub resolution and the
release build inside the copied example directory. Preserve all old builds.
"""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
PACKAGE=ROOT/'pkg/liquidglass_ui'
PIN='54339a38f2c8df4fd52243ece1e813cc4eeeaa86'


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def reviewed_members(root, relative, files, directories, selected):
    """Bind the exact staged allowlist to a reviewed commit, not ignored files."""
    sys.path.insert(0, str(ROOT/'tool'))
    from audit_release_inputs import tracked_objects, checkout_matches_blob, read_payload
    head=subprocess.check_output(['git','-C',str(root),'rev-parse','HEAD'],text=True).strip()
    objects=tracked_objects(root,head,relative)
    expected={name for name in objects if name in files or any(
        name.startswith(directory+'/') for directory in directories)}
    if expected != set(selected):
        raise ValueError(f'Reviewed membership differs: missing={sorted(expected-set(selected))}, unreviewed={sorted(set(selected)-expected)}')
    package=root/relative
    for name in sorted(expected):
        data=read_payload(package,name)
        if hashlib.sha256(data).hexdigest()!=selected[name] or not checkout_matches_blob(name,data,objects[name]):
            raise ValueError(f'Reviewed source bytes differ: {name}')
    if subprocess.check_output(['git','-C',str(root),'rev-parse','HEAD'],text=True).strip()!=head:
        raise ValueError('Reviewed commit changed during verification')
    return head, {name:objects[name] for name in sorted(expected)}


def stage(out, validation=False, from_identity=None, require_reviewed_head=False):
    if out.drive.upper()!='D:':
        raise ValueError('Stage on D: to avoid filling the native build volume')
    if shutil.disk_usage(out.anchor).free<10*1024**3:
        raise ValueError('Require 10 GiB free on staging volume')
    if from_identity:
        if require_reviewed_head:
            raise ValueError('Reviewed checkout mode is separate from frozen identity copy')
        # Copy only the explicitly frozen authored members, never generated
        # dependency/build state or live successor edits.
        origin = json.loads(from_identity.read_text(encoding='utf-8-sig'))
        source = Path(origin['staged']).resolve()
        before = origin['files']
        canonical = hashlib.sha256(json.dumps(before,sort_keys=True,separators=(',',':')).encode()).hexdigest()
        if (source != from_identity.parent/'liquidglass_ui' or source.drive.upper()!='D:' or
                origin['pin']!=PIN or
                origin['includesValidation'] is not True or not validation or
                len(before)!=origin['sourceCount'] or canonical!=origin['sourceDigest'] or
                out.is_relative_to(source) or source.is_relative_to(out)):
            raise ValueError('Invalid frozen source staging identity')
        for name, expected in before.items():
            if (not name or '\\' in name or ':' in name or name.startswith('/') or
                    any(part in ('', '.', '..') for part in name.split('/'))):
                raise ValueError(f'Unsafe frozen source member: {name}')
            p=source/name
            if (not p.is_file() or p.is_symlink() or not p.resolve().is_relative_to(source)
                    or sha(p)!=expected):
                raise ValueError(f'Frozen authored member changed: {name}')
        out.mkdir(parents=True,exist_ok=False)
        package=out/'liquidglass_ui'
        for name,expected in before.items():
            dest=package/name
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(source/name,dest)
            if sha(dest)!=expected or sha(source/name)!=expected:
                raise ValueError(f'Frozen source changed during copy: {name}')
        report=dict(origin,source=str(source),staged=str(package),
                    copiedFromIdentity=str(from_identity),copiedFromIdentitySha256=sha(from_identity))
        (out/'source-identity.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
        print(json.dumps({k:v for k,v in report.items() if k!='files'},indent=2))
        return
    # Explicit allowlist: never copy old build products, caches, profiles,
    # unrelated repository data or credentials into the staged source.
    directories=['lib','shaders','example/lib','example/assets','example/shaders','example/web']
    files=['pubspec.yaml','pubspec.lock','analysis_options.yaml','.metadata','LICENSE','README.md','CHANGELOG.md',
           'example/pubspec.yaml','example/pubspec.lock','example/analysis_options.yaml','example/.metadata','example/README.md']
    # New source snapshots include package and bundled example notices. Older
    # frozen snapshots predate these files and remain immutable.
    files.extend(f for f in ['NOTICE.md','example/NOTICE.md'] if (PACKAGE/f).is_file())
    if validation:
        # Retain actual fixture sources and the authored Windows runner,
        # not Flutter's generated plugin registrants or ephemeral SDK links.
        directories.extend(['test','example/test','example/integration_test','example/windows/runner','example/tool'])
        files.extend(['example/windows/CMakeLists.txt','example/windows/flutter/CMakeLists.txt'])
    paths=[PACKAGE/f for f in files]
    for directory in directories:
        paths.extend(p for p in (PACKAGE/directory).rglob('*') if p.is_file())
    if any(not p.is_file() or p.is_symlink() for p in paths):
        raise ValueError('Missing or symlinked input')
    before={p.relative_to(PACKAGE).as_posix():sha(p) for p in sorted(paths)}
    pin=subprocess.check_output(['git','-C',str(ROOT/'.research/original'),'rev-parse','HEAD'],text=True).strip()
    if pin!=PIN:
        raise ValueError('Upstream pin changed')
    reviewed=reviewed_members(ROOT,'pkg/liquidglass_ui',files,directories,before) if require_reviewed_head else None
    out.mkdir(parents=True,exist_ok=False)
    package=out/'liquidglass_ui'
    for name,expected in before.items():
        p=PACKAGE/name
        dest=package/name
        dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(p,dest)
        if sha(dest)!=expected or sha(p)!=expected:
            raise ValueError(f'Source changed during stage: {name}')
    report=dict(source=str(PACKAGE),staged=str(package),
        mainHead=subprocess.check_output(['git','-C',str(ROOT),'rev-parse','HEAD'],text=True).strip(),
        pin=pin,
        dirtyTree=True,includesValidation=validation,files=before,sourceCount=len(before),
        sourceDigest=hashlib.sha256(json.dumps(before,sort_keys=True,separators=(',',':')).encode()).hexdigest(),
        originalExampleLock=before['example/pubspec.lock'],
        limitation='Exact copied source bytes only. Dependency resolution/build/runtime verification remain separate.')
    if reviewed:
        if reviewed_members(ROOT,'pkg/liquidglass_ui',files,directories,before)!=reviewed or report['mainHead']!=reviewed[0]:
            raise ValueError('Reviewed commit or source changed during staging')
        if any(sha(package/name)!=digest for name,digest in before.items()):
            raise ValueError('Staged reviewed bytes changed')
        report.update(reviewedHead=reviewed[0],reviewedGitBlobs=reviewed[1],
                      reviewedSourceMembership=True,
                      limitation='Exact committed allowlist and copied checkout bytes (Git-verified text line-ending conversion only). Unrelated working-tree state is not certified. Dependency resolution/build/runtime verification remain separate.')
    (out/'source-identity.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k!='files'},indent=2))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--validation',action='store_true',help='Also stage tests and authored Windows runner')
    parser.add_argument('--from-identity',type=Path,help='Copy exact authored members from an existing immutable validation snapshot')
    parser.add_argument('--require-reviewed-head',action='store_true',help='Require staged allowlist and bytes to match the actual committed Git tree')
    args=parser.parse_args()
    stage(args.out.resolve(),args.validation,args.from_identity.resolve() if args.from_identity else None,args.require_reviewed_head)
