// Independent demo renders, without the catalog interaction driver or goldens.
// See docs/visual-audit.md for setup and the limits of wall-clock samples.
import { compareMotion, traceMotion, freezeAnimations, detachCdpSession, prepareMotionClock,
  advanceMotionClock as advanceClock, NEW_SIX_RECIPES, NEW_SIX_VIEWPORT } from './gallery_motion.mjs';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { extname, join, resolve, sep } from 'node:path';
import * as fs from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');
const [directory, pattern = '.', theme = 'light'] = process.argv.slice(2);
if (!directory) throw Error('Expected an output directory, optional regex and theme');
if (!['light', 'dark'].includes(theme)) throw Error('Expected light or dark');
const out = resolve(directory);
const example = resolve('pkg/droplets_ui/example');
const react = join(out, 'react');
const flutter = join(out, 'flutter');
const reference = process.env.REFERENCE_REPO || '.research/original';
// Fixed additional warmup advances both renderers equally. Paused clocks can
// otherwise strand a shader-ready callback queued after the last warmup frame.
const extraWarmupMs = Number(process.env.EXTRA_WARMUP_MS ?? 0);
if (!Number.isInteger(extraWarmupMs) || extraWarmupMs < 0 || extraWarmupMs > 5000) {
  throw Error('EXTRA_WARMUP_MS must be an integer from 0 to 5000');
}
const pin = process.env.REFERENCE_SHA || JSON.parse(fs.readFileSync('reference/upstream_manifest.json')).sources[0].commit;
if (!/^[a-f0-9]{40}$/.test(pin)) throw Error('Expected a full reference commit SHA');
const command = (cwd, file, args) => execFileSync(file, args, {cwd, stdio: 'inherit'});
const write = (path, data) => fs.writeFileSync(path, data, {flag: 'wx'});
const sha = bytes => createHash('sha256').update(bytes).digest('hex');

function flutterIdentity() {
  const files = {};
  function visit(path) {
    const stat = fs.statSync(path);
    if (stat.isDirectory()) {
      for (const name of fs.readdirSync(path).sort()) visit(join(path,name));
    } else if (!/\/audit_\d+\.dart$/.test(path)) {
      files[path] = sha(fs.readFileSync(path));
    }
  }
  for (const path of ['pkg/droplets_ui/lib','pkg/droplets_ui/shaders',
    'pkg/droplets_ui/pubspec.yaml','pkg/droplets_ui/example/lib',
    'pkg/droplets_ui/example/pubspec.yaml']) visit(path);
  return files;
}

function build() {
  // Export committed files only. Never run the reference build in the checkout.
  fs.mkdirSync(out, {recursive: true});
  fs.mkdirSync(react);
  const archive = join(out, 'upstream.tar');
  command(reference, 'git', ['archive', '-o', archive, pin]);
  command(react, 'tar', ['xf', archive]);
  const names = fs.readdirSync(join(react, 'src/docs/demos'))
    .filter(n => n.endsWith('.tsx')).sort().map(n => n.slice(0, -4));
  for (const font of ['Geist', 'GeistMono', 'CalSans']) {
    const file = font + '.ttf';
    fs.copyFileSync(join(example, 'assets/fonts', file), join(react, 'public', file));
  }
  write(join(react, 'audit.config.ts'), `
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
export default {resolve:{tsconfigPaths:true},plugins:[tailwindcss(),react()]}
`);
  write(join(react, 'index.html'), `<!doctype html><html lang="en"><head><style>
@font-face{font-family:Geist;src:url(/Geist.ttf);font-weight:100 900}
@font-face{font-family:"Geist Mono";src:url(/GeistMono.ttf);font-weight:100 900}
@font-face{font-family:"Cal Sans";src:url(/CalSans.ttf)}
</style></head><body><div id="root" class="bg-stage flex items-center justify-center min-h-screen"></div>
<script type=module src="/src/audit.tsx"></script></body></html>`);
  write(join(react, 'src/audit.tsx'), `
import {createRoot} from 'react-dom/client'
import './styles.css'
const demos=import.meta.glob('./docs/demos/*.tsx',{eager:true,import:'default'})
const Demo=demos['./docs/demos/'+new URLSearchParams(location.search).get('demo')+'.tsx']
document.documentElement.dataset.theme=matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light'
createRoot(document.querySelector('#root')).render(<Demo/>)
`);
  const pnpm = process.env.PNPM || 'pnpm';
  command(react, pnpm, ['install', '--frozen-lockfile', '--ignore-scripts']);
  command(react, pnpm, ['exec', 'vite', 'build', '--config', 'audit.config.ts']);

  const missing = names.filter(name => demoPaths(name).length !== 1);
  if (missing.length && process.env.ALLOW_MISSING !== '1') {
    throw Error('Unmatched upstream demos: ' + missing.join(', '));
  }
  write(join(out, 'coverage.json'), JSON.stringify({pin, total: names.length, missing}, null, 2));
  buildFlutter(names.filter(name => !missing.includes(name)));
  write(join(out, 'names.json'), JSON.stringify(names.filter(name => !missing.includes(name))));
}

