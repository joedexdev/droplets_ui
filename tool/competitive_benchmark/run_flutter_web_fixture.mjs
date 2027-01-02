// Independent B13/B01 browser release launcher. Transport only; no app state hooks.
import { createHash, randomBytes } from 'node:crypto';
import { spawn, spawnSync } from 'node:child_process';
import { createServer } from 'node:http';
import {
  appendFileSync, copyFileSync, createReadStream, existsSync, lstatSync,
  mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, renameSync, rmSync, statSync,
  statfsSync, writeFileSync,
} from 'node:fs';
import { dirname, extname, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { tmpdir } from 'node:os';
import { isDeepStrictEqual } from 'node:util';
import { inflateSync } from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
const pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const fragment = '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a';
const phases = [0, 17, 30, 90];
const fixtureIds = ['edge-isolated-1x','edge-isolated-2x','edge-default-1x',
  'edge-default-2x','edge-frost-tint','frost-isolated-1x','radial-card','bezel-spectral'];
const pngNames = new Set([
  ...phases.flatMap(p => ['source','layer','composite'].map(k => 'phase-'+p+'-'+k+'.png')),
  'counterfactual-refraction.png','counterfactual-zero-refraction.png',
]);
const outputs = new Set([...pngNames, 'report.json']);
const staticOutputs = new Set(['phase-0-source.png','phase-0-layer.png','phase-0-composite.png','report.json']);
const idleKeys = ['stagePaint','sourcePaint','layerPaint','artifactCapture','phaseStep',
  'explicitPaint','explicitBind','captureInvalidation','captureScheduled','captureAttempt',
  'captureStarted','capturePublished'];
const expectedOutputs = c => c.motion==='static'?staticOutputs:outputs;
const mime = {
  '.html':'text/html; charset=utf-8','.js':'application/javascript',
  '.mjs':'application/javascript','.wasm':'application/wasm','.json':'application/json',
  '.png':'image/png','.jpg':'image/jpeg','.jpeg':'image/jpeg','.webp':'image/webp',
  '.svg':'image/svg+xml','.css':'text/css','.woff':'font/woff','.woff2':'font/woff2',
  '.ttf':'font/ttf','.otf':'font/otf','.ico':'image/x-icon','.txt':'text/plain; charset=utf-8',
};
const sha = b => createHash('sha256').update(b).digest('hex');
const fileSha = p => sha(readFileSync(p));
const json = p => JSON.parse(readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const equal = (a,b) => isDeepStrictEqual(a,b);
const must = (x,why) => { if (!x) throw Error(why); };
const finite = x => typeof x==='number' && Number.isFinite(x);
const integer = x => Number.isSafeInteger(x);
const utc = () => new Date().toISOString();
const sleep = ms => new Promise(r=>setTimeout(r,ms));
function writeJson(p,data,flag='wx') {
  writeFileSync(p,JSON.stringify(data,null,2)+'\n',{flag});
}
function fileInfo(p) {return {bytes:statSync(p).size,sha256:fileSha(p)};}
function normalizeCase(p) {return process.platform==='win32'?p.toLowerCase():p;}
function noLink(p) {
  const abs=resolve(p);
  must(normalizeCase(realpathSync(abs))===normalizeCase(abs),'Reparse/symlink path: '+abs);
  must(!lstatSync(abs).isSymbolicLink(),'Symlink: '+abs);
  return abs;
}
function safeRelative(name) {
  return typeof name==='string' && name.length>0 && !name.includes('\\') &&
    !name.includes(':') && !name.includes('\0') &&
    name.split('/').every(s=>s!==''&&s!=='.'&&s!=='..');
}
function tree(base) {
  base=noLink(base);
  const entries={};
  function visit(dir) {
    for(const name of readdirSync(dir).sort()) {
      const file=noLink(join(dir,name)), s=lstatSync(file);
      if(s.isDirectory()) visit(file);
      else {
        must(s.isFile(),'Non-file build member: '+file);
        const key=relative(base,file).split(sep).join('/');
        must(safeRelative(key),'Unsafe build member: '+key);
        entries[key]=fileInfo(file);
      }
    }
  }
  visit(base);
  return entries;
}
function dependencyTree(base) {
  base=noLink(base);
  const entries={},excluded=new Set(['.dart_tool','.git','build','node_modules']);
  function visit(dir) {
    for(const name of readdirSync(dir).sort()) {
      const candidate=join(dir,name),before=lstatSync(candidate);
      if(before.isDirectory()&&excluded.has(name)) continue;
      const file=noLink(candidate),s=lstatSync(file);
      if(s.isDirectory()) visit(file);
      else {
        must(s.isFile(),'Non-file resolved package member: '+file);
        const key=relative(base,file).split(sep).join('/');
        must(safeRelative(key),'Unsafe resolved package member: '+key);
        entries[key]=fileInfo(file);
      }
    }
  }
  visit(base);
  return entries;
}
function canonicalDigest(files) {
  return sha(JSON.stringify(Object.fromEntries(Object.keys(files).sort().map(k=>[k,files[k]]))));
}
function validateSourceIdentity(identity) {
  must(identity.pin===pin && /^[0-9a-f]{40}$/.test(identity.mainHead),'Source identity pin/HEAD mismatch');
  must(identity.files && integer(identity.sourceCount) &&
    Object.keys(identity.files).length===identity.sourceCount &&
    canonicalDigest(identity.files)===identity.sourceDigest,'Source digest/inventory mismatch');
  const staged=noLink(identity.staged);
  for(const name of [
    'example/lib/competitive_fixture_benchmark.dart','example/lib/fixture_transport.dart',
    'example/lib/fixture_transport_native.dart','example/lib/fixture_transport_web.dart',
    'example/pubspec.yaml','example/pubspec.lock','pubspec.yaml','pubspec.lock',
    'lib/src/foundation/liquid_surface.dart','lib/src/foundation/liquid_diagnostics.dart',
  ]) must(Object.hasOwn(identity.files,name),'Required staged source missing: '+name);
  for(const [name,digest] of Object.entries(identity.files)) {
    must(safeRelative(name)&&/^[0-9a-f]{64}$/.test(digest),'Invalid source identity member');
    const p=noLink(join(staged,name));
    must(fileSha(p)===digest,'Staged source changed: '+name);
  }
  must(identity.originalExampleLock===identity.files['example/pubspec.lock'],'Lock identity mismatch');
  // Detect additions in the authored directory allowlist, not generated build
  // products, SDK links or .dart_tool. Existing stage is never mutated.
  const dirs=['lib','shaders','example/lib','example/assets','example/shaders','example/web'];
  if(identity.includesValidation) dirs.push('example/tool');
  if(identity.includesValidation) dirs.push('test','example/test','example/integration_test','example/windows/runner');
  for(const dir of dirs) {
    if(!existsSync(join(staged,dir))) continue;
    for(const name of Object.keys(tree(join(staged,dir)))) {
      must(Object.hasOwn(identity.files,dir+'/'+name),'Unexpected staged source member: '+dir+'/'+name);
    }
  }
  return staged;
}
function validateDependencyManifest(c,identity,staged) {
  const manifestPath=noLink(c.dependencyManifest),dependency=json(manifestPath);
  must(dependency.schema===1&&dependency.pin===pin&&dependency.sourceDigest===identity.sourceDigest&&
    normalizeCase(resolve(dependency.staged))===normalizeCase(staged),
    'Resolved dependency manifest source identity mismatch');
  const example=join(staged,'example');
  const packageConfig=noLink(dependency.packageConfigPath);
  const pubspec=noLink(dependency.pubspecPath),lock=noLink(dependency.lockPath);
  must(normalizeCase(packageConfig)===normalizeCase(join(example,'.dart_tool','package_config.json'))&&
    normalizeCase(pubspec)===normalizeCase(join(example,'pubspec.yaml'))&&
    normalizeCase(lock)===normalizeCase(join(example,'pubspec.lock')),
    'Resolved dependency manifest paths do not match the staged example');
  must(fileSha(packageConfig)===dependency.packageConfigSha256&&
    fileSha(pubspec)===dependency.pubspecSha256&&fileSha(lock)===dependency.lockSha256&&
    dependency.pubspecSha256===identity.files['example/pubspec.yaml']&&
    dependency.lockSha256===identity.files['example/pubspec.lock'],
    'package_config/pubspec/lock bytes differ from the recorded frozen inputs');
  const config=json(packageConfig);
  must(config.configVersion===dependency.packageConfigVersion&&Array.isArray(config.packages)&&
    Array.isArray(dependency.packages)&&dependency.packages.length===config.packages.length&&
    dependency.packageCount===config.packages.length,
    'Resolved dependency package inventory differs from package_config.json');
  const configured=new Map(config.packages.map(p=>[p.name,p]));
  must(configured.size===config.packages.length,'Duplicate package_config package name');
  const inputFiles={
    [manifestPath]:fileInfo(manifestPath),[packageConfig]:fileInfo(packageConfig),
    [pubspec]:fileInfo(pubspec),[lock]:fileInfo(lock),
  };
  const canonical=[];
  let totalBytes=0,totalFiles=0;
  let previousPackage='';
  for(const pkg of dependency.packages) {
    must(typeof pkg.name==='string'&&pkg.name>previousPackage,'Resolved packages are not uniquely sorted');
    previousPackage=pkg.name;
    const declared=configured.get(pkg.name);
    must(declared&&(pkg.packageUri??null)===(declared.packageUri??null)&&
      (pkg.languageVersion??null)===(declared.languageVersion??null),
      'Resolved package metadata differs from package_config: '+pkg.name);
    const base=pathToFileURL(dirname(packageConfig)+sep);
    const url=new URL(declared.rootUri,base);
    must(url.protocol==='file:'&&(!url.hostname||url.hostname==='localhost')&&!url.search&&!url.hash,
      'Non-local or noncanonical dependency root URI: '+declared.rootUri);
    const expectedRoot=noLink(fileURLToPath(url));
    const root=noLink(pkg.rootPath);
    must(normalizeCase(root)===normalizeCase(expectedRoot),'Resolved package root differs from package_config: '+pkg.name);
    must(Array.isArray(pkg.files)&&pkg.fileCount===pkg.files.length,'Invalid resolved package file inventory: '+pkg.name);
    const actualTree=dependencyTree(root);
    const expectedTree=Object.fromEntries(pkg.files.map(row=>[row.relativePath,
      {bytes:row.bytes,sha256:row.sha256}]));
    must(equal(actualTree,expectedTree),'Resolved package tree has changed or unmanifested files: '+pkg.name);
    let previousPath='';
    const packageCanonical=[];
    for(const row of pkg.files) {
      must(safeRelative(row.relativePath)&&row.relativePath>previousPath&&integer(row.bytes)&&
        /^[0-9a-f]{64}$/.test(row.sha256),'Invalid/unsorted resolved package file: '+pkg.name);
      previousPath=row.relativePath;
      const expected=noLink(resolve(root,...row.relativePath.split('/')));
      must(normalizeCase(expected).startsWith(normalizeCase(root+sep)),
        'Resolved package file escapes its package root: '+row.path);
      must(normalizeCase(resolve(row.path))===normalizeCase(expected),
        'Resolved package file path differs from package root: '+row.path);
      const info=actualTree[row.relativePath];
      must(info.bytes===row.bytes&&info.sha256===row.sha256,
        'Resolved dependency bytes changed: '+pkg.name+'/'+row.relativePath);
      inputFiles[expected]=info;
      packageCanonical.push(row.relativePath+'\t'+row.bytes+'\t'+row.sha256);
      canonical.push(pkg.name+'\t'+row.relativePath+'\t'+row.bytes+'\t'+row.sha256);
      totalBytes+=row.bytes;totalFiles++;
    }
    must(sha(Buffer.from(packageCanonical.join('\n'),'utf8'))===pkg.sha256&&
      pkg.bytes===pkg.files.reduce((sum,row)=>sum+row.bytes,0),
      'Resolved package digest/size mismatch: '+pkg.name);
  }
  must(totalFiles===dependency.fileCount&&totalBytes===dependency.bytes&&
    sha(Buffer.from(canonical.join('\n'),'utf8'))===dependency.resolvedPackagesSha256,
    'Resolved dependency closure digest/count mismatch');
  return {path:manifestPath,manifest:dependency,inputs:inputFiles,
    summary:{packageCount:dependency.packageCount,fileCount:totalFiles,bytes:totalBytes,
      resolvedPackagesSha256:dependency.resolvedPackagesSha256,
      packageConfigSha256:dependency.packageConfigSha256}};
}
function parseArgs(args) {
  const opts={}, flags=new Set();
  const keys=new Set(['build','source-identity','build-tree','flutter-version','dependency-manifest','browser',
    'out','arm','fixture','freshness','motion','seconds','warmup','timeout','angle']);
  for(let i=0;i<args.length;i++) {
    const a=args[i];
    must(a.startsWith('--'),'Expected --key value: '+a);
    const k=a.slice(2);
    if(['hardware','software','check','self-check','help'].includes(k)) {
      must(!flags.has(k),'Duplicate '+a);flags.add(k);continue;
    }
    must(keys.has(k)&&!Object.hasOwn(opts,k)&&i+1<args.length&&!args[i+1].startsWith('--'),
      'Unknown/duplicate/missing option: '+a);
    opts[k]=args[++i];
  }
  if(flags.has('help')||flags.has('self-check')) return {flags};
  for(const k of ['build','source-identity','build-tree','flutter-version','dependency-manifest','browser','out','arm']) {
    must(opts[k],'Required --'+k);
  }
  const seconds=Number(opts.seconds??30),warmup=Number(opts.warmup??5);
  const timeout=Number(opts.timeout??seconds+warmup+180);
  const fixture=opts.fixture??'edge-isolated-1x',freshness=opts.freshness??'retained';
  const motion=opts.motion??'animated';
  const angle=opts.angle??'default';
  must(flags.has('hardware')!==flags.has('software'),'Choose --hardware or --software');
  must(['optical','fallback'].includes(opts.arm)&&fixtureIds.includes(fixture)&&
    ['retained','scroll'].includes(freshness),'Unsupported cross-arm/fixture/freshness');
  must(['static','animated'].includes(motion)&&
    (motion!=='static'||(opts.arm==='optical'&&freshness==='retained')),
    'Static B01 requires retained optical arm; B13 remains animated');
  must(integer(seconds)&&seconds>=30&&seconds<=120&&integer(warmup)&&warmup>=5&&warmup<=30&&
    integer(timeout)&&timeout>seconds+warmup+10&&timeout<=600,'Invalid durations');
  must(['default','d3d11','gl','vulkan'].includes(angle)&&
    (!flags.has('software')||angle==='default'),'Invalid ANGLE selection');
  return {flags,build:resolve(opts.build),identity:resolve(opts['source-identity']),
    buildTree:resolve(opts['build-tree']),flutterVersion:resolve(opts['flutter-version']),
    dependencyManifest:resolve(opts['dependency-manifest']),
    chrome:resolve(opts.browser),out:resolve(opts.out),arm:opts.arm,fixture,freshness,
    seconds,warmup,timeout,angle,motion,hardware:flags.has('hardware')};
}

// Decode non-interlaced 8-bit RGB/RGBA PNGs without third-party dependencies.
// Both the pinned reference and actual Flutter screenshots are full-color.
// Reject unsupported encodings instead of changing/resizing pixels.
function decodePng(b, expectedWidth, expectedHeight) {
  must(b.length>=33&&b.subarray(0,8).toString('hex')==='89504e470d0a1a0a','Invalid PNG signature');
  let offset=8, w,h,channels, ended=false, seenHeader=false;
  const parts=[];
  while(offset+12<=b.length) {
    const n=b.readUInt32BE(offset),type=b.toString('ascii',offset+4,offset+8);
    must(n<=b.length-offset-12,'Truncated PNG chunk');
    const data=b.subarray(offset+8,offset+8+n);offset+=12+n;
    if(type==='IHDR') {
      must(!seenHeader&&n===13,'Invalid PNG header');seenHeader=true;
      w=data.readUInt32BE(0);h=data.readUInt32BE(4);
      must(w===expectedWidth&&h===expectedHeight,'PNG physical dimensions mismatch');
      must(data[8]===8&&[2,6].includes(data[9])&&data[10]===0&&data[11]===0&&data[12]===0,
        'Unsupported PNG color/depth/interlace');
      channels=data[9]===6?4:3;
    } else if(type==='IDAT') {must(seenHeader,'PNG IDAT before IHDR');parts.push(data);}
    else if(type==='IEND') {must(n===0,'Invalid PNG IEND');ended=true;break;}
    else if(type==='tRNS') throw Error('Unexpected PNG transparent RGB key');
  }
  must(ended&&offset===b.length&&parts.length>0&&channels,'Incomplete PNG');
  const stride=w*channels, length=(stride+1)*h;
  const raw=inflateSync(Buffer.concat(parts),{maxOutputLength:length});
  must(raw.length===length,'Wrong PNG decoded length');
  const pixels=Buffer.alloc(stride*h);
  const paeth=(a,b,c)=>{
    const p=a+b-c,pa=Math.abs(p-a),pb=Math.abs(p-b),pc=Math.abs(p-c);
    return pa<=pb&&pa<=pc?a:pb<=pc?b:c;
  };
  for(let y=0;y<h;y++) {
    const filter=raw[y*(stride+1)];
    must(filter<=4,'Invalid PNG filter');
    for(let x=0;x<stride;x++) {
      const i=y*stride+x;
      const a=x>=channels?pixels[i-channels]:0,b=y?pixels[i-stride]:0,
        c=y&&x>=channels?pixels[i-stride-channels]:0;
      const prior=filter===0?0:filter===1?a:filter===2?b:filter===3?Math.floor((a+b)/2):paeth(a,b,c);
      pixels[i]=(raw[y*(stride+1)+x+1]+prior)&255;
    }
  }
  if(channels===4) return pixels;
  const rgba=Buffer.alloc(w*h*4,255);
  for(let i=0,j=0;i<pixels.length;i+=3,j+=4) pixels.copy(rgba,j,i,i+3);
  return rgba;
}
function wrapped(source,w,h,shift,dpr) {
  const out=Buffer.alloc(source.length),stride=w*4,cut=shift*dpr*4;
  for(let y=0;y<h;y++) {
    source.copy(out,y*stride,y*stride+cut,(y+1)*stride);
    source.copy(out,(y+1)*stride-cut,y*stride,y*stride+cut);
  }
  return out;
}
function distance(x,y,entry,phase) {
  const v=entry.layers[0].values,unit=v.uUnit/entry.dpr;
  const cx=v.uCenter[0]*unit+16*Math.sin(phase*Math.PI/60),cy=v.uCenter[1]*unit;
  const hw=v.uHalf[0]*unit,hh=v.uHalf[1]*unit;
  const dx=x-((cx-hw)+(cx+hw))/2,dy=y-((cy-hh)+(cy+hh))/2;
  const r=v.uCorners[dx<0?(dy<0?0:3):(dy<0?1:2)]*unit;
  const a=Math.abs(dx)-((cx+hw)-(cx-hw))/2+r,b=Math.abs(dy)-((cy+hh)-(cy-hh))/2+r;
  const ax=Math.max(a,0),ay=Math.max(b,0);
  return Math.sqrt(ax*ax+ay*ay)+Math.min(Math.max(a,b),0)-r;
}
function pngWitnesses(dir,entry,base,report) {
  const {width:w,height:h,dpr}=entry;
  const png=name=>decodePng(readFileSync(join(dir,name)),w,h);
  const rows=[];
  for(const pre of report.preflightPhases) {
    const p=pre.phase,src=png('phase-'+p+'-source.png');
    const comp=png('phase-'+p+'-composite.png'),layer=png('phase-'+p+'-layer.png');
    const shift=report.freshness==='scroll'?(p*2)%320:0;
    must(src.equals(wrapped(base,w,h,shift,dpr)),'Actual PNG source pixels differ at phase '+p);
    let changed=0,outside=0,outsideAlpha=0,insideAlpha=255,interior=0;
    for(let y=0;y<h;y++) for(let x=0;x<w;x++) {
      const d=distance((x+.5)/dpr,(y+.5)/dpr,entry,p),i=(y*w+x)*4;
      must(src[i+3]===255&&comp[i+3]===255,'Actual source/composite is not opaque');
      if(d<-2/dpr) {
        interior++;
        insideAlpha=Math.min(insideAlpha,layer[i+3]);
        for(let c=0;c<3;c++) if(Math.abs(src[i+c]-comp[i+c])>12) changed++;
      } else if(d>2/dpr) {
        outsideAlpha=Math.max(outsideAlpha,layer[i+3]);
        for(let c=0;c<3;c++) outside=Math.max(outside,Math.abs(src[i+c]-comp[i+c]));
      }
    }
    must(interior>0&&outside<=1&&outsideAlpha<=1&&
      (report.crossArm==='optical'?changed>100&&insideAlpha>=254:changed>0),
      'Actual PNG activity/alpha/exterior gate failed at phase '+p);
    // RGB of opaque source/composite and alpha are invariant between the
    // PNG and Flutter rawRGBA representation. Do not equate translucent RGB.
    must(changed===pre.changedInteriorChannels&&outside===pre.outsideMax&&
      outsideAlpha===pre.outsideLayerAlphaMax&&insideAlpha===pre.interiorLayerAlphaMin,
      'PNG witness differs from app report at phase '+p);
    rows.push({phase:p,sourceExact:true,changedInteriorChannels:changed,outsideMax:outside,
      outsideLayerAlphaMax:outsideAlpha,interiorLayerAlphaMin:insideAlpha});
  }
  if(report.motion==='static') return {phases:rows,counterfactualStraightPng:null};
  const refract=png('counterfactual-refraction.png'),zero=png('counterfactual-zero-refraction.png');
  let changed=0,maximum=0;
  for(let y=0;y<h;y++) for(let x=0;x<w;x++) {
    if(distance((x+.5)/dpr,(y+.5)/dpr,entry,17)>=-2/dpr) continue;
    const i=(y*w+x)*4;
    for(let c=0;c<3;c++) {
      // Raw Flutter RGBA uses premultiplied color; PNG is straight RGBA.
      // Compare actual PNG counterfactuals in straight space, independently.
      const delta=Math.abs(refract[i+c]-zero[i+c]);
      maximum=Math.max(maximum,delta);if(delta>3) changed++;
    }
  }
  must(report.crossArm==='optical'?changed>100&&maximum>10:maximum<=1,
    'Actual counterfactual PNG does not support declared arm');
  return {phases:rows,counterfactualStraightPng:{changedInteriorChannelsOver3:changed,
    maximumInteriorDelta:maximum,note:'Independent straight-alpha PNG test; not asserted equal to raw premultiplied Flutter layer RGB.'}};
}

function validateInputs(c) {
  const build=noLink(c.build), identity=json(noLink(c.identity)), staged=validateSourceIdentity(identity);
  const dependencies=validateDependencyManifest(c,identity,staged);
  const buildTree=json(noLink(c.buildTree)), files=tree(build);
  must(buildTree.sourceDigest===identity.sourceDigest&&equal(buildTree.files,files),
    'Build tree manifest or source digest mismatch');
  must(typeof buildTree.build==='string'&&normalizeCase(resolve(buildTree.build))===normalizeCase(build),
    'Build manifest refers to different path');
  for(const name of ['index.html','flutter_bootstrap.js','main.dart.js','assets/AssetManifest.bin']) {
    must(files[name]?.bytes>0,'Missing JS release asset: '+name);
  }
  must(!files['main.dart.wasm'],'Expected JS release, not Wasm app');
  const bootstrap=readFileSync(join(build,'flutter_bootstrap.js'),'utf8');
  const match=bootstrap.match(/_flutter\.buildConfig\s*=\s*(\{[^\r\n]+\})\s*;/);
  must(match,'Missing concrete Flutter build config');
  const flutterConfig=JSON.parse(match[1]);
  must(flutterConfig.useLocalCanvasKit===true&&flutterConfig.builds.some(b=>
    b.compileTarget==='dart2js'&&b.renderer==='canvaskit'&&b.mainJsPath==='main.dart.js'),
    'Require local CanvasKit dart2js build (no CDN)');
  const sdk=json(noLink(c.flutterVersion));
  must(sdk.engineRevision===flutterConfig.engineRevision&&sdk.frameworkRevision&&sdk.dartSdkVersion,
    'Flutter SDK version/engine mismatch');
  must(typeof sdk.flutterRoot==='string','Machine Flutter version must identify the SDK root');
  const sdkRoot=noLink(sdk.flutterRoot);
  const installedVersion=json(join(sdkRoot,'bin/cache/flutter.version.json'));
  for(const k of ['frameworkRevision','engineRevision','dartSdkVersion']) {
    must(installedVersion[k]===sdk[k],'Installed SDK metadata differs from recorded build: '+k);
  }
  const manifestPath=noLink(join(root,'reference/captures/manifest.json'));
  const manifestBytes=readFileSync(manifestPath),manifest=JSON.parse(manifestBytes.toString('utf8'));
  must(manifest.upstream.commit===pin&&manifest.upstream.fragmentSha256===fragment,'Reference pin mismatch');
  for(const [k,p] of [['driverSha256','tool/reference_capture/driver.js'],
    ['fixtureFileSha256','tool/reference_capture/fixtures.json']]) {
    must(fileSha(join(root,p))===manifest[k],'Pinned reference '+k+' mismatch');
  }
  const matches=manifest.captures.filter(e=>e.id===c.fixture);
  must(matches.length===1,'No unique selected fixture');
  const entry=matches[0];
  must(entry.phase===0&&[1,2].includes(entry.dpr)&&entry.width===320*entry.dpr&&
    entry.height===224*entry.dpr&&entry.layers.length===1,'Invalid pinned fixture dimensions');
  const sourceName=entry.source.file;
  must(safeRelative(sourceName)&&!sourceName.includes('/')&&/^[a-z0-9-]+-source\.png$/.test(sourceName),
    'Invalid pinned source filename');
  const sourcePath=noLink(join(dirname(manifestPath),sourceName)),sourceBytes=readFileSync(sourcePath);
  must(sourceBytes.length===entry.source.bytes&&sha(sourceBytes)===entry.source.sha256,'Pinned source bytes mismatch');
  const basePixels=decodePng(sourceBytes,entry.width,entry.height);
  for(let i=3;i<basePixels.length;i+=4) must(basePixels[i]===255,'Pinned source is not opaque');
  const inputs={
    [noLink(c.identity)]:fileInfo(c.identity),[noLink(c.buildTree)]:fileInfo(c.buildTree),
    [noLink(c.flutterVersion)]:fileInfo(c.flutterVersion),[manifestPath]:fileInfo(manifestPath),
    [sourcePath]:fileInfo(sourcePath),
    [noLink(join(root,'tool/reference_capture/driver.js'))]:fileInfo(join(root,'tool/reference_capture/driver.js')),
    [noLink(join(root,'tool/reference_capture/fixtures.json'))]:fileInfo(join(root,'tool/reference_capture/fixtures.json')),
    [noLink(fileURLToPath(import.meta.url))]:fileInfo(fileURLToPath(import.meta.url)),
    [noLink(process.execPath)]:fileInfo(process.execPath),[noLink(c.chrome)]:fileInfo(c.chrome),
  };
  Object.assign(inputs,dependencies.inputs);
  for(const name of ['bin/flutter.bat','bin/cache/dart-sdk/bin/dart.exe',
    'bin/cache/flutter_tools.snapshot','bin/cache/flutter.version.json']) {
    const path=noLink(join(sdkRoot,name));inputs[path]=fileInfo(path);
  }
  if(process.platform==='win32') {
    const path=noLink(join(process.env.SystemRoot,'System32','taskkill.exe'));inputs[path]=fileInfo(path);
  }
  return {build,identity,staged,buildTree,files,flutterConfig,sdk,manifest,manifestBytes,manifestPath,
    entry,sourceName,sourcePath,sourceBytes,basePixels,inputs,dependencies};
}

// This function is serialized into the document before app JS executes.
// It defines exactly the six requested transport bridges. No app state,
// rendering knobs, readiness flags or trusted-input simulation are injected.
function installTransport(origin, token, environment, inputPaths, outputNames, motion) {
  if(location.origin!==origin || window!==window.top) return;
  const inputs=new Set(inputPaths),outputs=new Set(outputNames);
  const headers={'X-Liquid-Fixture-Token':token};
  let measurement=null, measurementTransfer=null, frameId=0, ended=false, finished=false;
  async function send(path,body) {
    const r=await fetch(origin+path,{method:'POST',headers:{...headers,'Content-Type':'text/plain;charset=UTF-8'},
      body,cache:'no-store',credentials:'omit',redirect:'error'});
    if(!r.ok) throw Error('Fixture transfer rejected: '+path+' HTTP '+r.status);
    return true;
  }
  Object.defineProperties(window,{
    liquidFixtureRead:{value:async path=>{
      if(!inputs.has(path)) throw Error('Fixture input not allowlisted');
      const r=await fetch(origin+path,{headers,cache:'no-store',credentials:'omit',redirect:'error'});
      if(!r.ok) throw Error('Fixture input rejected');
      return await r.text();
    }},
    liquidFixtureWrite:{value:async(name,base64)=>{
      if(!outputs.has(name)||typeof base64!=='string'||finished) return false;
      return await send('/fixture-transfer/write/'+name,base64);
    }},
    liquidFixtureEnvironment:{value:()=>JSON.stringify({
      ...environment, browserUserAgent:navigator.userAgent, browserPlatform:navigator.platform,
      browserDpr:devicePixelRatio, browserViewport:[innerWidth,innerHeight],
      browserTimeOriginMs:performance.timeOrigin, browserVisibility:document.visibilityState,
    })},
    liquidFixtureMeasurementStart:{value:()=>{
      if(measurement||finished) throw Error('Duplicate measurement start');
      measurement={motion,requestedRaf:0,startMs:performance.now(),endMs:null,visibilityStart:document.visibilityState,
        startDpr:devicePixelRatio,startViewport:[innerWidth,innerHeight],samples:[]};
      if(motion==='static') return; // Timer boundaries only; never schedule rAF to observe idle.
      function sample(timestampMs) {
        if(ended) return;
        measurement.samples.push({timestampMs,observedMs:performance.now()});
        measurement.requestedRaf++;
        frameId=requestAnimationFrame(sample);
      }
      measurement.requestedRaf++;
      frameId=requestAnimationFrame(sample);
    }},
    liquidFixtureMeasurementEnd:{value:()=>{
      if(!measurement||ended) throw Error('Invalid measurement end');
      measurement.endMs=performance.now();ended=true;
      if(motion!=='static') cancelAnimationFrame(frameId);
      measurement.visibilityEnd=document.visibilityState;
      measurement.endDpr=devicePixelRatio;measurement.endViewport=[innerWidth,innerHeight];
      // Transfer after the measured Dart window; never write on every rAF.
      measurementTransfer=send('/fixture-transfer/measurement',JSON.stringify(measurement));
      // Prevent an unhandled rejection while Dart writes its final report.
      measurementTransfer.catch(()=>{});
    }},
    liquidFixtureFinish:{value:(code,message)=>{
      if(finished) return;
      finished=true;
      void (async()=>{
        let transportError=null;
        try {if(measurementTransfer) await measurementTransfer;}
        catch(e){transportError=String(e);}
        await send('/fixture-transfer/finish',JSON.stringify({code,message,transportError}));
      })().catch(e=>console.error('Fixture finish transfer failed',String(e)));
    }},
  });
}
function transportScript(origin,token,environment,inputPaths,motion='animated') {
  return '('+installTransport.toString()+')('+[origin,token,environment,inputPaths,[...expectedOutputs({motion})],motion]
    .map(x=>JSON.stringify(x)).join(',')+');';
}

function counter(report,name) {
  must(report?.enabled===true&&integer(report.counts?.[name])&&report.counts[name]>=0,
    'Missing real diagnostic counter: '+name);
  return report.counts[name];
}
function validateIdle(r,c) {
  const s=r.staticIdle;
  must(s?.phase===0&&s.zeroWorkPassed===true&&integer(s.warmupElapsedUs)&&
    s.warmupElapsedUs>=c.warmup*1e6&&s.measurementElapsedUs===r.elapsedUs,
    'Static phase/duration/zero-work witness mismatch');
  for(const k of ['preflightWork','warmupDeltas','measurementDeltas']) {
    const w=s[k];
    must(w&&equal(Object.keys(w).sort(),idleKeys.slice().sort())&&
      idleKeys.every(n=>integer(w[n])&&w[n]>=0&&(k==='preflightWork'||w[n]===0)),
      'Missing or nonzero static work: '+k);
  }
  const p=s.preflightWork;
  must(p.artifactCapture===3&&p.phaseStep===0&&p.explicitPaint>0&&p.layerPaint>0&&
    p.stagePaint>0&&p.sourcePaint>0,'Static preflight lacks actual phase-zero paint/capture evidence');
  for(const k of idleKeys.slice(5)) must(counter(r.measurementDiagnostics,k)===0,
    'Static diagnostic counter nonzero: '+k);
  must(s.measurementFrameTimingRows===r.frameTimingWindowRows?.length&&
    !Object.hasOwn(r,'counterfactual')&&!Object.hasOwn(r,'preflightDiagnostics'),
    'Static frame window or phase inventory mismatch');
  return p.explicitPaint;
}
function validateReport(r,c,input,environment) {
  const e=input.entry;
  const idle=c.motion==='static';
  must(r.status==='completed'&&r.schema===1&&r.web===true&&r.release===true&&r.profile===false&&
    r.diagnosticsEnabled===true&&r.rankingAllowed===false,'Not a completed instrumented JS release');
  must(r.fixture===c.fixture&&equal(r.fixtureEntry,e)&&equal(r.upstream,input.manifest.upstream)&&
    r.crossArm===c.arm&&r.freshness===c.freshness&&
    (r.motion??'animated')===(c.motion??'animated')&&r.quality==='reference','App fixture/arm identity mismatch');
  must(r.measurementSeconds===c.seconds&&r.warmupSeconds===c.warmup&&
    integer(r.elapsedUs)&&r.elapsedUs>=c.seconds*1e6,'App duration mismatch');
  must(r.sourcePolicy===(idle?'one immutable phase-zero ui.Image; no scroll or motion during idle':c.freshness==='scroll'?
    'CPU wrapped row copy + new immutable ui.Image decode per phase':'one immutable ui.Image'),
    'App source policy differs from the shared benchmark');
  must(r.dpr===e.dpr&&r.width===e.width&&r.height===e.height&&
    Array.isArray(r.windowPhysical)&&r.windowPhysical.length===2&&
    r.windowPhysical[0]>=e.width&&r.windowPhysical[1]>=e.height&&r.browserDpr===e.dpr,
    'App viewport/DPR mismatch');
  must(Array.isArray(r.browserViewport)&&r.browserViewport.length===2&&
    r.browserViewport.every((x,i)=>finite(x)&&Math.abs(x*e.dpr-r.windowPhysical[i])<=1),
    'Browser CSS viewport differs from Flutter physical view');
  for(const [key,value] of Object.entries(environment)) must(equal(r[key],value),'Browser environment mismatch: '+key);
  must(equal(r.preflightPhases?.map(p=>p.phase),idle?[0]:phases),'Wrong phase preflight inventory');
  for(const p of r.preflightPhases) {
    const v=e.layers[0].values,unit=v.uUnit/e.dpr;
    const x=v.uCenter[0]*unit+16*Math.sin(p.phase*Math.PI/60),y=v.uCenter[1]*unit;
    const expectedBounds=[x-v.uHalf[0]*unit,y-v.uHalf[1]*unit,
      x+v.uHalf[0]*unit,y+v.uHalf[1]*unit];
    must(Array.isArray(p.boundsLogical)&&p.boundsLogical.length===4&&
      p.boundsLogical.every((b,i)=>finite(b)&&Math.abs(b-expectedBounds[i])<=1e-6),
      'App phase geometry differs from fixture');
    must(p.arm===c.arm&&p.passed===true&&p.sourcePixelsExact===true&&
      p.wrapLogical===(c.freshness==='scroll'?(p.phase*2)%320:0)&&
      integer(p.changedInteriorChannels)&&p.changedInteriorChannels>(c.arm==='optical'?100:0)&&
      integer(p.outsideMax)&&p.outsideMax>=0&&p.outsideMax<=1&&
      integer(p.outsideLayerAlphaMax)&&p.outsideLayerAlphaMax>=0&&p.outsideLayerAlphaMax<=1&&
      integer(p.interiorLayerAlphaMin)&&p.interiorLayerAlphaMin>=0&&p.interiorLayerAlphaMin<=255&&
      (c.arm==='fallback'||p.interiorLayerAlphaMin>=254),'App phase pixel gate failed');
  }
  let prePaint;
  const timedPaint=counter(r.measurementDiagnostics,'explicitPaint');
  if(idle) {
    prePaint=validateIdle(r,c);
    must(r.crossArmPaintWitness===true&&timedPaint===0,'Static optical paint witness mismatch');
  } else {
    const cf=r.counterfactual;
    must(cf?.passed===true&&cf.phase===17&&integer(cf.explicitPaints)&&
      integer(cf.maximumInteriorDelta)&&integer(cf.interiorChangedChannelsOver3)&&
      cf.maximumInteriorDelta>=0&&cf.interiorChangedChannelsOver3>=0,'Missing counterfactual witness');
    prePaint=counter(r.preflightDiagnostics,'explicitPaint');
    must(r.crossArmPaintWitness===true&&
      (c.arm==='optical'?cf.explicitPaints>0&&prePaint>0&&timedPaint>0&&
        cf.interiorChangedChannelsOver3>100&&cf.maximumInteriorDelta>10:
        cf.explicitPaints===0&&prePaint===0&&timedPaint===0&&cf.maximumInteriorDelta<=1),
      'Cross-arm actual paint/counterfactual mismatch');
  }
  must(r.processRssStartBytes===null&&r.processRssEndBytes===null,'Browser RSS must remain unavailable');
  must(Array.isArray(r.cycles)&&(idle?r.cycles.length===0:r.cycles.length>0),'Wrong committed cycle inventory');
  let totalCycleUs=0;
  for(const [i,row] of r.cycles.entries()) {
    must(row.phase===i&&row.wrapLogical===(c.freshness==='scroll'?(i*2)%320:0),'Wrong timed phase sequence');
    for(const k of ['sourceCopyUs','sourceDecodeUs','sourceStageUs','setStateSubmitUs','waitToEndOfFrameUs','committedCycleUs'])
      must(integer(row[k])&&row[k]>=0,'Invalid actual cycle metric '+k);
    must(row.sourceStageUs>=row.sourceCopyUs+row.sourceDecodeUs&&
      row.committedCycleUs===row.sourceStageUs+row.setStateSubmitUs+row.waitToEndOfFrameUs,
      'Cycle timing partition mismatch');
    if(c.freshness==='retained') must(row.sourceCopyUs===0&&row.sourceDecodeUs===0,'Retained source unexpectedly decoded');
    totalCycleUs+=row.committedCycleUs;
  }
  must(totalCycleUs<=r.elapsedUs,'Cycle total exceeds measured wall time');
  must(finite(r.committedPhasesPerSecond)&&
    Math.abs(r.committedPhasesPerSecond-r.cycles.length*1e6/r.elapsedUs)<1e-6,'Wrong committed phase rate');
  const window=r.frameTimingWindow;
  must(integer(window?.afterUs)&&integer(window?.throughUs)&&window.throughUs>=window.afterUs&&
    Array.isArray(r.frameTimingCallbackRows)&&Array.isArray(r.frameTimingWindowRows),'Missing engine timing window');
  for(const row of r.frameTimingCallbackRows) for(const k of ['vsyncUs','buildUs','rasterUs','totalUs'])
    must(integer(row[k])&&row[k]>=0,'Invalid engine timing row');
  must(equal(r.frameTimingWindowRows,r.frameTimingCallbackRows.filter(x=>x.vsyncUs>window.afterUs&&x.vsyncUs<=window.throughUs))&&
    r.frameTimingAvailable===(r.frameTimingWindowRows.length>0),'Engine timing attribution mismatch');
  for(const k of ['buildUs','rasterUs','totalUs'])
    must(r.summary['frameTiming_'+k]?.count===r.frameTimingWindowRows.length,'Engine timing count mismatch');
  for(const k of ['cycleWallUs','sourceStageUs','sourceCopyUs','sourceDecodeUs','frameworkWaitUs'])
    must(r.summary[k]?.count===r.cycles.length,'Cycle summary count mismatch');
  return {preflightExplicitPaints:prePaint,timedExplicitPaints:timedPaint,
    cycles:r.cycles.length,engineTimingRows:r.frameTimingWindowRows.length,
    engineTimingAvailable:r.frameTimingAvailable,appElapsedUs:r.elapsedUs,
    note:'Browser engine callbacks may be unavailable; no substituted samples.'};
}
function validateMeasurement(m,c,entry,r) {
  const idle=c.motion==='static';
  must(m&&finite(m.startMs)&&finite(m.endMs)&&m.endMs>=m.startMs&&Array.isArray(m.samples)&&
    (idle?m.motion==='static'&&m.requestedRaf===0&&m.samples.length===0:m.samples.length>=2),
    'Missing actual browser measurement boundary/rAF samples');
  const elapsed=m.endMs-m.startMs;
  must(elapsed>=c.seconds*1000-2&&elapsed+2>=r.elapsedUs/1000,
    'Browser boundary shorter than actual Dart measurement');
  must(m.startDpr===entry.dpr&&m.endDpr===entry.dpr&&equal(m.startViewport,m.endViewport)&&
    equal(m.startViewport,r.browserViewport)&&
    m.startViewport[0]>=320&&m.startViewport[1]>=224&&m.visibilityStart==='visible'&&m.visibilityEnd==='visible',
    'Browser display/visibility changed during measured window');
  if(idle) return {elapsedMs:elapsed,samples:0,intervalsMs:[],
    intervalSummaryMs:{count:0,p50:null,p95:null,p99:null,max:null},
    requestedRaf:0,timingScope:'Passive measurement boundaries only; no launcher rAF requested during static idle.'};
  let previous=-Infinity,observed=-Infinity;
  const intervals=[];
  for(const x of m.samples) {
    must(finite(x.timestampMs)&&finite(x.observedMs)&&x.timestampMs>previous&&
      x.observedMs>=observed&&x.observedMs>=m.startMs&&x.observedMs<=m.endMs,
      'Invalid actual rAF ordering/window');
    if(previous!==-Infinity) intervals.push(x.timestampMs-previous);
    previous=x.timestampMs;observed=x.observedMs;
  }
  const sorted=intervals.slice().sort((a,b)=>a-b);
  const q=p=>sorted[Math.ceil(sorted.length*p)-1];
  return {elapsedMs:elapsed,samples:m.samples.length,intervalsMs:intervals,
    intervalSummaryMs:{count:sorted.length,p50:q(.5),p95:q(.95),p99:q(.99),max:sorted.at(-1)},
    timingScope:'Browser requestAnimationFrame callback timestamps and observed performance.now; not presentation FPS, engine raster, GPU execution or display missed deadlines.'};
}

function waitExit(child,ms) {
  if(!child||child.exitCode!==null||child.signalCode!==null) return Promise.resolve(true);
  return new Promise(resolve=>{
    const onExit=()=>{clearTimeout(timer);resolve(true);};
    const timer=setTimeout(()=>{child.off('exit',onExit);resolve(false);},ms);
    child.once('exit',onExit);
  });
}
class Cdp {
  constructor(url,timeout,onEvent) {
    this.socket=new WebSocket(url);this.pending=new Map();this.id=0;this.timeout=timeout;
    this.ready=new Promise((resolve,reject)=>{
      this.socket.addEventListener('open',resolve,{once:true});
      this.socket.addEventListener('error',()=>reject(Error('CDP connection error')),{once:true});
    });
    this.socket.addEventListener('message',event=>{
      const m=JSON.parse(String(event.data));
      if(m.id!==undefined) {
        const p=this.pending.get(m.id);if(!p)return;
        clearTimeout(p.timer);this.pending.delete(m.id);
        if(m.error)p.reject(Error(JSON.stringify(m.error)));else p.resolve(m.result);
      } else onEvent?.(m);
    });
    this.socket.addEventListener('close',()=>{
      for(const p of this.pending.values()){clearTimeout(p.timer);p.reject(Error('CDP closed'));}
      this.pending.clear();
    });
  }
  async call(method,params={},ms=this.timeout()) {
    must(ms>0,'Deadline before '+method);
    await new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error('CDP open timeout')),ms);
      this.ready.then(()=>{clearTimeout(timer);resolve();},e=>{clearTimeout(timer);reject(e);});
    });
    return new Promise((resolve,reject)=>{
      const id=++this.id;
      const timer=setTimeout(()=>{this.pending.delete(id);reject(Error('CDP timeout '+method));},ms);
      this.pending.set(id,{resolve,reject,timer});
      try {this.socket.send(JSON.stringify({id,method,params}));}
      catch(e){clearTimeout(timer);this.pending.delete(id);reject(e);}
    });
  }
  close(){this.socket.close();}
}
async function readBody(req,max) {
  const chunks=[];let length=0;
  for await(const b of req) {
    length+=b.length;must(length<=max,'Fixture transfer exceeds byte limit');chunks.push(b);
  }
  return Buffer.concat(chunks);
}
function decodeBase64(body) {
  const s=body.toString('ascii');
  must(body.equals(Buffer.from(s,'ascii'))&&s.length>0&&s.length%4===0&&
    /^[A-Za-z0-9+/]+={0,2}$/.test(s),'Invalid base64 transfer');
  const data=Buffer.from(s,'base64');
  must(data.toString('base64')===s,'Noncanonical base64 transfer');
  return data;
}
function requestPath(url) {
  must(typeof url==='string'&&url.startsWith('/')&&!url.startsWith('//'),'Invalid origin path');
  const p=decodeURIComponent(url.split('?')[0]);
  if(p==='/')return '/index.html';
  must(safeRelative(p.slice(1))&&!p.includes('#')&&!p.includes('?'),'Invalid request path');
  return p;
}
function selfCheckDependencyManifest() {
  const temp=realpathSync(mkdtempSync(join(tmpdir(),'liquid-b13-dependencies-')));
  try {
    const staged=join(temp,'droplets_ui'),example=join(staged,'example');
    const packageConfig=join(example,'.dart_tool','package_config.json');
    const pubspec=join(example,'pubspec.yaml'),lock=join(example,'pubspec.lock');
    const packageRoot=join(temp,'pub-cache','sample-1.0.0');
    mkdirSync(dirname(packageConfig),{recursive:true});
    mkdirSync(join(packageRoot,'lib'),{recursive:true});
    writeFileSync(pubspec,'name: example\n');
    writeFileSync(lock,'packages: {}\n');
    const sourceFile=join(packageRoot,'lib','sample.dart');
    const license=join(packageRoot,'LICENSE');
    writeFileSync(sourceFile,'const sample = 1;\n');
    writeFileSync(license,'MIT\n');
    const config={configVersion:2,packages:[{name:'sample',
      rootUri:pathToFileURL(packageRoot+sep).href,packageUri:'lib/',languageVersion:'3.0'}]};
    writeFileSync(packageConfig,JSON.stringify(config));
    const identity={pin,sourceDigest:'a'.repeat(64),staged,
      files:{'example/pubspec.yaml':fileSha(pubspec),'example/pubspec.lock':fileSha(lock)}};
    const files=[
      {relativePath:'LICENSE',path:license,bytes:statSync(license).size,sha256:fileSha(license)},
      {relativePath:'lib/sample.dart',path:sourceFile,bytes:statSync(sourceFile).size,sha256:fileSha(sourceFile)},
    ];
    const packageCanonical=files.map(row=>row.relativePath+'\t'+row.bytes+'\t'+row.sha256).join('\n');
    const packageDigest=sha(Buffer.from(packageCanonical,'utf8'));
    const resolvedCanonical=files.map(row=>'sample\t'+row.relativePath+'\t'+row.bytes+'\t'+row.sha256).join('\n');
    const dependency={schema:1,pin,sourceDigest:identity.sourceDigest,staged,
      packageConfigPath:packageConfig,packageConfigSha256:fileSha(packageConfig),packageConfigVersion:2,
      pubspecPath:pubspec,pubspecSha256:fileSha(pubspec),lockPath:lock,lockSha256:fileSha(lock),
      packageCount:1,fileCount:files.length,bytes:files.reduce((sum,row)=>sum+row.bytes,0),
      resolvedPackagesSha256:sha(Buffer.from(resolvedCanonical,'utf8')),
      packages:[{name:'sample',rootPath:packageRoot,packageUri:'lib/',languageVersion:'3.0',
        fileCount:files.length,bytes:files.reduce((sum,row)=>sum+row.bytes,0),sha256:packageDigest,files}]};
    const dependencyManifest=join(temp,'dependency-manifest.json');
    writeFileSync(dependencyManifest,JSON.stringify(dependency));
    const result=validateDependencyManifest({dependencyManifest},identity,staged);
    must(result.summary.packageCount===1&&result.summary.fileCount===2,
      'Resolved dependency manifest fixture');
    writeFileSync(sourceFile,'const sample = 2;\n');
    let rejected=false;
    try { validateDependencyManifest({dependencyManifest},identity,staged); }
    catch { rejected=true; }
    must(rejected,'Changed resolved package bytes were accepted');
  } finally {
    rmSync(temp,{recursive:true,force:true});
  }
}
function selfCheck() {
  must(outputs.size===15&&pngNames.size===14,'Output allowlist size');
  must(requestPath('/?fixture=x')==='/index.html'&&requestPath('/assets/x%20y.ttf')==='/assets/x y.ttf','Route parse');
  for(const p of ['/../secret','/x/%2e%2e/y','//foreign','/a%5cb','/C:/file']) {
    let rejected=false;try{requestPath(p);}catch{rejected=true;}must(rejected,'Traversal allowed '+p);
  }
  const s=transportScript('http://127.0.0.1:12345','test',{x:1},['/fixture-input/manifest.json']);
  new Function(s); // syntax only, no browser globals evaluated
  const data=Buffer.from('test');must(decodeBase64(Buffer.from(data.toString('base64'))).equals(data),'Base64 roundtrip');
  selfCheckDependencyManifest();
  const manifest=json(join(root,'reference/captures/manifest.json'));
  must(manifest.upstream.commit===pin&&manifest.upstream.fragmentSha256===fragment,
    'Pinned upstream source/fragment identity');
  for(const e of manifest.captures.filter(e=>fixtureIds.includes(e.id))) {
    const b=readFileSync(join(root,'reference/captures',e.source.file));
    must(sha(b)===e.source.sha256,'Pinned PNG hash mismatch');
    const raw=decodePng(b,e.width,e.height);
    must(wrapped(raw,e.width,e.height,0,e.dpr).equals(raw),'Zero wrap mismatch');
    must(wrapped(wrapped(raw,e.width,e.height,34,e.dpr),e.width,e.height,286,e.dpr).equals(raw),'Wrap inverse mismatch');
  }
  // Synthetic timing contract unit test only, never serialized as evidence.
  const sample={startMs:10,endMs:30012,startDpr:1,endDpr:1,
    startViewport:[800,600],endViewport:[800,600],
    visibilityStart:'visible',visibilityEnd:'visible',
    samples:[{timestampMs:11,observedMs:11},{timestampMs:27,observedMs:28}]};
  const result=validateMeasurement(sample,{seconds:30},{dpr:1},
    {elapsedUs:30000000,browserViewport:[800,600]});
  must(result.intervalSummaryMs.p50===16,'rAF interval calculation');
  for(const bad of [{...sample,endMs:29999},{...sample,endDpr:2},
    {...sample,samples:[sample.samples[1],sample.samples[0]]}]) {
    let rejected=false;
    try{validateMeasurement(bad,{seconds:30},{dpr:1},{elapsedUs:30000000,browserViewport:[800,600]});}
    catch{rejected=true;}
    must(rejected,'Invalid rAF evidence accepted');
  }
  const reject=(fn,label)=>{let failed=false;try{fn();}catch{failed=true;}must(failed,label);};
  const passive={...sample,motion:'static',requestedRaf:0,samples:[]};
  const config={seconds:30,warmup:5,motion:'static'};
  const duration={elapsedUs:30000000,browserViewport:[800,600]};
  must(validateMeasurement(passive,config,{dpr:1},duration).intervalSummaryMs.count===0,'Static timing inventory');
  for(const bad of [{...passive,requestedRaf:1},{...passive,samples:sample.samples},
    {...passive,motion:'animated'},{...passive,endMs:29999}])
    reject(()=>validateMeasurement(bad,config,{dpr:1},duration),'Accepted incorrect static boundary');
  reject(()=>validateMeasurement(passive,{seconds:30,motion:'animated'},{dpr:1},duration),'Animated accepted empty rAF');
  const zero=Object.fromEntries(idleKeys.map(k=>[k,0]));
  const staticReport={...duration,frameTimingWindowRows:[],
    staticIdle:{phase:0,preflightWork:{...zero,artifactCapture:3,explicitPaint:1,layerPaint:1,stagePaint:1,sourcePaint:1},
      warmupElapsedUs:5000000,measurementElapsedUs:30000000,zeroWorkPassed:true,
      warmupDeltas:{...zero},measurementDeltas:{...zero},measurementFrameTimingRows:0},
    measurementDiagnostics:{enabled:true,counts:{...zero}}};
  must(validateIdle(staticReport,config)===1,'Static work validation');
  for(const key of idleKeys) {
    for(const window of ['warmupDeltas','measurementDeltas']) {
      const bad=structuredClone(staticReport);
      bad.staticIdle[window][key]=1;
      reject(()=>validateIdle(bad,config),'Accepted idle work '+window+'/'+key);
      delete bad.staticIdle[window][key];
      reject(()=>validateIdle(bad,config),'Accepted missing idle counter '+window+'/'+key);
    }
  }
  for(const mutate of [r=>r.staticIdle.preflightWork.explicitPaint=0,
    r=>r.staticIdle.preflightWork.artifactCapture=2,r=>r.staticIdle.warmupElapsedUs=4999999,
    r=>r.measurementDiagnostics.enabled=false,r=>r.measurementDiagnostics.counts.explicitBind=1]) {
    const bad=structuredClone(staticReport);mutate(bad);
    reject(()=>validateIdle(bad,config),'Accepted invalid static witness');
  }
  // Execute only the serialized bridge against synthetic globals. A static
  // request/cancel of rAF throws; the actual bridge must send empty samples.
  const fakeWindow={};fakeWindow.top=fakeWindow;
  let now=10,transferred;
  const forbidden=()=>{throw Error('Static bridge requested/cancelled rAF');};
  new Function('window','location','performance','document','devicePixelRatio','innerWidth','innerHeight',
    'requestAnimationFrame','cancelAnimationFrame','fetch',
    transportScript('http://127.0.0.1:12345','test',{},[],'static'))(
    fakeWindow,{origin:'http://127.0.0.1:12345'},{now:()=>now},{visibilityState:'visible'},
    1,800,600,forbidden,forbidden,async(path,opts)=>{
      must(path.endsWith('/measurement'),'Unexpected synthetic transfer');
      transferred=JSON.parse(opts.body);return {ok:true};
    });
  fakeWindow.liquidFixtureMeasurementStart();now=30012;fakeWindow.liquidFixtureMeasurementEnd();
  must(equal(transferred,passive),'Static bridge transferred incorrect boundaries');
  const cli=['--build','build','--source-identity','source','--build-tree','tree','--flutter-version','version',
    '--dependency-manifest','deps','--browser','chrome','--out','out','--arm','optical','--hardware'];
  must(parseArgs(cli).motion==='animated'&&
    expectedOutputs(parseArgs([...cli,'--motion','static'])).size===4,'Motion CLI/default output inventory');
  reject(()=>parseArgs([...cli,'--motion','static','--freshness','scroll']),'Static scroll accepted');
  reject(()=>parseArgs([...cli.map(x=>x==='optical'?'fallback':x),'--motion','static']),'Static fallback accepted');
  console.log('Self-check passed: allowlists, bridge syntax, base64, dependency closure/change rejection, pinned PNG decodes/wraps, animated rAF and passive static work/transport validation; no browser/server.');
}
async function main() {
  const c=parseArgs(process.argv.slice(2));
  if(c.flags.has('help')) {
    console.log('node run_flutter_web_fixture.mjs --build DIR --source-identity JSON --build-tree JSON --flutter-version JSON --dependency-manifest JSON --browser EXE --out DIR --arm optical|fallback --hardware|--software [--fixture ID --freshness retained|scroll --motion animated|static --seconds 30 --warmup 5 --timeout 240 --angle default --check]\n--self-check performs offline transport/PNG checks only.');
    return;
  }
  if(c.flags.has('self-check')) {selfCheck();return;}
  const input=validateInputs(c);
  const runOutputs=expectedOutputs(c);
  if(c.flags.has('check')) {
    console.log('Source, resolved dependency closure, build, engine, pinned fixture and PNG bytes validated; no browser/server.');
    return;
  }
  must(!existsSync(c.out),'Use a fresh output directory');
  // Fresh D: output on Windows to avoid the near-full source volume.
  if(process.platform==='win32') must(/^D:\\/i.test(c.out),'Use a fresh D: output directory');
  let parent=dirname(c.out);
  while(!existsSync(parent))parent=dirname(parent);
  noLink(parent);
  const filesystem=statfsSync(parent,{bigint:true});
  must(filesystem.bavail*filesystem.bsize>=10n*1024n**3n,'Require at least 10 GiB free for owned browser output');
  must(!normalizeCase(c.out).startsWith(normalizeCase(input.build+sep))&&
    !normalizeCase(c.out).startsWith(normalizeCase(input.staged+sep)),
    'Output overlaps immutable build/source');
  mkdirSync(c.out,{recursive:true});
  const out=c.out,artifactDir=join(out,'artifacts'),checkpoints=join(out,'report-checkpoints'),profile=join(out,'owned-chrome-profile');
  for(const d of [artifactDir,checkpoints,profile,join(out,'fixture-input')])mkdirSync(d);
  copyFileSync(c.identity,join(out,'source-identity.json'));
  copyFileSync(c.buildTree,join(out,'build-tree.json'));
  copyFileSync(c.flutterVersion,join(out,'flutter-version.json'));
  copyFileSync(c.dependencyManifest,join(out,'dependency-manifest.json'));
  writeFileSync(join(out,'fixture-input','manifest.json'),input.manifestBytes,{flag:'wx'});
  writeFileSync(join(out,'fixture-input',input.sourceName),input.sourceBytes,{flag:'wx'});
  const token=randomBytes(32).toString('hex');
  const inputMap=new Map([['/fixture-input/manifest.json',input.manifestBytes],
    ['/fixture-input/'+input.sourceName,input.sourceBytes]]);
  const report={status:'failed',startedUtc:utc(),configuration:{arm:c.arm,fixture:c.fixture,freshness:c.freshness,motion:c.motion,
    quality:'reference',seconds:c.seconds,warmup:c.warmup,timeout:c.timeout,hardware:c.hardware,angle:c.angle},
    rankingAllowed:false,scope:c.motion==='static'?'B01 JS release retained static idle; descriptive only.':'B13 JS release descriptive timing only; forced fallback not equivalent optical quality.',
    sourceDigest:input.identity.sourceDigest,buildPath:input.build,buildManifestSha256:fileSha(c.buildTree),
    sourceIdentitySha256:fileSha(c.identity),buildConfig:input.flutterConfig,sdk:input.sdk,
    dependencyManifestSha256:fileSha(c.dependencyManifest),resolvedDependencies:input.dependencies.summary,
    selectedToolAndInputHashes:input.inputs,nodeVersion:process.version,upstream:input.manifest.upstream,
    fixtureEntry:input.entry,errors:[],invariantFailures:[],blockedExternal:[],deniedProxyRequests:[],fixtureReads:[],
    transfers:[],reportRevisions:[],servedBuildFiles:{},
    unavailableMetrics:{gpuTime:null,presentationFps:null,missedPresentationRate:null,sourceAgeFrames:null},
    limitations:['Caller-supplied build tree links sourceDigest to binary files; not an independently reproduced compiler invocation.',
      'Dart cycles, optional engine FrameTiming, and browser rAF are distinct scopes. No cross-runtime ranking.',
      'CDP GPU identity and local CanvasKit network resources do not independently time per-draw hardware execution.',
      'Fresh Chrome profile, not guaranteed cold OS/driver cache; no thermal or energy certification.']};
  const checkpoint=()=>{
    const tmp=join(out,'launcher-report.pending');
    writeJson(tmp,report,'w');renameSync(tmp,join(out,'launcher-report.json'));
  };
  const event=(kind,value)=>appendFileSync(join(out,'events.ndjson'),JSON.stringify({utc:utc(),kind,value})+'\n');
  let closing=false;
  const fail=why=>{
    if(closing){event('cleanupEvent',String(why));return;}
    report.errors.push(String(why));event('error',String(why));
  };
  const fatal=(category,why)=>{
    if(closing){event('cleanupEvent',String(why));return;}
    const evidence={category,message:String(why)};
    report.invariantFailures.push(evidence);event('fatalInvariant',evidence);
    fail(why);
  };
  let server,origin,child,childError,page,browser,finish=null,measurement=null,revision=0,active='setup';
  let deadline=Date.now()+c.timeout*1000, signal;
  const remaining=()=>Math.max(0,deadline-Date.now());
  const interrupt=()=>{signal='interrupted';deadline=Date.now();};
  process.on('SIGINT',interrupt);process.on('SIGTERM',interrupt);
  async function until(label,fn) {
    while(remaining()>0&&!signal) {
      if(report.invariantFailures.length)throw Error('Fatal invariant: '+JSON.stringify(report.invariantFailures.at(-1)));
      if(childError)throw childError;
      if(child&&child.exitCode!==null)throw Error('Owned Chrome exited: '+child.exitCode);
      const value=await fn();if(value)return value;
      await sleep(Math.min(100,remaining()));
    }
    throw Error('Deadline/interruption: '+label);
  }
  function allowedUrl(url) {
    try {
      const u=new URL(url);
      return u.origin===origin||u.protocol==='data:'||u.protocol==='blob:'&&u.origin===origin;
    } catch {return false;}
  }
  const pendingInterceptions=new Set();
  const requestUrls=new Map(),networkResponses=[];
  function onPageEvent({method,params:p}) {
    try {
      if(closing){event('cleanupCDP',{method});return;}
      if(method==='Fetch.requestPaused') {
        const allowed=allowedUrl(p.request.url);
        if(!allowed){report.blockedExternal.push(p.request.url);event('blockedExternal',p.request.url);fatal('network-isolation',p.request.url);}
        const call=page.call(allowed?'Fetch.continueRequest':'Fetch.failRequest',
          allowed?{requestId:p.requestId}:{requestId:p.requestId,errorReason:'BlockedByClient'});
        pendingInterceptions.add(call);
        void call.catch(fail).finally(()=>pendingInterceptions.delete(call));
      } else if(method==='Runtime.exceptionThrown') fail(JSON.stringify(p.exceptionDetails));
      else if(method==='Runtime.consoleAPICalled') {
        event('console',{type:p.type,args:p.args.map(a=>a.value??a.description??a.type)});
        if(['error','assert'].includes(p.type))fail('Runtime console '+p.type);
      } else if(method==='Log.entryAdded') {
        event('browserLog',p.entry);
        if(p.entry.level==='error')fail('Browser log: '+p.entry.text);
      } else if(method==='Network.requestWillBeSent') {
        requestUrls.set(p.requestId,p.request.url);
        event('request',{url:p.request.url,method:p.request.method});
        if(!allowedUrl(p.request.url)&&!p.request.url.startsWith('about:')) {
          report.blockedExternal.push(p.request.url);
        }
      } else if(method==='Network.responseReceived') {
        const row={url:p.response.url,status:p.response.status,mimeType:p.response.mimeType,
          fromDiskCache:p.response.fromDiskCache??false,fromServiceWorker:p.response.fromServiceWorker??false};
        networkResponses.push(row);event('response',row);
        if(row.status>=400||row.fromServiceWorker)fail('HTTP/cache error: '+JSON.stringify(row));
      } else if(method==='Network.loadingFailed'&&!p.canceled) {
        fail('Network load failed: '+(requestUrls.get(p.requestId)??'?')+' '+p.errorText);
      }
    } catch(e){fail(e);}
  }
  checkpoint();
  try {
    active='loopback server';
    server=createServer(async(req,res)=>{
      function respond(code,body,contentType='text/plain; charset=utf-8') {
        res.writeHead(code,{'Content-Type':contentType,'Cache-Control':'no-store',
          'X-Content-Type-Options':'nosniff','Cross-Origin-Resource-Policy':'same-origin'});
        res.end(body);
      }
      try {
        if(/^https?:\/\//i.test(req.url??'')) {
          // This listener is also the deny-only proxy. Never forward anything.
          report.deniedProxyRequests.push({method:req.method,url:req.url});
          event('deniedProxyRequest',{method:req.method,url:req.url});
          respond(403,'External proxy blocked');return;
        }
        must(req.headers.host===new URL(origin).host,'Invalid Host');
        const path=requestPath(req.url);
        if(inputMap.has(path)) {
          must(req.method==='GET'&&!req.url.includes('?')&&req.headers['x-liquid-fixture-token']===token,'Unauthorized fixture read');
          const bytes=inputMap.get(path);
          const evidence={path,sha256:sha(bytes),bytes:bytes.length};
          report.fixtureReads.push(evidence);
          event('fixtureRead',evidence);
          respond(200,bytes.toString('base64'));return;
        }
        if(path.startsWith('/fixture-transfer/')) {
          must(req.method==='POST'&&req.headers.origin===origin&&
            !req.url.includes('?')&&req.headers['x-liquid-fixture-token']===token&&!finish,'Unauthorized fixture write');
          if(path.startsWith('/fixture-transfer/write/')) {
            const name=path.slice('/fixture-transfer/write/'.length);
            must(runOutputs.has(name),'Artifact not allowlisted');
            const body=await readBody(req, name==='report.json'?64*1024*1024:16*1024*1024);
            const bytes=decodeBase64(body);
            if(name==='report.json') {
              const parsed=JSON.parse(bytes.toString('utf8'));
              must(parsed&&typeof parsed==='object'&&!Array.isArray(parsed),'Invalid report checkpoint');
              const checkpointName='report-'+String(++revision).padStart(3,'0')+'.json';
              writeFileSync(join(checkpoints,checkpointName),bytes,{flag:'wx'});
              const temp=join(artifactDir,'report.pending');
              writeFileSync(temp,bytes,{flag:'wx'});renameSync(temp,join(artifactDir,'report.json'));
              report.reportRevisions.push({file:checkpointName,bytes:bytes.length,sha256:sha(bytes),status:parsed.status});
            } else {
              // Reject duplicate writes and wrong sizes before accepting bytes.
              decodePng(bytes,input.entry.width,input.entry.height);
              writeFileSync(join(artifactDir,name),bytes,{flag:'wx'});
            }
            report.transfers.push({name,bytes:bytes.length,sha256:sha(bytes),utc:utc()});
            checkpoint();respond(200,'true');return;
          }
          if(path==='/fixture-transfer/measurement') {
            must(measurement===null,'Duplicate measurement transfer');
            measurement=JSON.parse((await readBody(req,16*1024*1024)).toString('utf8'));
            writeJson(join(out,'browser-raf-raw.json'),measurement);
            checkpoint();respond(200,'true');return;
          }
          if(path==='/fixture-transfer/finish') {
            const data=JSON.parse((await readBody(req,64*1024)).toString('utf8'));
            must(integer(data.code)&&[0,1].includes(data.code)&&typeof data.message==='string','Invalid Finish');
            finish={...data,receivedUtc:utc()};
            writeJson(join(out,'finish.json'),finish);report.finish=finish;
            checkpoint();respond(200,'true');return;
          }
          throw Error('Unknown transfer route');
        }
        const name=path.slice(1);
        must(req.method==='GET'||req.method==='HEAD','Static method rejected');
        must(Object.hasOwn(input.files,name),'Static file not allowlisted: '+name);
        const file=noLink(join(input.build,name));
        // Hash before serving; immutable expected tree checked again at end.
        must(equal(fileInfo(file),input.files[name]),'Build file changed while serving: '+name);
        report.servedBuildFiles[name]=input.files[name];
        res.writeHead(200,{'Content-Type':mime[extname(name)]??'application/octet-stream',
          'Content-Length':input.files[name].bytes,'Cache-Control':'no-store',
          'Cross-Origin-Resource-Policy':'same-origin','X-Content-Type-Options':'nosniff',
          'Content-Security-Policy':"default-src 'self' data: blob:; connect-src 'self' data: blob:; script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; object-src 'none'; frame-src 'none'; base-uri 'self'"});
        if(req.method==='HEAD'){res.end();return;}
        const stream=createReadStream(file);stream.on('error',e=>{fail(e);res.destroy(e);});stream.pipe(res);
      }catch(e){fatal('scoped-http-transport',e);if(!res.headersSent)respond(400,'Rejected');else res.destroy();}
    });
    server.on('connect',(req,socket)=>{
      // HTTPS proxy CONNECT is explicitly rejected, no outbound sockets.
      report.deniedProxyRequests.push({method:'CONNECT',url:req.url});
      event('deniedProxyRequest',{method:'CONNECT',url:req.url});
      socket.end('HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n');
    });
    server.requestTimeout=30000;server.headersTimeout=10000;
    await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve);});
    origin='http://127.0.0.1:'+server.address().port;report.origin=origin;checkpoint();
    active='owned Chrome';
    const flags=['--headless','--no-first-run','--no-default-browser-check',
      '--disable-background-networking','--disable-component-update','--disable-sync','--metrics-recording-only',
      '--force-color-profile=srgb','--remote-debugging-address=127.0.0.1','--remote-debugging-port=0',
      '--window-size=800,600','--force-device-scale-factor='+input.entry.dpr,
      '--user-data-dir='+profile,
      '--proxy-server='+origin,'--proxy-bypass-list=127.0.0.1',
      '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1'];
    if(!c.hardware)flags.push('--use-angle=swiftshader','--enable-unsafe-swiftshader');
    else if(c.angle!=='default')flags.push('--use-angle='+c.angle);
    report.chromeFlags=flags;
    child=spawn(c.chrome,[...flags,'about:blank'],{windowsHide:true,stdio:['ignore','pipe','pipe']});
    child.on('error',e=>{childError=e;});
    child.stdout.on('data',b=>appendFileSync(join(out,'chrome.stdout.log'),b));
    child.stderr.on('data',b=>appendFileSync(join(out,'chrome.stderr.log'),b));
    report.ownedChromePid=child.pid;checkpoint();
    const port=await until('DevToolsActivePort',()=>{
      const path=join(profile,'DevToolsActivePort');if(!existsSync(path))return null;
      const n=Number(readFileSync(path,'utf8').split(/\r?\n/)[0]);return integer(n)&&n>0&&n<=65535?n:null;
    });
    const devtools='http://127.0.0.1:'+port;
    async function localJson(path) {
      const r=await fetch(devtools+path,{signal:AbortSignal.timeout(Math.min(2000,remaining()))});
      must(r.ok,'DevTools HTTP error');return await r.json();
    }
    function ownedSocket(url) {
      const u=new URL(url);
      must(u.protocol==='ws:'&&u.hostname==='127.0.0.1'&&Number(u.port)===port,'Non-owned CDP endpoint');
      return url;
    }
    active='actual renderer identity';
    report.browserVersion=await until('DevTools version',async()=>{try{return await localJson('/json/version');}catch{return null;}});
    browser=new Cdp(ownedSocket(report.browserVersion.webSocketDebuggerUrl),()=>Math.min(10000,remaining()));
    const chromeVersion=await browser.call('Browser.getVersion');
    const system=await browser.call('SystemInfo.getInfo');
    report.chromeVersion=chromeVersion;report.systemInfo=system;
    report.ownedChromeProcessInfoBefore=(await browser.call('SystemInfo.getProcessInfo')).processInfo;
    const gpuRenderer=system.gpu?.auxAttributes?.glRenderer;
    must(typeof gpuRenderer==='string'&&gpuRenderer.length>0,'Actual Chrome GPU renderer unavailable');
    const software=/swiftshader|software|\bwarp\b|basic render|llvmpipe/i.test(gpuRenderer);
    must(c.hardware?!software:software,'Actual GPU renderer does not match requested hardware/software mode: '+gpuRenderer);
    report.gpuRenderer=gpuRenderer;
    const version=chromeVersion.product?.match(/\/(\d+\.\d+\.\d+\.\d+)/)?.[1];
    if(version) {
      const dll=join(dirname(c.chrome),version,'chrome.dll');
      if(existsSync(dll))report.selectedToolAndInputHashes[noLink(dll)]=fileInfo(dll);
    }
    const environment={browserProduct:chromeVersion.product,browserRevision:chromeVersion.revision,
      browserGpuRenderer:gpuRenderer,browserRequestedHardware:c.hardware,
      browserBuildRenderer:'canvaskit',browserCompileTarget:'dart2js',
      browserEngineRevision:input.flutterConfig.engineRevision,launcherSourceDigest:input.identity.sourceDigest,
      launcherBuildManifestSha256:report.buildManifestSha256};
    active='CDP setup';
    const target=await until('owned blank page',async()=>{
      try{return (await localJson('/json/list')).find(x=>x.type==='page'&&x.url==='about:blank');}catch{return null;}
    });
    page=new Cdp(ownedSocket(target.webSocketDebuggerUrl),()=>Math.min(10000,remaining()),onPageEvent);
    for(const d of ['Page','Runtime','Log','Network'])await page.call(d+'.enable');
    await page.call('Network.setCacheDisabled',{cacheDisabled:true});
    await page.call('Network.setBypassServiceWorker',{bypass:true});
    await page.call('Fetch.enable',{patterns:[{urlPattern:'http://*'},{urlPattern:'https://*'}]});
    await page.call('Emulation.setDeviceMetricsOverride',{width:800,height:600,
      deviceScaleFactor:input.entry.dpr,mobile:false});
    const bridge=transportScript(origin,token,environment,[...inputMap.keys()],c.motion);
    report.transportBridgeSha256=sha(bridge);
    await page.call('Page.addScriptToEvaluateOnNewDocument',{source:bridge});
    const query=new URLSearchParams({
      'fixture-manifest':'/fixture-input/manifest.json','fixture-output':'owned-browser-output',
      'fixture-cross-arm':c.arm,'fixture-fixture':c.fixture,'fixture-freshness':c.freshness,'fixture-motion':c.motion,
      'fixture-quality':'reference','fixture-seconds':String(c.seconds),'fixture-warmup':String(c.warmup)});
    const url=origin+'/?'+query;report.navigation=url;checkpoint();
    active='app trial';
    const nav=await page.call('Page.navigate',{url});
    must(!nav.errorText,'Navigation failed: '+nav.errorText);
    await until('actual liquidFixtureFinish',()=>finish);
    await Promise.allSettled([...pendingInterceptions]);
    active='final evidence validation';
    must(finish.code===0&&finish.transportError===null&&
      finish.message==='COMPETITIVE_FIXTURE_COMPLETED owned-browser-output',
      'App or transfer failed: '+JSON.stringify(finish));
    must(report.errors.length===0&&report.blockedExternal.length===0,'Browser/network/transfer error; inspect events');
    must(report.reportRevisions.length>=(c.motion==='static'?2:3),'Missing intermediate report checkpoints');
    must(equal(report.fixtureReads,[...inputMap].map(([path,bytes])=>
      ({path,sha256:sha(bytes),bytes:bytes.length}))),'Missing or repeated exact fixture-input transfers');
    must(equal(new Set(readdirSync(artifactDir)),runOutputs),'Artifact inventory mismatch');
    const result=json(join(artifactDir,'report.json'));
    const last=report.reportRevisions.at(-1);
    must(last.sha256===fileSha(join(artifactDir,'report.json'))&&last.status==='completed','Final report checkpoint mismatch');
    for(const r of report.reportRevisions) must(equal(fileInfo(join(checkpoints,r.file)),{bytes:r.bytes,sha256:r.sha256}),
      'Report checkpoint changed');
    report.appValidation=validateReport(result,c,input,environment);
    report.pngValidation=pngWitnesses(artifactDir,input.entry,input.basePixels,result);
    report.browserRaf=validateMeasurement(measurement,c,input.entry,result);
    const served=Object.keys(report.servedBuildFiles);
    const successPaths=new Set(networkResponses.filter(r=>r.status===200&&!r.fromServiceWorker).map(r=>new URL(r.url).pathname));
    const wasm=served.filter(name=>/^canvaskit\/.*canvaskit\.wasm$/.test(name)&&successPaths.has('/'+name));
    must(successPaths.has('/main.dart.js')&&wasm.length>0,'No actual successful JS/CanvasKit local resource evidence');
    for(const name of wasm) {
      const key=name.slice('canvaskit/'.length);
      must(input.flutterConfig.wasmHashes?.[key]===input.files[name].sha256,
        'Loaded CanvasKit WASM differs from engine bootstrap hash: '+name);
    }
    report.actualRendererResources={compileTarget:'dart2js',configuredRenderer:'canvaskit',
      successfulLocalWasm:wasm,chromeGpuRenderer:gpuRenderer,
      note:'Observed successful local resource loads, build config and actual CDP GPU identity; no per-draw GPU claim.'};
    report.ownedChromeProcessInfoAfter=(await browser.call('SystemInfo.getProcessInfo')).processInfo;
    report.networkResponses=networkResponses;
    try {
      must(equal(tree(input.build),input.files),'Frozen web bundle changed');
      validateSourceIdentity(input.identity);
      // Rewalk the closure as well as rehash known inputs: additions to a
      // package tree must also invalidate a successful result.
      validateDependencyManifest(c,input.identity,input.staged);
      for(const [path,info] of Object.entries(report.selectedToolAndInputHashes))
        must(equal(fileInfo(path),info),'Tool/input changed: '+path);
      must(fileSha(join(out,'fixture-input','manifest.json'))===sha(input.manifestBytes)&&
        fileSha(join(out,'fixture-input',input.sourceName))===sha(input.sourceBytes),'Retained fixture bytes changed');
    } catch(e) {fatal('input-custody',e);throw e;}
    report.artifacts=tree(artifactDir);report.checkpointFiles=tree(checkpoints);
    report.status='completedDescriptive';
  } catch(e) {
    report.status='failed';report.failedAt=active;report.failure=String(e.stack??e);
  } finally {
    // Never terminate a browser by name or reuse a shared browser profile.
    active='owned cleanup';closing=true;checkpoint();
    if(browser)try{await browser.call('Browser.close',{},2000);}catch(e){report.closeNote=String(e);}
    if(page)try{page.close();}catch{}
    if(browser)try{browser.close();}catch{}
    if(child?.pid&&!await waitExit(child,3000)) {
      if(process.platform==='win32'&&child.pid&&child.exitCode===null&&child.signalCode===null) {
        const killed=spawnSync('taskkill.exe',['/PID',String(child.pid),'/T','/F'],{windowsHide:true,timeout:5000,encoding:'utf8'});
        report.cleanupTaskkill={status:killed.status,stdout:killed.stdout,stderr:killed.stderr,error:killed.error?String(killed.error):null};
      } else if(child.exitCode===null&&child.signalCode===null) child.kill('SIGKILL');
      if(!await waitExit(child,3000)) {
        child.kill('SIGKILL');
        if(!await waitExit(child,2000)){report.status='failed';report.cleanupFailure='Owned Chrome root did not exit';}
      }
    }
    if(server) {
      server.closeAllConnections();
      await new Promise(resolve=>server.close(()=>resolve()));
    }
    process.off('SIGINT',interrupt);process.off('SIGTERM',interrupt);
    report.networkResponses=networkResponses;
    report.profileRetained=profile;
    report.cleanupScope='Owned root CDP close and bounded PID tree fallback; if root exits first, descendant absence is not independently certified. Profile retained; no recursive deletion.';
    report.completedUtc=utc();
    if(report.errors.length||report.blockedExternal.length||signal)report.status='failed';
    // Always preserve partial output and checkpoint inventories, even failed arms.
    const finalArtifacts=tree(artifactDir),finalCheckpoints=tree(checkpoints);
    if(report.status==='completedDescriptive'&&
      (!equal(report.artifacts,finalArtifacts)||!equal(report.checkpointFiles,finalCheckpoints))) {
      report.status='failed';report.failure='Artifact changed after validation';
      report.invariantFailures.push({category:'artifact-custody',message:report.failure});
    }
    report.artifacts=finalArtifacts;report.checkpointFiles=finalCheckpoints;
    checkpoint();
    console.log(report.status+': '+join(out,'launcher-report.json'));
    if(report.status!=='completedDescriptive')process.exitCode=1;
  }
}
main().catch(e=>{console.error(String(e.stack??e));process.exitCode=1;});