function demoPaths(name) {
    let id = name.replace(/^glass-/, '').replace('range-slider', 'slider');
    if (['slider', 'switch', 'checkbox'].includes(id)) id += '-basic';
    const file = id.replaceAll('-', '_') + '_demo.dart';
    return ['catalog_variants', 'catalog_remaining_variants']
      .map(dir => dir + '/' + file).filter(p => fs.existsSync(join(example, 'lib', p)));
}

function buildFlutter(names) {
  const identity = flutterIdentity();
  const imports = [], entries = [];
  for (const name of names) {
    const paths = demoPaths(name);
    if (paths.length !== 1) throw Error('No unique Flutter demo for ' + name);
    const source = fs.readFileSync(join(example, 'lib', paths[0]), 'utf8');
    const type = source.match(/class (\w+Demo) extends/)[1];
    imports.push("import '" + paths[0] + "';");
    entries.push("'" + name + "': " + type + "(),");
  }
  // Exercise the real docs app and Navigator/optics ordering. Do not inject a
  // fake top-level skin or copy the implementation of the production shell.
  const entry = 'lib/audit_' + process.pid + '.dart';
  write(join(example, entry), imports.join('\n') + `
import 'package:flutter/widgets.dart';
import 'catalog_appearance.dart';
import 'docs_main.dart';
void main() => runApp(DropletDocsApp(homeBuilder:(context) => ColoredBox(
  color: CatalogAppearance.of(context).isDark
      ? const Color(0xff121315) : const Color(0xffececee),
  child: DefaultTextStyle.merge(
    style:TextStyle(fontFamily:'Geist',fontSize:15,height:1.7,
      color:CatalogAppearance.of(context).foreground),
    child:Center(child: SingleChildScrollView(child: SizedBox(width:double.infinity,
      child: Center(child: const <String,Widget>{
        ${entries.join('\n')}
      }[Uri.base.queryParameters['demo']]))))),
)));
`);
  try {
    command(example, 'flutter', ['build','web','--no-pub','--no-web-resources-cdn',
      '--no-wasm-dry-run','-t',entry,'-o',flutter]);
  } finally {
    fs.unlinkSync(join(example, entry));
  }
  if (JSON.stringify(identity) !== JSON.stringify(flutterIdentity())) {
    throw Error('Flutter sources changed during the comparison build');
  }
  fs.writeFileSync(join(out,'flutter-build.json'),JSON.stringify({
    pin,files:identity,mainSha256:sha(fs.readFileSync(join(flutter,'main.dart.js'))),
    buildMode:'canvaskit-js',coopCoepHeaders:false,
  },null,2));
}

async function serve(root) {
  const server = createServer((req, res) => {
    const path = new URL(req.url, 'http://localhost').pathname;
    const file = join(root, path === '/' ? 'index.html' : path);
    if (!file.startsWith(root + sep) || !fs.statSync(file, {throwIfNoEntry:false})?.isFile()) {
      res.writeHead(404).end();
      return;
    }
    res.setHeader('Content-Type', ({
      '.js':'text/javascript', '.css':'text/css', '.html':'text/html',
      '.wasm':'application/wasm', '.json':'application/json',
    })[extname(file)] ?? 'application/octet-stream');
    fs.createReadStream(file).pipe(res);
  });
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  return server;
}

// Stage-local coordinates at 680 × 520. The optional third value is drag end x.
const gestures = {
  'glass-button-pull':[340,260,116],
  switch:[279,260], checkbox:[266,240], 'range-slider':[308,273,410],
  'glass-slide-to-confirm-compact':[260,260,340],
  'glass-button-clear':[340,260], 'glass-action-button-basic':[312,235],
  'glass-tabs-custom':[285,336], 'glass-tabs-basic':[379,321], 'glass-search-basic':[320,260],
  'glass-accordion-basic':[197,135], 'glass-toast-basic':[340,260],
  'glass-sweep-basic':[340,260],
};
// Pause the JS animation clock while screenshots are being encoded. Both
// apps receive the same small time steps even on a slow software renderer.
// CSS transitions, raster completion and async work can still be independent.
const states = new Set([
  'glass-select-basic', 'glass-button-group-basic', 'glass-dropdown-menu-basic',
  'glass-dropdown-menu-stretch', 'glass-menu-basic', 'glass-popover-basic',
  'glass-search-basic', 'glass-dialog-basic', 'glass-dialog-alert',
  'glass-dialog-stack', 'glass-sweep-basic', 'range-slider',
]);
async function sampleStates(page, name, shot) {
  const advance=ms => advanceClock(page,ms);
  const sample = async (label, ms) => {
    await advance(ms);
    await page.waitForTimeout(80);
    await shot('-' + label);
  };
  const click = async (x, y) => {
    await page.mouse.click(x, y);
    await page.mouse.move(10, 10);
  };
  if (name === 'glass-button-group-basic') {
    await page.mouse.move(444, 260);
    await sample('hover', 160);
    await sample('expanded', 304);
    await page.mouse.move(10, 10);
    await sample('leaving', 176);
    return;
  }
  if (name === 'range-slider') {
    await page.mouse.move(308, 273);
    await page.mouse.down();
    await page.mouse.move(416, 273, {steps:6});
    await sample('drag', 256);
    await page.mouse.up();
    await sample('released', 544);
    return;
  }
  const select = name === 'glass-select-basic';
  await click(332, select ? 274 : 260);
  if (name === 'glass-search-basic') {
    await advance(480);
    await page.keyboard.type('a');
    await sample('query', 768);
    await page.keyboard.type('l');
    await sample('prefix', 640);
    return;
  }
  await sample('opening', 128);
  await sample('growing', 144);
  await sample('open', 688);
  if (select) {
    await click(315, 388);
    await sample('picked', 624);
    await click(332, 274);
    await sample('reopening', 112);
    await sample('reopened', 896);
  }
  if (name === 'glass-sweep-basic') {
    await sample('strike', 656);
    await sample('wave', 416);
  } else {
    await page.keyboard.press('Escape');
    await sample('closing', 80);
  }
}

const LOCALE = 'en-US';
const TIMEZONE_ID = 'UTC';
const STRICT_READINESS = process.env.STRICT_READINESS === '1' || process.env.REQUIRE_GLASS_READY === '1';
const REQUIRE_FLUTTER_SHADER_PROOF = process.env.REQUIRE_FLUTTER_SHADER_PROOF === '1';
const READY_TIMEOUT_MS = Number(process.env.READY_TIMEOUT_MS ?? 5000);
if (!(Number.isFinite(READY_TIMEOUT_MS) && READY_TIMEOUT_MS >= 0)) {
  throw Error('READY_TIMEOUT_MS must be a nonnegative number');
}

async function probeReactReadiness(page) {
  return page.evaluate(() => {
    const c = document.createElement('canvas');
    const gl = c.getContext('webgl2');
    const dbg = gl?.getExtension('WEBGL_debug_renderer_info');
    const renderer = gl && dbg ? String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL)) : null;
    const hosts = [...document.querySelectorAll('[data-glass-host]')].filter(el => {
      const r = el.getBoundingClientRect();
      return r.width >= 2 && r.height >= 2;
    });
    const readyHosts = hosts.filter(el => el.hasAttribute('data-glass-ready'));
    const fallbackCount = document.querySelectorAll('[data-glass-fallback]').length;
    const canvasCount = document.querySelectorAll('canvas').length;
    return {
      webgl2: !!gl,
      renderer,
      isSwiftShader: renderer ? /swiftshader/i.test(renderer) : null,
      dpr: window.devicePixelRatio,
      locale: Intl.DateTimeFormat().resolvedOptions().locale,
      timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      hostCount: hosts.length,
      readyCount: readyHosts.length,
      unreadyCount: hosts.length - readyHosts.length,
      fallbackCount,
      canvasCount,
    };
  });
}

async function waitForReactReadiness(page, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  let state = await probeReactReadiness(page);
  while (state.hostCount > 0 && state.unreadyCount > 0 && Date.now() < deadline) {
    await page.waitForTimeout(100);
    state = await probeReactReadiness(page);
  }
  const status = state.hostCount > 0
    ? (state.unreadyCount === 0 ? 'ready' : 'fallback')
    : (state.canvasCount > 0 ? 'canvas-without-host-marker' : 'no-glass-host');
  return {
    rendererKind: 'react',
    status,
    fallback: status === 'fallback',
    shaderReadiness: status === 'ready' ? 'data-glass-ready' : status,
    ...state,
  };
}

async function probeFlutterReadiness(page) {
  return page.evaluate(() => {
    const pane = document.querySelector('flt-glass-pane');
    const sr = pane?.shadowRoot;
    const sceneCanvas = sr?.querySelector('flt-scene-host > flt-scene > flt-canvas-container > canvas')
      ?? sr?.querySelector('canvas');
    const canvasW = sceneCanvas?.width ?? 0;
    const canvasH = sceneCanvas?.height ?? 0;
    const canvasReady = Boolean(sceneCanvas && canvasW > 0 && canvasH > 0);
    const glCanvas = document.createElement('canvas');
    const gl = glCanvas.getContext('webgl2');
    const dbg = gl?.getExtension('WEBGL_debug_renderer_info');
    const renderer = gl && dbg ? String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL)) : null;
    const resources = performance.getEntriesByType('resource').map(e => e.name);
    const backend = resources.some(u => /skwasm/i.test(u))
      ? 'skwasm'
      : (Boolean(window.flutterCanvasKit) || resources.some(u => /canvaskit/i.test(u)))
        ? 'canvaskit-js'
        : 'unknown';
    return {
      webgl2: !!gl,
      renderer,
      isSwiftShader: renderer ? /swiftshader/i.test(renderer) : null,
      dpr: window.devicePixelRatio,
      locale: Intl.DateTimeFormat().resolvedOptions().locale,
      timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      crossOriginIsolated: Boolean(window.crossOriginIsolated),
      hasSharedArrayBuffer: typeof SharedArrayBuffer === 'function',
      hasSceneHost: Boolean(sr?.querySelector('flt-scene-host')),
      canvasReady,
      canvasW,
      canvasH,
      backend,
    };
  });
}

async function waitForFlutterReadiness(page, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  let state = await probeFlutterReadiness(page);
  while (!state.canvasReady && Date.now() < deadline) {
    await page.waitForTimeout(100);
    state = await probeFlutterReadiness(page);
  }
  return {
    rendererKind: 'flutter',
    status: state.canvasReady ? 'canvas-ready-shader-unobserved' : 'canvas-not-ready',
    fallback: null,
    shaderReadiness: 'unobserved-public-api',
    note: 'Standard Flutter web builds do not expose per-widget shader-vs-BackdropFilter fallback state to JS; DropletDiagnostics requires --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true and explicit harness wiring.',
    ...state,
  };
}

function measureImageDelta(beforePngPath, afterPngPath) {
  const { PNG } = createRequire(import.meta.url)('pngjs');
  const a = PNG.sync.read(fs.readFileSync(beforePngPath));
  const b = PNG.sync.read(fs.readFileSync(afterPngPath));
  if (a.width !== b.width || a.height !== b.height) {
    throw Error(`Size mismatch checking pixel change: ${beforePngPath}`);
  }
  let changedPixels = 0;
  const totalPixels = a.width * a.height;
  for (let i = 0; i < a.data.length; i += 4) {
    if (a.data[i] !== b.data[i] || a.data[i + 1] !== b.data[i + 1] || a.data[i + 2] !== b.data[i + 2]) {
      changedPixels++;
    }
  }
  return { pixelsChanged: changedPixels > 0, changedPixels, totalPixels };
}

async function runNewSixMotionRecipe(page, name, shot, width, height) {
  if (width !== NEW_SIX_VIEWPORT.width || height !== NEW_SIX_VIEWPORT.height) {
    throw Error(`NEW6 gesture for ${name} requires viewport ${NEW_SIX_VIEWPORT.width}x${NEW_SIX_VIEWPORT.height}`);
  }
  const recipe = NEW_SIX_RECIPES[name];
  if (recipe.kind === 'drag') {
    await page.mouse.move(recipe.start[0], recipe.start[1]);
    await page.mouse.down();
    await page.mouse.move(recipe.end[0], recipe.end[1], { steps: 6 });
    await advanceClock(page, recipe.holdMs);
    const heldId = await shot('-held');
    await page.mouse.up();
    await page.mouse.move(10, 10);
    await advanceClock(page, recipe.releaseMs);
    const settledId = await shot('-settled');
    return [heldId, settledId];
  }
  if (recipe.kind === 'click') {
    await page.mouse.click(recipe.point[0], recipe.point[1]);
    await page.mouse.move(10, 10);
    await advanceClock(page, recipe.settleMs);
    return [await shot('-' + recipe.phase)];
  }
  if (recipe.kind === 'multi-click') {
    const ids = [];
    for (const step of recipe.steps) {
      await page.mouse.click(step.point[0], step.point[1]);
      await page.mouse.move(10, 10);
      await advanceClock(page, step.settleMs);
      ids.push(await shot('-' + step.phase));
    }
    return ids;
  }
  if (recipe.kind === 'select-search') {
    await page.mouse.click(recipe.point[0], recipe.point[1]);
    await page.mouse.move(10, 10);
    await advanceClock(page, recipe.openMs);
    const openId = await shot('-open');
    await page.keyboard.type(recipe.query);
    await advanceClock(page, recipe.queryMs);
    const queryId = await shot('-query');
    await page.keyboard.press('Escape');
    await advanceClock(page, recipe.closeMs);
    const closeId = await shot('-escape');
    return [openId, queryId, closeId];
  }
  throw Error(`Unknown NEW6 recipe kind: ${recipe.kind}`);
}

const trace = Number(process.env.TRACE_MS ?? 0);
const hover = process.env.HOVER === '1';
const width = Number(process.env.STAGE_WIDTH ?? 680);
const dpr = Number(process.env.STAGE_DPR ?? 1);
if (![393, 680].includes(width) || ![1, 2].includes(dpr)) {
  throw Error('Use 393 or 680 CSS pixels and DPR 1 or 2');
}
if ((hover && trace) || ((width !== 680 || dpr !== 1) &&
    (trace || process.env.MOTION === '1' || process.env.STATES === '1' ||
      process.env.DIFF === '1' || process.env.MAX_TILE_ERROR != null))) {
  throw Error('Use matched static or hover captures at custom sizes');
}
if (process.env.TRACE_CLOSE && !['pointer','escape'].includes(process.env.TRACE_CLOSE)) {
  throw Error('TRACE_CLOSE must be pointer or escape');
}
const traceEnd = Number(process.env.TRACE_END ?? 6000);
if (!Number.isInteger(trace) || trace < 0 || trace % 16 || !Number.isInteger(traceEnd) || traceEnd <= 0) {
  throw Error('TRACE_MS must be a multiple of 16 and TRACE_END a positive integer');
}
const timingLimit = Number(process.env.MAX_TIMING_MS ?? Infinity);
const motionLimit = Number(process.env.MAX_MOTION_ERROR ?? 1);
if (!(timingLimit >= 0 && motionLimit >= 0 && motionLimit <= 1)) {
  throw Error('Expected nonnegative MAX_TIMING_MS and MAX_MOTION_ERROR in [0,1]');
}
if (!trace && (process.env.MAX_TIMING_MS != null || process.env.MAX_MOTION_ERROR != null)) {
  throw Error('Motion thresholds require TRACE_MS');
}
if (process.env.REUSE_BUILDS !== '1') build();
else if (process.env.REBUILD_FLUTTER === '1') {
  // git consumes only the archive header. A file descriptor avoids EPIPE
  // when Node attempts to stream the remaining archive into a closed pipe.
  const archiveFd = fs.openSync(join(out,'upstream.tar'), 'r');
  let archived;
  try {
    archived = execFileSync('git', ['get-tar-commit-id'], {
      stdio:[archiveFd, 'pipe', 'pipe'], encoding:'utf8',
    }).trim();
  } finally { fs.closeSync(archiveFd); }
  if (archived !== pin) throw Error('The retained source build has a different pin');
  buildFlutter(JSON.parse(fs.readFileSync(join(out,'names.json'))));
}
// Build immutable benchmark inputs without starting another capture session.
if (process.env.BUILD_ONLY === '1') process.exit(0);
const names = JSON.parse(fs.readFileSync(join(out,'names.json'))).filter(n => n.match(pattern));
if (!names.length) throw Error('No demos matched');
if (trace && names.some(n => !states.has(n) && !gestures[n] && !Object.hasOwn(NEW_SIX_RECIPES, n))) {
  throw Error('Select only demos with a motion recipe');
}
// Coarse virtual steps let static audits cover all demos on software GPUs.
// Keep this output separate. Skipping frames changes spring trajectories.
const survey = process.env.SURVEY === '1';
if (survey && (trace || hover || process.env.STATES === '1' || process.env.MOTION === '1')) {
  throw Error('SURVEY is only for static comparisons');
}
const suffix = (survey ? '-survey' : '') + (hover ? '-hover' : '') +
  (width === 680 && dpr === 1 ? '' : '-' + width + '-' + dpr + 'x');
const images = join(out, trace ? theme + '-motion' : theme + suffix);
fs.mkdirSync(images, {recursive:true});
const captured = new Set();
const timelines = new Map();
const readinessRecords = {};
const motionChanges = {};
const captureMeta = {
  pin,demos:names,theme,viewport:{width,height:520},dpr,locale:LOCALE,timezoneId:TIMEZONE_ID,
  hover,warmupMs:2400 + extraWarmupMs,extraWarmupMs,clockStepMs:survey ? 400 : 16,
  traceIntervalMs:trace,traceEndMs:traceEnd,densePhaseOnsetMs:128,
  strictReadiness:STRICT_READINESS,requireFlutterShaderProof:REQUIRE_FLUTTER_SHADER_PROOF,
  readyTimeoutMs:READY_TIMEOUT_MS,
  coopCoepHeaders:false,
  flutterBackendExpected:'canvaskit-js',
  fontStrategy:'bundled-local-ttf-copied-into-react-public',
  readinessPolicy:{
    react:'Check visible [data-glass-host] elements for [data-glass-ready]; record fallback or non-host status without blocking forever.',
    flutter:'Check flt-glass-pane shadowRoot canvas backing store and loaded backend script; per-widget shader-vs-BackdropFilter fallback is unobserved via public JS API in standard builds.',
  },
  flutterMainSha256:sha(fs.readFileSync(join(flutter,'main.dart.js'))),
  sourceIndexSha256:sha(fs.readFileSync(join(react,'dist/index.html'))),
  driverSha256:sha(fs.readFileSync(import.meta.filename)),
  motionDriverSha256:sha(fs.readFileSync('tool/gallery_motion.mjs')),
  flutterBuild:fs.existsSync(join(out,'flutter-build.json'))
      ? JSON.parse(fs.readFileSync(join(out,'flutter-build.json'))) : null,
};
fs.writeFileSync(join(images,'capture.json'),JSON.stringify(captureMeta,null,2));
// Reuse only the React half of a static capture of exactly the same build.
// A new demo still gets a fresh reference capture.
const referenceImages = process.env.REFERENCE_IMAGES;
let cachedNames = new Set();
if (referenceImages) {
  if (trace || hover || process.env.MOTION === '1' || process.env.STATES === '1') {
    throw Error('REFERENCE_IMAGES is only for static comparisons');
  }
  const prior = JSON.parse(fs.readFileSync(join(referenceImages,'capture.json')));
  const current = captureMeta;
  for (const key of ['pin','theme','dpr','viewport','hover','warmupMs','clockStepMs',
                     'traceIntervalMs','sourceIndexSha256','motionDriverSha256']) {
    if (JSON.stringify(prior[key]) !== JSON.stringify(current[key])) {
      throw Error('Incompatible reference capture: ' + key);
    }
  }
  for (const key of ['locale','timezoneId']) {
    if (prior[key] != null && prior[key] !== current[key]) {
      throw Error('Incompatible reference capture: ' + key);
    }
  }
  cachedNames = new Set(prior.demos);
}
const browser = await chromium.launch({executablePath:process.env.CHROMIUM,
  args:['--enable-unsafe-swiftshader','--enable-webgl','--ignore-gpu-blocklist']});
const browserVersion = browser.version();
try {
  for (const name of names) {
    for (const [key, root] of [['r',join(react,'dist')],['f',flutter]]) {
      if (key === 'r' && cachedNames.has(name)) {
        const file = name + '-r.png';
        fs.copyFileSync(join(referenceImages,file),join(images,file));
        console.log('reused reference', name);
        continue;
      }
      const server = await serve(root);
      try {
        console.log(key, name);
        const page = await browser.newPage({
          viewport:{width,height:520},
          deviceScaleFactor:dpr,
          colorScheme:theme,
          locale:LOCALE,
          timezoneId:TIMEZONE_ID,
        });
        page.on('pageerror', e => { console.error(e); process.exitCode = 1; });
        const controlled = true;
        const startTime = Date.UTC(2026, 0, 1);
        if (controlled) {
          // Freeze before app startup. Advancing 60 s after startup gives
          // Flutter's ticker an offset that compositor-frozen CSS never sees.
          await prepareMotionClock(page,startTime);
        }
        try {
          await page.goto('http://127.0.0.1:' + server.address().port + '/?demo=' + name);
          await page.waitForSelector(key === 'r' ? '#root > *' : 'flt-glass-pane', {state:'attached'});
          await page.evaluate(() => document.fonts.ready);
          await page.waitForTimeout(850);
          const shot = async (suffix='') => {
            await page.screenshot({path:join(images,name+suffix+'-'+key+'.png')});
            captured.add(name + suffix);
            return name + suffix;
          };
          if (controlled) {
            await freezeAnimations(page);
            // Both renderers finish their entrance on the same clock before
            // frame zero. CSS and JS run together, including animated scenes.
            if (survey) {
              for (let step = 0; step < 6; step++) {
                await page.clock.fastForward(400);
                await page.evaluate(() => window.syncMotion());
              }
            } else {
              await advanceClock(page,2400);
            }
          }
          if (extraWarmupMs) await advanceClock(page, extraWarmupMs);
          const readiness = key === 'r'
            ? await waitForReactReadiness(page, READY_TIMEOUT_MS)
            : await waitForFlutterReadiness(page, READY_TIMEOUT_MS);
          readinessRecords[name + ':' + key] = readiness;
          if (STRICT_READINESS) {
            if (key === 'r' && (readiness.status === 'fallback' || !readiness.webgl2)) {
              console.error(`Strict readiness failed for react ${name}:`, readiness);
              process.exitCode = 1;
            }
            if (key === 'f' && (!readiness.canvasReady || !readiness.webgl2)) {
              console.error(`Strict readiness failed for flutter ${name}:`, readiness);
              process.exitCode = 1;
            }
          }
          if (REQUIRE_FLUTTER_SHADER_PROOF && key === 'f') {
            console.error(`Flutter shader-vs-fallback proof requested for ${name}, but public JS API does not expose it.`);
            process.exitCode = 1;
          }
          if (trace) {
            const frames = await traceMotion(page, name, gestures[name], shot, trace, traceEnd, {viewport:{width,height:520}});
            timelines.set(name + key, frames);
            fs.writeFileSync(join(images,name+'-'+key+'.json'), JSON.stringify(frames));
            continue;
          }
          const baseId = await shot();
          if (hover) {
            await page.mouse.move(width / 2, 260);
            await advanceClock(page, 320);
            await shot('-hover');
            await page.mouse.move(2, 2);
            await advanceClock(page, 960);
            await shot('-exit');
            continue;
          }
          if (process.env.STATES === '1' && states.has(name)) {
            await sampleStates(page, name, shot);
            continue;
          }
          if (process.env.MOTION !== '1') continue;
          if (Object.hasOwn(NEW_SIX_RECIPES, name)) {
            const stepIds = await runNewSixMotionRecipe(page, name, shot, width, 520);
            const basePath = join(images, baseId + '-' + key + '.png');
            motionChanges[name + ':' + key] = stepIds.map(id => ({
              id,
              ...measureImageDelta(basePath, join(images, id + '-' + key + '.png')),
            }));
            continue;
          }
          if (!gestures[name]) continue;
          const [x,y,end] = gestures[name];
          await page.mouse.move(x,y);
          await page.mouse.down();
          if (end) await page.mouse.move(end,y,{steps:6});
          await advanceClock(page,260);
          await shot('-held');
          await page.mouse.up();
          await page.mouse.move(10,10);
          let elapsed = 0;
          for (const ms of [120,750,...(name.startsWith('glass-toast-') ? [1700] : []),...(name.includes('action') ? [1800,2950] : [])]) {
            await advanceClock(page,ms-elapsed);
            elapsed=ms;
            await shot('-'+ms);
            console.log('controlled release ms', ms);
          }
        } finally {
          await detachCdpSession(page);
          await page.close();
        }
      } finally { server.close(); }
    }
  }
} finally { await browser.close(); }
const readinessValues = Object.values(readinessRecords);
const runtimeCapabilities = {
  browserVersion,
  locale: LOCALE,
  timezoneId: TIMEZONE_ID,
  dpr,
  webgl2Observed: readinessValues.some(r => r.webgl2),
  webglRenderers: [...new Set(readinessValues.map(r => r.renderer).filter(Boolean))],
  isSwiftShader: readinessValues.some(r => r.isSwiftShader === true) ? true
    : readinessValues.every(r => r.isSwiftShader === false) && readinessValues.length > 0 ? false : null,
  flutterBackendsObserved: [...new Set(readinessValues.filter(r => r.rendererKind === 'flutter').map(r => r.backend))],
};
const readinessSummary = {
  total: readinessValues.length,
  reactReady: readinessValues.filter(r => r.rendererKind === 'react' && r.status === 'ready').length,
  reactFallback: readinessValues.filter(r => r.rendererKind === 'react' && r.status === 'fallback').length,
  reactCanvasWithoutHostMarker: readinessValues.filter(r => r.rendererKind === 'react' && r.status === 'canvas-without-host-marker').length,
  reactNoGlassHost: readinessValues.filter(r => r.rendererKind === 'react' && r.status === 'no-glass-host').length,
  flutterCanvasReadyShaderUnobserved: readinessValues.filter(r => r.rendererKind === 'flutter' && r.status === 'canvas-ready-shader-unobserved').length,
  flutterCanvasNotReady: readinessValues.filter(r => r.rendererKind === 'flutter' && r.status === 'canvas-not-ready').length,
};
fs.writeFileSync(join(images,'readiness.json'), JSON.stringify({
  runtimeCapabilities,
  readinessSummary,
  records: readinessRecords,
  motionChanges,
}, null, 2));
fs.writeFileSync(join(images,'capture.json'), JSON.stringify({
  ...captureMeta,
  runtimeCapabilities,
  readinessSummary,
}, null, 2));

// Open the local sheet at native scale or narrow the window for an overview.
const pairs = [...captured];
// A small misplaced icon barely affects a full-stage average. Downsample
// absolute differences into 40px squares, retaining the worst location.
if (process.env.DIFF === '1' || process.env.MAX_TILE_ERROR != null) {
  const limit = Number(process.env.MAX_TILE_ERROR ?? 255);
  if (!(limit >= 0 && limit <= 255)) throw Error('MAX_TILE_ERROR must be in [0,255]');
  const report = pairs.map(id => {
    const bytes = execFileSync('magick', [
      join(images,id+'-r.png'), join(images,id+'-f.png'),
      '-compose','difference','-composite','-alpha','off',
      '-scale','17x13!', '-depth','16','-endian','MSB','rgb:-',
    ]);
    if (bytes.length !== 17 * 13 * 6) throw Error('Unexpected diff size');
    const tiles = Array.from({length:17*13}, (_, i) =>
      (bytes.readUInt16BE(i*6) + bytes.readUInt16BE(i*6+2) + bytes.readUInt16BE(i*6+4)) / (3*257));
    const peak = Math.max(...tiles);
    const index = tiles.indexOf(peak);
    if (peak > limit) process.exitCode = 1;
    return {id, mean:tiles.reduce((a,b) => a+b) / tiles.length, peak,
      x:index % 17 * 40, y:Math.floor(index / 17) * 40};
  }).sort((a,b) => b.peak - a.peak);
  fs.writeFileSync(join(images,'differences.json'), JSON.stringify(report, null, 2));
  console.table(report.slice(0,10));
}
if (trace) {
  const { PNG } = createRequire(import.meta.url)('pngjs');
  const report = names.map(name => {
    const result = compareMotion(timelines.get(name+'r'), timelines.get(name+'f'),
      (id,key) => PNG.sync.read(fs.readFileSync(join(images,id+'-'+key+'.png'))));
    if (result.timingMs > timingLimit || result.motionError > motionLimit ||
        result.unresponsivePhases.length > 0) process.exitCode = 1;
    return {name, ...result};
  });
  fs.writeFileSync(join(images,'motion.json'), JSON.stringify(report, null, 2));
  console.table(report.map(({name,timingMs,motionError,energyRatio,unresponsivePhases,frames}) =>
    ({name,timingMs,motionError,energyRatio,unresponsivePhases:unresponsivePhases.join(','),frames:frames.length})));
  fs.writeFileSync(join(images,'play.html'), `<!doctype html>
<meta charset="utf-8"><title>Motion comparison</title>
<style>body{margin:auto;max-width:1360px;background:#161618;color:white;font:16px system-ui}
input{width:100%}img{width:50%}button,select{font:inherit;margin:8px}</style>
<select></select><button>Play</button><output></output><input type="range" min="0" value="0">
<div>React · ${pin.slice(0,7)} &nbsp; / &nbsp; Flutter</div><img alt="React"><img alt="Flutter">
<script>
const report = ${JSON.stringify(report)};
const select = document.querySelector('select'), slider = document.querySelector('input');
const button = document.querySelector('button');
for (const demo of report) select.add(new Option(demo.name));
let animation;
function draw() {
  const frames = report[select.selectedIndex].frames;
  slider.max = frames.length - 1;
  const frame = frames[slider.value];
  document.querySelector('output').value = frame.phase + ' · ' + frame.time + ' ms';
  document.images[0].src = frame.id + '-r.png';
  document.images[1].src = frame.id + '-f.png';
}
function stop() {
  cancelAnimationFrame(animation);
  animation = null;
  button.textContent = 'Play';
}
select.onchange = () => { stop(); slider.value = 0; draw(); };
slider.oninput = () => { stop(); draw(); };
button.onclick = () => {
  if (animation) return stop();
  const frames = report[select.selectedIndex].frames;
  if (slider.value === slider.max) slider.value = 0;
  const start = performance.now() - frames[slider.value].time;
  button.textContent = 'Pause';
  function play(now) {
    while (frames[+slider.value + 1]?.time <= now - start) slider.stepUp();
    draw();
    if (slider.value === slider.max) stop();
    else animation = requestAnimationFrame(play);
  }
  play(performance.now());
};
draw();
</script>`);
}
fs.writeFileSync(join(images,'index.html'), `<!doctype html>
<meta charset="utf-8"><title>Liquid Glass comparison</title>
<style>
body{max-width:1360px;margin:auto;font:16px system-ui;background:#161618;color:white}
header,section{display:grid;grid-template-columns:1fr 1fr;gap:2px}
header{position:sticky;top:0;background:#161618;padding:12px 0}
img{display:block;width:100%}h2{font-size:14px;font-weight:500}
</style>
<header><strong>React · ${pin.slice(0,7)}</strong><strong>Flutter</strong></header>
${pairs.map(id=>`<h2>${id}</h2><section><img loading="lazy" src="${id}-r.png" alt="React"><img loading="lazy" src="${id}-f.png" alt="Flutter"></section>`).join('\n')}`);
