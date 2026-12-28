#!/usr/bin/env node
// Honest browser cost benchmark for the archived React reference gallery and
// the Flutter web build. Real clocks only; no fake timers. See --help and the
// checked report in docs/measurements/browser-metrics-2026-12-28.md.
import { createRequire } from 'node:module';
import { createServer } from 'node:http';
import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { extname, join, resolve, sep, relative, dirname } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as fs from 'node:fs';
import os from 'node:os';

export const VIEWPORT = Object.freeze({ width: 680, height: 520 });
export const DPR = 1;
export const MIN_SAMPLE_MS = 1000;
export const MIN_REPETITIONS = 3;
export const NEW_SIX = Object.freeze([
  'glass-carousel-basic', 'glass-carousel-vertical', 'glass-select-search',
  'glass-tabs-vertical', 'glass-tab-bar-basic', 'glass-tab-bar-lens',
]);
export const READINESS = Object.freeze({
  react: 'Final readiness: second consecutive rAF timestamp when #root has a visible element child, document.fonts.ready is resolved with status "loaded", AND every [data-glass-host] element carries data-glass-ready (when no glass hosts exist this marker clause is vacuously true). mountMs separately records the first rAF where only the visible #root child + fonts gate holds. A missing glass-ready marker times out rather than timing the CSS fallback.',
  flutter: 'Final readiness: second consecutive rAF timestamp after flt-glass-pane.shadowRoot contains flt-scene-host > flt-scene > flt-canvas-container > canvas with non-zero backing-store width and height. A pre-timing non-blank canvas pixel probe and scene-host structural check fail hard if the CanvasKit canvas is missing or blank. mountMs separately records the first rAF with the scene canvas allocated.',
  caveat: 'Framework-specific milestones, not equivalent paint or user-perceived readiness. React waits for DOM mount + web fonts + glass host markers (if any); Flutter waits for scene-canvas allocation + a decoded non-blank canvas + two frames, which still does not prove every asset/font or the first presented GPU frame is complete. Both record the rAF callback timestamp relative to performance.timeOrigin.',
});
export const FLUTTER_HEAP_LIMITATION = 'CDP JSHeapUsedSize/JSHeapTotalSize count JavaScript heap only. For the Flutter dart2js build this excludes the CanvasKit WebAssembly linear memory used by the Skia engine, external/ArrayBuffer allocations, GPU buffers, raster surfaces, fonts and compositor memory. React heap likewise excludes GPU/compositor and CSS backdrop-filter surfaces.';

const DEFAULT_CHROME = join(os.homedir(), '.t3/tools/chrome-headless-shell/mac-arm64/159.0.8154.112/chrome-headless-shell');
const DEFAULT_NODE_MODULES = join(os.homedir(), '.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules');

export const DEFAULT_CONFIG = Object.freeze({
  reactDir: 'build/fidelity-02/after/react/dist',
  flutterDir: 'build/fidelity-02/after/flutter',
  outDir: 'build/fidelity-03/bench-agent',
  demos: null,
  themes: ['light', 'dark'],
  platforms: ['react', 'flutter'],
  modes: ['cold', 'warm'],
  repetitions: MIN_REPETITIONS,
  sampleMs: 1500,
  settleMs: 500,
  readyTimeoutMs: 20000,
  seed: 20261228,
  compression: 'gzip',
  chromePath: process.env.CHROME || DEFAULT_CHROME,
});

const METRIC_KEYS = [
  'TaskDuration', 'ScriptDuration', 'LayoutDuration', 'RecalcStyleDuration',
  'JSHeapUsedSize', 'JSHeapTotalSize', 'Nodes', 'Documents', 'Frames',
  'JSEventListeners', 'LayoutCount', 'RecalcStyleCount',
];
const DURATION_METRICS = new Set(['TaskDuration', 'ScriptDuration', 'LayoutDuration', 'RecalcStyleDuration']);
const CONTENT_TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8', '.wasm': 'application/wasm',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff': 'font/woff',
  '.woff2': 'font/woff2', '.txt': 'text/plain; charset=utf-8', '.map': 'application/json',
};
const COMPRESSIBLE = new Set(['.js', '.mjs', '.css', '.html', '.json', '.svg', '.txt', '.wasm', '.map', '.symbols']);
const KEY_FILE = /^(index\.html|flutter_bootstrap\.js|main\.dart\.js|version\.json|assets\/index-[^/]+\.(?:js|css)|canvaskit\/(?:chromium\/)?canvaskit\.(?:js|wasm))$/;
const CONTENTION_LOAD_FACTOR = 0.75;
const CONTENTION_LOAD_DELTA = 0.5;

export class BenchmarkArgError extends Error {}
function argError(message) { throw new BenchmarkArgError(message); }

function parseList(value, flag, allowed) {
  if (typeof value !== 'string' || !value.trim()) argError(`${flag} requires a comma-separated value`);
  const items = [...new Set(value.split(',').map(s => s.trim()).filter(Boolean))];
  if (!items.length) argError(`${flag} requires at least one value`);
  for (const item of items) {
    if (allowed && !allowed.includes(item)) {
      argError(`${flag} value "${item}" is not one of: ${allowed.join(', ')}`);
    }
  }
  return items;
}
function parseIntArg(value, flag, {min = 0, max = Number.MAX_SAFE_INTEGER} = {}) {
  if (!/^-?\d+$/.test(String(value).trim())) argError(`${flag} must be an integer (got "${value}")`);
  const n = Number(value);
  if (!Number.isSafeInteger(n)) argError(`${flag} is outside the safe integer range`);
  if (n < min || n > max) argError(`${flag} must be between ${min} and ${max} (got ${n})`);
  return n;
}

export function parseArgs(argv) {
  const cfg = {
    ...DEFAULT_CONFIG, themes: [...DEFAULT_CONFIG.themes],
    platforms: [...DEFAULT_CONFIG.platforms], modes: [...DEFAULT_CONFIG.modes],
    demos: null, help: false,
  };
  if (!Array.isArray(argv)) argError('argv must be an array');
  for (let i = 0; i < argv.length; i++) {
    const raw = argv[i];
    if (raw === '--help' || raw === '-h') { cfg.help = true; continue; }
    if (!raw.startsWith('--')) argError(`Unexpected argument "${raw}". Use --help for usage.`);
    let key = raw.slice(2), value;
    const eq = key.indexOf('=');
    if (eq >= 0) { value = key.slice(eq + 1); key = key.slice(0, eq); }
    else {
      if (i + 1 >= argv.length) argError(`Option --${key} requires a value`);
      value = argv[++i];
    }
    if (value === '') argError(`Option --${key} requires a non-empty value`);
    switch (key) {
      case 'react': cfg.reactDir = value; break;
      case 'flutter': cfg.flutterDir = value; break;
      case 'out': cfg.outDir = value; break;
      case 'demos':
        if (value === 'all') cfg.demos = null;
        else {
          const list = parseList(value, '--demos');
          for (const name of list) {
            if (!/^[a-z0-9][a-z0-9-]*$/.test(name)) argError(`--demos contains an unsafe demo name: "${name}"`);
          }
          cfg.demos = list;
        }
        break;
      case 'themes': cfg.themes = parseList(value, '--themes', ['light', 'dark']); break;
      case 'platforms': cfg.platforms = parseList(value, '--platforms', ['react', 'flutter']); break;
      case 'modes': cfg.modes = parseList(value, '--modes', ['cold', 'warm']); break;
      case 'repetitions': cfg.repetitions = parseIntArg(value, '--repetitions', {min: MIN_REPETITIONS}); break;
      case 'sample-ms': cfg.sampleMs = parseIntArg(value, '--sample-ms', {min: MIN_SAMPLE_MS}); break;
      case 'settle-ms': cfg.settleMs = parseIntArg(value, '--settle-ms', {min: 0}); break;
      case 'ready-timeout-ms': cfg.readyTimeoutMs = parseIntArg(value, '--ready-timeout-ms', {min: 1000}); break;
      case 'seed': cfg.seed = parseIntArg(value, '--seed', {min: 0, max: 0xffffffff}); break;
      case 'compression':
        if (!['gzip', 'identity'].includes(value)) argError('--compression must be gzip or identity');
        cfg.compression = value; break;
      case 'chrome': cfg.chromePath = value; break;
      default: argError(`Unknown option --${key}. Use --help for usage.`);
    }
  }
  if (cfg.sampleMs < MIN_SAMPLE_MS) argError(`--sample-ms must be at least ${MIN_SAMPLE_MS} ms`);
  if (cfg.repetitions < MIN_REPETITIONS) argError(`--repetitions must be at least ${MIN_REPETITIONS}`);
  return cfg;
}

export const USAGE = `Usage: node tool/benchmark_gallery.mjs [options]

Measures the archived React reference build and the Flutter web build in one
headless Chrome at ${VIEWPORT.width}x${VIEWPORT.height}, DPR ${DPR}, light and dark.

Options:
  --react DIR            React dist directory (default ${DEFAULT_CONFIG.reactDir})
  --flutter DIR          Flutter web directory (default ${DEFAULT_CONFIG.flutterDir})
  --out DIR              Output directory for raw.json and summary.md
  --demos all|a,b,c      Demo names (default all names found in the React bundle)
  --themes light,dark    Color schemes (default both)
  --platforms react,flutter
  --modes cold,warm      Startup modes (default both)
  --repetitions N        Integer >= ${MIN_REPETITIONS} (default ${MIN_REPETITIONS})
  --sample-ms N          Passive and interaction window each, integer >= ${MIN_SAMPLE_MS} (default 1500)
  --settle-ms N          Quiet wait after load before passive window (default 500)
  --ready-timeout-ms N   Navigation/readiness timeout (default 20000)
  --seed N               Seed for the recorded interleaved task order
  --compression gzip|identity  Static-server transfer encoding (default gzip)
  --chrome PATH          Chrome/headless-shell executable
  -h, --help             Show this help
`;

// ---------- path safety and static server ----------
export function resolveSafePath(root, urlPath) {
  const rootResolved = resolve(root);
  if (typeof urlPath !== 'string' || !urlPath.startsWith('/')) return null;
  if (urlPath.includes('\0') || urlPath.includes('\\')) return null;
  let decoded;
  try { decoded = decodeURIComponent(urlPath); } catch { return null; }
  if (decoded.includes('\0') || decoded.includes('\\')) return null;
  const segments = decoded.split('/').filter(s => s.length);
  if (segments.some(s => s === '..')) return null;
  const relPath = segments.length ? segments.join('/') : 'index.html';
  const candidate = resolve(rootResolved, relPath);
  if (candidate !== rootResolved && !candidate.startsWith(rootResolved + sep)) return null;
  let realRoot, realFile;
  try { realRoot = fs.realpathSync(rootResolved); realFile = fs.realpathSync(candidate); } catch { return null; }
  if (realFile !== realRoot && !realFile.startsWith(realRoot + sep)) return null;
  let stat;
  try { stat = fs.statSync(realFile); } catch { return null; }
  if (!stat.isFile()) return null;
  return { file: realFile, relative: relative(realRoot, realFile).split(sep).join('/'), size: stat.size };
}

export async function createStaticServer(root, { compression = 'gzip' } = {}) {
  if (!['gzip', 'identity'].includes(compression)) throw Error('compression must be gzip or identity');
  const rootDir = fs.realpathSync(resolve(root));
  const gzipCache = new Map();
  const served = new Map();
  const noteServed = (found, encodedBytes, encoding) => {
    const prior = served.get(found.relative);
    const entry = prior ?? { relative: found.relative, rawBytes: found.size, encodedBytes: null, encoding: 'identity' };
    entry.encodedBytes = encodedBytes;
    entry.encoding = encoding;
    served.set(found.relative, entry);
  };
  const server = createServer((req, res) => {
    if (!['GET', 'HEAD'].includes(req.method)) {
      res.writeHead(405, { Allow: 'GET, HEAD', 'Content-Type': 'text/plain; charset=utf-8' }).end('Method not allowed');
      return;
    }
    let pathname;
    try { pathname = new URL(req.url, 'http://127.0.0.1').pathname; } catch {
      res.writeHead(400, { 'Content-Type': 'text/plain; charset=utf-8' }).end('Bad request'); return;
    }
    const found = resolveSafePath(rootDir, pathname);
    if (!found) {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' }).end('Not found');
      return;
    }
    const headers = {
      'Content-Type': CONTENT_TYPES[extname(found.file).toLowerCase()] ?? 'application/octet-stream',
      'Cache-Control': 'public, max-age=31536000',
      'X-Content-Type-Options': 'nosniff',
    };
    const wantsGzip = compression === 'gzip' && COMPRESSIBLE.has(extname(found.file).toLowerCase())
      && /\bgzip\b/.test(String(req.headers['accept-encoding'] ?? ''));
    if (wantsGzip) {
      let body = gzipCache.get(found.file);
      if (!body) {
        body = gzipSync(fs.readFileSync(found.file), { level: 6 });
        gzipCache.set(found.file, body);
      }
      headers['Content-Encoding'] = 'gzip';
      headers['Vary'] = 'Accept-Encoding';
      headers['Content-Length'] = body.length;
      noteServed(found, body.length, 'gzip');
      res.writeHead(200, headers);
      res.end(req.method === 'HEAD' ? undefined : body);
      return;
    }
    headers['Content-Length'] = found.size;
    noteServed(found, found.size, 'identity');
    res.writeHead(200, headers);
    if (req.method === 'HEAD') { res.end(); return; }
    fs.createReadStream(found.file).pipe(res);
  });
  await new Promise((resolvePromise, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolvePromise);
  });
  const port = server.address().port;
  return {
    server, port, url: `http://127.0.0.1:${port}`, root: rootDir, served,
    close: () => new Promise(r => server.close(() => r())),
  };
}

// ---------- statistics ----------
export function percentile(sortedValues, p) {
  if (!Array.isArray(sortedValues) || !sortedValues.length) return null;
  if (!(p >= 0 && p <= 100)) throw Error('percentile must be in [0,100]');
  const rank = (p / 100) * (sortedValues.length - 1);
  const lo = Math.floor(rank), hi = Math.ceil(rank);
  return sortedValues[lo] + (sortedValues[hi] - sortedValues[lo]) * (rank - lo);
}

export function frameStats(timestamps, { budgetMs = 16.67 } = {}) {
  if (!Array.isArray(timestamps)) throw Error('frame timestamps must be an array');
  const frames = timestamps.filter(Number.isFinite);
  const intervals = [];
  for (let i = 1; i < frames.length; i++) {
    const d = frames[i] - frames[i - 1];
    if (d > 0) intervals.push(d);
  }
  const sorted = intervals.slice().sort((a, b) => a - b);
  const sum = sorted.reduce((a, b) => a + b, 0);
  const windowMs = frames.length > 1 && Number.isFinite(frames[0]) ? frames[frames.length - 1] - frames[0] : 0;
  return {
    frames: frames.length,
    intervals: intervals.length,
    windowMs,
    meanIntervalMs: sorted.length ? sum / sorted.length : null,
    p50Ms: percentile(sorted, 50),
    p95Ms: percentile(sorted, 95),
    p99Ms: percentile(sorted, 99),
    minMs: sorted.length ? sorted[0] : null,
    maxMs: sorted.length ? sorted[sorted.length - 1] : null,
    over16_67ms: sorted.filter(d => d > budgetMs).length,
    budgetMs,
    fps: windowMs > 0 ? (frames.length - 1) * 1000 / windowMs : null,
    interpolation: 'linear (R-7 / Excel PERCENTILE.INC) over consecutive rAF callback intervals',
  };
}

export function deltaMetrics(before = {}, after = {}, keys = METRIC_KEYS) {
  const deltas = {};
  for (const key of keys) {
    const a = Number(before?.[key]), b = Number(after?.[key]);
    deltas[key] = Number.isFinite(a) && Number.isFinite(b) ? b - a : null;
  }
  return deltas;
}

export function median(values) {
  const clean = values.filter(v => Number.isFinite(v)).sort((a, b) => a - b);
  if (!clean.length) return null;
  const mid = Math.floor(clean.length / 2);
  return clean.length % 2 ? clean[mid] : (clean[mid - 1] + clean[mid]) / 2;
}

export function iqr(values) {
  const clean = values.filter(v => Number.isFinite(v)).sort((a, b) => a - b);
  if (!clean.length) return null;
  return percentile(clean, 75) - percentile(clean, 25);
}

// ---------- seeded schedule ----------
export function seededRandom(seed) {
  let state = (Number(seed) >>> 0) || 1;
  return () => {
    state = (state + 0x6D2B79F5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function makeSchedule({ demos, themes, platforms, modes, repetitions, seed }) {
  if (!Array.isArray(demos) || !demos.length) throw Error('schedule requires at least one demo');
  if (!Number.isInteger(repetitions) || repetitions < 1) throw Error('schedule repetitions must be positive');
  const random = seededRandom(seed);
  const pairs = [];
  for (const demo of demos) for (const theme of themes) pairs.push({ demo, theme });
  for (let i = pairs.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [pairs[i], pairs[j]] = [pairs[j], pairs[i]];
  }
  const tasks = [];
  // Each demo/theme round contains one cold+warm pair per platform. Platform
  // order alternates R->F / F->R across repetitions (seeded by seed parity),
  // and cold/warm order alternates within each platform pair.
  for (let repetition = 1; repetition <= repetitions; repetition++) {
    for (const { demo, theme } of pairs) {
      const platformOrder = ((repetition + Number(seed)) % 2 === 0 ? ['react', 'flutter'] : ['flutter', 'react'])
        .filter(p => platforms.includes(p));
      for (const platform of platformOrder) {
        const modeOrder = ((repetition + (platform === 'react' ? 0 : 1)) % 2 === 0 ? modes : [...modes].reverse());
        for (const mode of modeOrder) tasks.push({ demo, theme, platform, mode, repetition });
      }
    }
  }
  return tasks.map((task, index) => ({ order: index + 1, ...task }));
}

// ---------- artifacts ----------
function walkFiles(root) {
  const files = [];
  const visit = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) visit(full);
      else if (entry.isFile()) files.push(full);
    }
  };
  visit(root);
  return files;
}

export function discoverDemoNames(reactRoot) {
  const names = new Set();
  const regex = /\.\/docs\/demos\/([^"'`\s]+?)\.tsx/g;
  for (const file of walkFiles(reactRoot)) {
    if (!/\.(?:js|mjs)$/.test(file)) continue;
    const text = fs.readFileSync(file, 'utf8');
    for (const match of text.matchAll(regex)) names.add(match[1]);
  }
  return [...names].sort();
}

export function inspectFlutterArtifact(flutterRoot) {
  const hasJs = fs.existsSync(join(flutterRoot, 'main.dart.js'));
  const hasWasm = fs.existsSync(join(flutterRoot, 'main.dart.wasm'));
  const compileTarget = hasJs ? 'dart2js' : hasWasm ? 'dart2wasm' : 'unknown';
  let renderer = 'unknown';
  try {
    const bootstrap = fs.readFileSync(join(flutterRoot, 'flutter_bootstrap.js'), 'utf8');
    renderer = bootstrap.match(/"renderer"\s*:\s*"([^"]+)"/)?.[1]
      ?? (bootstrap.includes('skwasm') ? 'skwasm-configured' : 'unknown');
  } catch { /* leave unknown */ }
  const label = `Flutter dart2js (${renderer === 'canvaskit' ? 'CanvasKit' : renderer} renderer)`;
  return {
    compileTarget, renderer, label,
    note: 'Flutter artifact is a dart2js JavaScript compilation, not a Wasm-compiled Flutter build. CanvasKit uses a bundled WebAssembly engine; its linear memory is not part of JS heap metrics.',
  };
}

export function hashArtifact(root) {
  const rootDir = fs.realpathSync(resolve(root));
  const files = walkFiles(rootDir);
  const tree = createHash('sha256');
  const keyFiles = {};
  let rawBytes = 0;
  for (const file of files) {
    const rel = relative(rootDir, file).split(sep).join('/');
    const bytes = fs.readFileSync(file);
    rawBytes += bytes.length;
    tree.update(rel); tree.update('\0'); tree.update(String(bytes.length)); tree.update('\0'); tree.update(bytes);
    if (KEY_FILE.test(rel)) keyFiles[rel] = createHash('sha256').update(bytes).digest('hex');
  }
  return { path: rootDir, fileCount: files.length, rawBytes, treeSha256: tree.digest('hex'), keyFiles };
}

function servedSummary(servedMap) {
  const files = [...servedMap.values()].sort((a, b) => a.relative.localeCompare(b.relative));
  return {
    fileCount: files.length,
    rawBytes: files.reduce((a, b) => a + b.rawBytes, 0),
    transferredBytesWithServerCompression: files.reduce((a, b) => a + (b.encodedBytes ?? b.rawBytes), 0),
    files,
  };
}

// ---------- in-page probe (real rAF clock, no fake timers) ----------
/* c8 ignore start -- runs inside Chromium */
function initProbe(platform) {
  const state = { mountAt: null, readyAt: null, startedAt: null, collecting: false, frames: [], probeErrors: [] };
  let fontsSettled = false;
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => { fontsSettled = true; }, () => { fontsSettled = true; });
  } else fontsSettled = true;
  const reactReady = () => {
    const root = document.getElementById('root');
    const child = root && root.firstElementChild;
    if (!child || !fontsSettled || !(document.fonts && document.fonts.status === 'loaded')) return false;
    const box = child.getBoundingClientRect();
    return box.width > 0 && box.height > 0;
  };
  const flutterReady = () => {
    const pane = document.querySelector('flt-glass-pane');
    const shadow = pane && pane.shadowRoot;
    const canvas = shadow && shadow.querySelector('flt-scene-host flt-scene flt-canvas-container canvas');
    return !!(canvas && canvas.width > 0 && canvas.height > 0);
  };
  const check = platform === 'react' ? reactReady : flutterReady;
  const glassReady = () => {
    const hosts = document.querySelectorAll('[data-glass-host]');
    for (const host of hosts) if (!host.hasAttribute('data-glass-ready')) return false;
    return true;
  };
  const finalCheck = platform === 'react' ? glassReady : () => true;
  let candidateAt = null;
  const glassCounts = () => {
    const hosts = document.querySelectorAll('[data-glass-host]');
    let ready = 0;
    for (const host of hosts) if (host.hasAttribute('data-glass-ready')) ready++;
    return { glassHosts: hosts.length, glassReadyHosts: ready };
  };
  const tick = (t) => {
    let base = false;
    try { base = check(); } catch (e) { state.probeErrors.push(String(e)); }
    if (state.mountAt == null && base) state.mountAt = t;
    if (state.readyAt == null && base) {
      let fin = false;
      try { fin = finalCheck(); } catch (e) { state.probeErrors.push(String(e)); }
      if (fin) {
        // Require two consecutive passing frames so timing starts after the
        // readiness condition has held across a real frame boundary.
        if (candidateAt == null) candidateAt = t;
        else state.readyAt = t;
      } else candidateAt = null;
    } else if (state.readyAt == null) candidateAt = null;
    if (state.collecting) state.frames.push(t);
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
  window.__bench = {
    get readyAt() { return state.readyAt; },
    snapshot() {
      const pane = document.querySelector('flt-glass-pane');
      const canvas = pane && pane.shadowRoot && pane.shadowRoot.querySelector('flt-scene-host flt-scene flt-canvas-container canvas');
      return {
        mountAt: state.mountAt, readyAt: state.readyAt, now: performance.now(), readyState: document.readyState,
        fontsStatus: document.fonts ? document.fonts.status : 'unsupported',
        fontsSettled, probeErrors: state.probeErrors.slice(),
        reactRootChildren: document.querySelector('#root')?.children.length ?? 0,
        flutterCanvas: canvas ? { width: canvas.width, height: canvas.height } : null,
        ...glassCounts(),
      };
    },
    start() { state.frames = []; state.collecting = true; return performance.now(); },
    stop() {
      state.collecting = false;
      return { frames: state.frames.slice(), stoppedAt: performance.now() };
    },
  };
}
/* c8 ignore stop */

// ---------- interaction recipes ----------
const RECIPES = {
  'carousel-horizontal-drag': {
    description: 'Real pointer drag on the centre carousel slide: (445,190) -> (225,190), then release.',
    kind: 'drag', from: [445, 190], to: [225, 190], steps: 12,
  },
  'carousel-vertical-drag': {
    description: 'Real pointer drag on the centre vertical carousel slide: (340,320) -> (340,170), then release.',
    kind: 'drag', from: [340, 320], to: [340, 170], steps: 12,
  },
  'select-search-popover': {
    description: 'Real pointer sequence: open city popover (340,92), focus its search field (340,154), dismiss outside (560,430), reopen (340,92).',
    kind: 'clicks', points: [[340, 92], [340, 154], [560, 430], [340, 92]],
  },
  'tabs-vertical-clicks': {
    description: 'Real pointer clicks down the vertical segmented track at y=194, 238, 283, 327 (x=237).',
    kind: 'clicks', points: [[237, 194], [237, 238], [237, 283], [237, 327]],
  },
  'tab-bar-basic-clicks': {
    description: 'Real pointer clicks across the floating tab bar at (205,252), (300,252), (388,252), (476,252).',
    kind: 'clicks', points: [[205, 252], [300, 252], [388, 252], [476, 252]],
  },
  'tab-bar-lens-clicks': {
    description: 'Real pointer clicks across both bars: top (300,192),(388,192); bottom (300,312),(476,312).',
    kind: 'clicks', points: [[300, 192], [388, 192], [300, 312], [476, 312]],
  },
  'generic-pointer-sweep': {
    description: 'Generic matched real pointer sweep across the stage centre with a drag and a click; no demo-specific control target.',
    kind: 'generic',
  },
};
const DEMO_RECIPES = {
  'glass-carousel-basic': 'carousel-horizontal-drag',
  'glass-carousel-vertical': 'carousel-vertical-drag',
  'glass-select-search': 'select-search-popover',
  'glass-tabs-vertical': 'tabs-vertical-clicks',
  'glass-tab-bar-basic': 'tab-bar-basic-clicks',
  'glass-tab-bar-lens': 'tab-bar-lens-clicks',
};

export function interactionPlan(demo, durationMs) {
  const id = DEMO_RECIPES[demo] ?? 'generic-pointer-sweep';
  const recipe = RECIPES[id];
  const span = durationMs;
  const steps = [];
  const add = (fraction, action, x, y) => steps.push({ atMs: Math.round(span * fraction), action, x, y });
  if (recipe.kind === 'drag') {
    add(0.02, 'move', ...recipe.from);
    add(0.06, 'down', ...recipe.from);
    for (let i = 1; i <= recipe.steps; i++) {
      const f = i / recipe.steps;
      add(0.08 + 0.72 * f, 'move',
        Math.round(recipe.from[0] + (recipe.to[0] - recipe.from[0]) * f),
        Math.round(recipe.from[1] + (recipe.to[1] - recipe.from[1]) * f));
    }
    add(0.84, 'up', ...recipe.to);
  } else if (recipe.kind === 'clicks') {
    const n = recipe.points.length;
    for (let i = 0; i < n; i++) {
      const fraction = n === 1 ? 0.2 : 0.08 + (0.76 * i) / (n - 1);
      add(fraction, 'click', ...recipe.points[i]);
    }
  } else {
    add(0.02, 'move', 240, 260);
    for (let i = 1; i <= 10; i++) {
      add(0.04 + 0.44 * (i / 10), 'move', Math.round(240 + 200 * (i / 10)), Math.round(260 - 55 * Math.sin(Math.PI * i / 10)));
    }
    add(0.54, 'down', 440, 260);
    for (let i = 1; i <= 6; i++) add(0.56 + 0.24 * (i / 6), 'move', Math.round(440 - 120 * (i / 6)), 260);
    add(0.84, 'up', 320, 260);
  }
  return {
    id, description: recipe.description,
    durationMs, steps: steps.filter(s => s.atMs <= span - 20),
  };
}

const sleep = ms => new Promise(r => setTimeout(r, ms));
async function runPlan(page, plan) {
  const t0 = performance.now();
  let sent = 0;
  for (const step of plan.steps) {
    const wait = t0 + step.atMs - performance.now();
    if (wait > 0) await sleep(wait);
    if (step.action === 'move') await page.mouse.move(step.x, step.y);
    else if (step.action === 'down') await page.mouse.down();
    else if (step.action === 'up') await page.mouse.up();
    else if (step.action === 'click') {
      await page.mouse.move(step.x, step.y);
      await page.mouse.down();
      await page.mouse.up();
    }
    sent++;
  }
  const remain = t0 + plan.durationMs - performance.now();
  if (remain > 0) await sleep(remain);
  return { sent, elapsedMs: performance.now() - t0 };
}

// ---------- browser side ----------
function loadPlaywright() {
  const require = createRequire(import.meta.url);
  const candidates = [
    'playwright',
    process.env.PLAYWRIGHT_MODULE,
    join(DEFAULT_NODE_MODULES, 'playwright'),
  ].filter(Boolean);
  const failures = [];
  for (const candidate of candidates) {
    try { return require(candidate); } catch (e) { failures.push(`${candidate}: ${e.code || e.message}`); }
  }
  throw Error(`Could not load Playwright. Set NODE_PATH to the node_modules containing playwright. Tried: ${failures.join('; ')}`);
}

async function cdpMetrics(cdp) {
  const { metrics } = await cdp.send('Performance.getMetrics');
  const out = {};
  for (const { name, value } of metrics) out[name] = value;
  return out;
}

function resourceSummary(page) {
  return page.evaluate(() => {
    const nav = performance.getEntriesByType('navigation')[0];
    const entries = [];
    if (nav) entries.push({
      name: '(navigation)', transferSize: nav.transferSize, encodedBodySize: nav.encodedBodySize,
      decodedBodySize: nav.decodedBodySize, duration: nav.duration,
    });
    for (const r of performance.getEntriesByType('resource')) {
      entries.push({
        name: new URL(r.name).pathname, transferSize: r.transferSize,
        encodedBodySize: r.encodedBodySize, decodedBodySize: r.decodedBodySize, duration: r.duration,
      });
    }
    const sum = key => entries.reduce((a, e) => a + (Number.isFinite(e[key]) ? e[key] : 0), 0);
    const timed = entries.filter(e => Number.isFinite(e.duration)).sort((a, b) => b.duration - a.duration).slice(0, 4)
      .map(e => ({ path: e.name, durationMs: Math.round(e.duration * 10) / 10 }));
    return {
      requests: entries.length,
      transferBytes: sum('transferSize'),
      encodedBodyBytes: sum('encodedBodySize'),
      decodedBodyBytes: sum('decodedBodySize'),
      cacheHits: entries.filter(e => e.transferSize === 0 && (e.encodedBodySize > 0 || e.decodedBodySize > 0)).length,
      slowestResources: timed,
    };
  });
}

async function renderProbe(page, platform) {
  return page.evaluate((kind) => {
    if (kind === 'react') {
      const root = document.getElementById('root');
      const child = root && root.firstElementChild;
      if (!child) return { ok: false, reason: 'missing #root child' };
      const box = child.getBoundingClientRect();
      const style = getComputedStyle(child);
      const visible = box.width > 0 && box.height > 0 && style.visibility !== 'hidden' && style.display !== 'none';
      const hosts = [...document.querySelectorAll('[data-glass-host]')];
      const readyHosts = hosts.filter(h => h.hasAttribute('data-glass-ready')).length;
      return {
        ok: visible && (hosts.length === 0 || readyHosts === hosts.length), kind: 'dom-layout-box',
        box: { width: box.width, height: box.height }, display: style.display, visibility: style.visibility,
        glassHosts: hosts.length, glassReadyHosts: readyHosts,
        reason: visible ? (hosts.length && readyHosts !== hosts.length ? `glass hosts not ready (${readyHosts}/${hosts.length})` : undefined) : 'root child has zero box or is hidden',
      };
    }
    const pane = document.querySelector('flt-glass-pane');
    const shadow = pane && pane.shadowRoot;
    const host = shadow && shadow.querySelector('flt-scene-host');
    const scene = shadow && shadow.querySelector('flt-scene-host flt-scene');
    const container = shadow && shadow.querySelector('flt-scene-host flt-scene flt-canvas-container');
    const canvas = container && container.querySelector('canvas');
    if (!host || !scene || !container || !canvas) return { ok: false, reason: 'missing CanvasKit scene-host/scene/canvas structure' };
    let pixelProbe = { available: false };
    try {
      const size = 24;
      const copy = document.createElement('canvas');
      copy.width = size; copy.height = size;
      const ctx = copy.getContext('2d', { willReadFrequently: true });
      ctx.drawImage(canvas, 0, 0, size, size);
      const data = ctx.getImageData(0, 0, size, size).data;
      let min = 255, max = 0;
      for (let i = 0; i < data.length; i += 4) {
        const luma = (data[i] * 0.299 + data[i + 1] * 0.587 + data[i + 2] * 0.114);
        if (luma < min) min = luma; if (luma > max) max = luma;
      }
      pixelProbe = { available: true, minLuma: min, maxLuma: max, nonUniform: max - min > 2 };
    } catch (error) { pixelProbe = { available: false, error: String(error) }; }
    return {
      ok: true, kind: 'canvaskit-scene-canvas', canvas: { width: canvas.width, height: canvas.height },
      sceneHost: true, pixelProbe,
    };
  }, platform);
}

async function gpuInfo(browser) {
  const context = await browser.newContext({ viewport: { ...VIEWPORT }, deviceScaleFactor: DPR });
  const page = await context.newPage();
  try {
    return await page.evaluate(() => {
      const canvas = document.createElement('canvas');
      const gl = canvas.getContext('webgl2') || canvas.getContext('webgl');
      if (!gl) return { webgl: false, renderer: null, vendor: null, version: null, swiftshader: false };
      const ext = gl.getExtension('WEBGL_debug_renderer_info');
      const renderer = String(ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER));
      const vendor = String(ext ? gl.getParameter(ext.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR));
      const version = String(gl.getParameter(gl.VERSION));
      return {
        webgl: true, webgl2: !!(canvas.getContext('webgl2') || (gl instanceof WebGL2RenderingContext)),
        renderer, vendor, version,
        swiftshader: /swiftshader|llvmpipe|software/i.test(renderer + ' ' + vendor),
      };
    });
  } finally { await context.close().catch(() => {}); }
}

export function isContentionSuspected(load1Values, logicalCpus) {
  if (!load1Values.length || !(logicalCpus > 0)) return false;
  const min = Math.min(...load1Values), max = Math.max(...load1Values);
  return max > logicalCpus * CONTENTION_LOAD_FACTOR || max - min > logicalCpus * CONTENTION_LOAD_DELTA;
}

export async function runBenchmark(cfg, { onProgress = () => {} } = {}) {
  const reactDir = resolve(cfg.reactDir), flutterDir = resolve(cfg.flutterDir), outDir = resolve(cfg.outDir);
  for (const [label, dir] of [['React', reactDir], ['Flutter', flutterDir]]) {
    if (!fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) {
      throw new BenchmarkArgError(`${label} artifact directory does not exist: ${dir}`);
    }
  }
  if (!fs.existsSync(join(reactDir, 'index.html'))) throw new BenchmarkArgError(`React artifact has no index.html: ${reactDir}`);
  if (!fs.existsSync(join(flutterDir, 'index.html'))) throw new BenchmarkArgError(`Flutter artifact has no index.html: ${flutterDir}`);
  if (!cfg.chromePath || !fs.existsSync(cfg.chromePath)) {
    throw new BenchmarkArgError(`Chrome executable not found: ${cfg.chromePath}. Pass --chrome PATH.`);
  }
  const discovered = discoverDemoNames(reactDir);
  if (!discovered.length) throw new BenchmarkArgError(`Could not discover demo names in React bundle under ${reactDir}`);
  const demos = cfg.demos ?? discovered;
  const unknown = demos.filter(name => !discovered.includes(name));
  if (unknown.length) throw new BenchmarkArgError(`Unknown demo(s) not present in React bundle: ${unknown.join(', ')}`);
  fs.mkdirSync(outDir, { recursive: true });

  const hostStart = {
    platform: os.platform(), release: os.release(), arch: os.arch(),
    logicalCpus: os.cpus().length, totalMemBytes: os.totalmem(),
    loadavg: os.loadavg(), sampledAt: new Date().toISOString(),
  };
  const reactArtifact = hashArtifact(reactDir);
  const flutterArtifact = hashArtifact(flutterDir);
  const flutterRenderer = inspectFlutterArtifact(flutterDir);
  const { chromium } = loadPlaywright();
  const reactServer = await createStaticServer(reactDir, { compression: cfg.compression });
  const flutterServer = await createStaticServer(flutterDir, { compression: cfg.compression });
  const schedule = makeSchedule({
    demos, themes: cfg.themes, platforms: cfg.platforms, modes: cfg.modes,
    repetitions: cfg.repetitions, seed: cfg.seed,
  });
  const launchArgs = ['--use-angle=metal', '--ignore-gpu-blocklist', '--enable-gpu'];
  const browser = await chromium.launch({ executablePath: cfg.chromePath, headless: true, args: launchArgs });
  const gpu = await gpuInfo(browser);
  const browserInfo = { executablePath: cfg.chromePath, version: browser.version?.() ?? 'unknown', launchArgs, gpu };
  const samples = [];
  const hostLoads = [hostStart.loadavg[0]];
  const startedAt = new Date().toISOString();
  const checkpoint = () => {
    fs.writeFileSync(join(outDir, 'raw.partial.json'), JSON.stringify({ config: cfg, samples }, null, 2));
  };
  try {
    for (const task of schedule) {
      const loadBefore = os.loadavg();
      const root = task.platform === 'react' ? reactDir : flutterDir;
      const origin = task.platform === 'react' ? reactServer.url : flutterServer.url;
      const url = `${origin}/?demo=${encodeURIComponent(task.demo)}`;
      const context = await browser.newContext({
        viewport: { ...VIEWPORT }, deviceScaleFactor: DPR, colorScheme: task.theme,
        serviceWorkers: 'block', locale: 'en-US', timezoneId: 'UTC',
      });
      const page = await context.newPage();
      const pageErrors = [];
      page.on('pageerror', error => pageErrors.push(String(error)));
      let sample;
      try {
        await context.addInitScript(initProbe, task.platform);
        const cdp = await context.newCDPSession(page);
        await cdp.send('Performance.enable');
        const navTimeout = cfg.readyTimeoutMs;
        const waitReady = async () => {
          try {
            await page.waitForFunction(() => window.__bench && window.__bench.readyAt != null, null,
              { timeout: navTimeout, polling: 25 });
          } catch (error) {
            const snap = await page.evaluate(() => window.__bench ? window.__bench.snapshot() : null).catch(() => null);
            throw Error(`Readiness timeout for ${task.platform} ${task.demo} (${task.theme}, ${task.mode}): ${error.message}; snapshot=${JSON.stringify(snap)}`);
          }
          await page.waitForFunction(() => document.readyState === 'complete', null,
            { timeout: navTimeout, polling: 25 });
          return page.evaluate(() => window.__bench.snapshot());
        };
        if (task.mode === 'warm') {
          // Real prior navigation warms the fresh context's HTTP cache.
          await page.goto(url, { waitUntil: 'commit', timeout: navTimeout });
          await waitReady();
          await sleep(250);
        }
        await page.goto(url, { waitUntil: 'commit', timeout: navTimeout });
        const snap = await waitReady();
        const startupMs = snap.readyAt;
        if (!Number.isFinite(startupMs) || startupMs <= 0) throw Error(`Invalid readiness timestamp for ${task.platform} ${task.demo}`);
        const render = await renderProbe(page, task.platform);
        if (!render.ok) throw Error(`Readiness render gate failed for ${task.platform} ${task.demo}: ${render.reason || JSON.stringify(render)}`);
        if (task.platform === 'flutter' && render.pixelProbe?.available && render.pixelProbe.nonUniform === false) {
          throw Error(`Flutter canvas pixel probe is uniform/blank for ${task.demo}; refusing to time a possible fallback or unpainted canvas`);
        }
        await sleep(cfg.settleMs);
        const network = await resourceSummary(page);

        const cdpPassiveBefore = await cdpMetrics(cdp);
        const passiveStartedAt = await page.evaluate(() => window.__bench.start());
        await sleep(cfg.sampleMs);
        const passiveStopped = await page.evaluate(() => window.__bench.stop());
        const cdpPassiveAfter = await cdpMetrics(cdp);

        const plan = interactionPlan(task.demo, cfg.sampleMs);
        const cdpInteractionBefore = cdpPassiveAfter;
        const interactionStartedAt = await page.evaluate(() => window.__bench.start());
        const pointer = await runPlan(page, plan);
        const interactionStopped = await page.evaluate(() => window.__bench.stop());
        const cdpInteractionAfter = await cdpMetrics(cdp);

        const passiveDurationMs = passiveStopped.stoppedAt - passiveStartedAt;
        const interactionDurationMs = interactionStopped.stoppedAt - interactionStartedAt;
        const passiveFrames = frameStats(passiveStopped.frames);
        const interactionFrames = frameStats(interactionStopped.frames);
        const passiveDeltas = deltaMetrics(cdpPassiveBefore, cdpPassiveAfter);
        const interactionDeltas = deltaMetrics(cdpInteractionBefore, cdpInteractionAfter);
        const perSecond = (seconds) => seconds == null ? null : seconds * 1000 / (passiveDurationMs / 1000) / 1000 * 1000;
        const loadAfter = os.loadavg();
        hostLoads.push(loadAfter[0]);
        sample = {
          order: task.order, demo: task.demo, theme: task.theme, platform: task.platform,
          platformLabel: task.platform === 'react' ? 'React reference build' : flutterRenderer.label,
          repetition: task.repetition, mode: task.mode, url: `/?demo=${task.demo}`,
          startup: {
            ms: startupMs, mountMs: snap.mountAt, readyState: snap.readyState, fontsStatus: snap.fontsStatus,
            readyAt: snap.readyAt, glassHosts: snap.glassHosts, glassReadyHosts: snap.glassReadyHosts,
            renderProbe: render,
          },
          host: { loadavgBefore: loadBefore, loadavgAfter: loadAfter, logicalCpus: hostStart.logicalCpus },
          wasmLinearMemoryBytes: null,
          network,
          phases: {
            passive: {
              durationMs: passiveDurationMs, frames: passiveFrames,
              cdp: { before: cdpPassiveBefore, after: cdpPassiveAfter, deltas: passiveDeltas },
            },
            interaction: {
              id: plan.id, description: plan.description, durationMs: interactionDurationMs,
              pointerEventsSent: pointer.sent, pointerElapsedMs: pointer.elapsedMs,
              frames: interactionFrames,
              cdp: { before: cdpInteractionBefore, after: cdpInteractionAfter, deltas: interactionDeltas },
            },
          },
          idleRendererWork: {
            scope: 'passive window, no injected input or pointer events',
            windowMs: passiveDurationMs,
            rafCallbacks: passiveFrames.frames,
            rafCallbacksPerSecond: passiveFrames.fps,
            taskMsPerSecond: passiveDeltas.TaskDuration == null ? null : passiveDeltas.TaskDuration * 1000 / (passiveDurationMs / 1000),
            scriptMsPerSecond: passiveDeltas.ScriptDuration == null ? null : passiveDeltas.ScriptDuration * 1000 / (passiveDurationMs / 1000),
            layoutMsPerSecond: passiveDeltas.LayoutDuration == null ? null : passiveDeltas.LayoutDuration * 1000 / (passiveDurationMs / 1000),
            recalcStyleMsPerSecond: passiveDeltas.RecalcStyleDuration == null ? null : passiveDeltas.RecalcStyleDuration * 1000 / (passiveDurationMs / 1000),
          },
          pageErrors,
        };
        samples.push(sample);
        onProgress({ task, sample, done: samples.length, total: schedule.length });
      } catch (error) {
        error.message = `Benchmark sample failed [order ${task.order}] ${task.platform} ${task.mode} ${task.demo} ${task.theme}: ${error.message}`;
        throw error;
      } finally {
        await context.close().catch(() => {});
      }
      if (samples.length % 12 === 0) checkpoint();
    }
  } finally {
    await browser.close().catch(() => {});
    await reactServer.close();
    await flutterServer.close();
  }
  const hostEnd = {
    loadavg: os.loadavg(), sampledAt: new Date().toISOString(),
    contention: {
      heuristic: `suspected when 1-min loadavg > logicalCpus*${CONTENTION_LOAD_FACTOR} or rises by > logicalCpus*${CONTENTION_LOAD_DELTA} during the run`,
      maxLoad1: Math.max(...hostLoads), minLoad1: Math.min(...hostLoads),
      suspected: isContentionSuspected(hostLoads, hostStart.logicalCpus),
    },
  };
  const reactArtifactAfter = hashArtifact(reactDir);
  const flutterArtifactAfter = hashArtifact(flutterDir);
  if (reactArtifactAfter.treeSha256 !== reactArtifact.treeSha256 ||
      flutterArtifactAfter.treeSha256 !== flutterArtifact.treeSha256) {
    throw Error('Artifact contents changed during the benchmark run; refusing to write a report');
  }
  const scheduleRecord = schedule.map(({ order, demo, theme, platform, mode, repetition }) =>
    ({ order, demo, theme, platform, mode, repetition }));
  const report = {
    schema: 'benchmark_gallery/1',
    generatedAt: new Date().toISOString(),
    startedAt, finishedAt: new Date().toISOString(),
    host: { ...hostStart, end: hostEnd },
    browser: browserInfo,
    config: {
      viewport: { ...VIEWPORT }, dpr: DPR, compression: cfg.compression,
      sampleMs: cfg.sampleMs, settleMs: cfg.settleMs, repetitions: cfg.repetitions,
      seed: cfg.seed, themes: cfg.themes, platforms: cfg.platforms, modes: cfg.modes,
      demos, readyTimeoutMs: cfg.readyTimeoutMs,
      node: process.version, platformNote: 'serviceWorkers blocked; fresh ephemeral context per sample; warm mode performs one unmeasured prior navigation in the same context; one Chromium process, tasks strictly sequential (no concurrent pages)',
      measurementOverhead: 'No CDP Tracing, no screenshots, no readPixels, no fake timers. One rAF probe loop runs from document start; CDP Performance.getMetrics snapshots are taken only at phase boundaries outside the frame windows. A one-time DOM/canvas render probe runs after readiness and before settle (outside measured windows).',
    },
    labels: {
      react: 'React reference build',
      flutter: flutterRenderer.label,
      flutterCompileTarget: flutterRenderer.compileTarget,
      flutterRenderer: flutterRenderer.renderer,
      flutterNote: flutterRenderer.note,
    },
    readiness: { react: READINESS.react, flutter: READINESS.flutter, caveat: READINESS.caveat },
    limitations: [
      FLUTTER_HEAP_LIMITATION,
      'CDP Performance durations describe the renderer main thread: TaskDuration, ScriptDuration, LayoutDuration and RecalcStyleDuration. Flutter paints into a CanvasKit canvas, so its near-zero DOM layout/style deltas are not evidence of less layout or paint work; Skia/WebGL work can run off the measured DOM path or on worker/GPU threads. Do not read these columns as React event-loop time versus total Flutter raster cost.',
      'rAF interval percentiles describe callback pacing on this headless Chrome build, not GPU presentation timestamps or input-to-photon latency. Background load can cause missed frames on either platform.',
      'Startup readiness definitions differ (see readiness). They are deterministic framework milestones, not equivalent user-perceived first paint.',
      'The Flutter artifact is a dart2js build using the CanvasKit renderer, not a Wasm-compiled Flutter build. No Skwasm run or COOP/COEP headers were used; do not conflate this row with Wasm parity.',
      'Wasm linear memory is not exposed by this dart2js CanvasKit build (wasmLinearMemoryBytes is null); only JS heap is reported for both platforms and cannot be added to GPU/Skia memory.',
      'Network bytes come from same-origin Resource Timing; warm samples start from an already-warmed context HTTP cache (service workers blocked). Transfer sizes include response headers and are rounded by the browser.',
      'Sequential isolation: one Chromium process, one page/context at a time, no concurrent React/Flutter pages. Host loadavg is sampled before/after each task; background compilation contention may still add noise and is flagged from 1-min loadavg, not eliminated.',
    ],
    artifacts: {
      react: { ...reactArtifact, served: servedSummary(reactServer.served), unchangedDuringRun: true },
      flutter: { ...flutterArtifact, ...flutterRenderer, served: servedSummary(flutterServer.served), unchangedDuringRun: true },
    },
    schedule: {
      seed: cfg.seed, repetitions: cfg.repetitions, total: schedule.length,
      interleaving: 'seeded shuffle of demo/theme pair order; each repetition pairs React/Flutter cold+warm sequentially and alternates platform order R->F / F->R by repetition+seed parity',
      order: scheduleRecord,
    },
    interactionRecipes: Object.fromEntries(Object.entries(RECIPES).map(([id, r]) => [id, { description: r.description, kind: r.kind }])),
    demoInteractionMap: Object.fromEntries(demos.map(d => [d, { recipe: DEMO_RECIPES[d] ?? 'generic-pointer-sweep', matched: true }])),
    samples,
  };
  fs.writeFileSync(join(outDir, 'raw.json'), JSON.stringify(report, null, 2));
  const summary = buildSummary(report);
  fs.writeFileSync(join(outDir, 'summary.md'), summary);
  try { fs.unlinkSync(join(outDir, 'raw.partial.json')); } catch { /* optional */ }
  return { report, summary };
}

// ---------- summary ----------
const fmt = (value, digits = 1) => value == null || !Number.isFinite(value) ? '—' : Number(value).toFixed(digits);
const fmtBytes = (bytes) => {
  if (bytes == null || !Number.isFinite(bytes)) return '—';
  if (bytes >= 1048576) return `${(bytes / 1048576).toFixed(2)} MiB`;
  if (bytes >= 1024) return `${(bytes / 1024).toFixed(1)} KiB`;
  return `${Math.round(bytes)} B`;
};
const fmtDuration = (seconds) => seconds == null ? '—' : `${fmt(seconds * 1000, 1)} ms`;
const medianFrom = (samples, pick) => median(samples.map(pick));

function aggregate(samples, keyFn) {
  const map = new Map();
  for (const sample of samples) {
    const key = keyFn(sample);
    if (!map.has(key)) map.set(key, []);
    map.get(key).push(sample);
  }
  return map;
}

export function buildSummary(report) {
  const lines = [];
  const { config, host, artifacts, labels, readiness } = report;
  lines.push('# Browser cost benchmark summary', '');
  lines.push(`- Generated: ${report.generatedAt}`);
  lines.push(`- Scope: ${config.demos.length} demo(s) [${config.demos.join(', ')}], themes ${config.themes.join('/')}, platforms ${config.platforms.join('/')}, modes ${config.modes.join('/')}, ${config.repetitions} repetitions, seed ${config.seed}.`);
  lines.push(`- Viewport: ${config.viewport.width}×${config.viewport.height} CSS px, DPR ${config.dpr}; sample window ${config.sampleMs} ms passive + ${config.sampleMs} ms pointer interaction, settle ${config.settleMs} ms; server compression: ${config.compression}.`);
  lines.push(`- Host: ${host.logicalCpus} logical CPUs, loadavg(1m/5m/15m) start ${host.loadavg.map(v => v.toFixed(2)).join('/')} → end ${host.end.loadavg.map(v => v.toFixed(2)).join('/')}; max 1-min sample load ${fmt(host.end.contention.maxLoad1, 2)}; background compilation contention suspected: **${host.end.contention.suspected ? 'YES' : 'no'}** (${host.end.contention.heuristic}).`);
  const gpu = report.browser?.gpu;
  lines.push(`- Browser: ${report.browser?.version ?? 'unknown'} at \`${report.browser?.executablePath ?? '—'}\`; launch args: ${(report.browser?.launchArgs ?? []).join(' ') || 'none'}; GPU renderer: ${gpu?.renderer ?? 'unavailable'}${gpu?.swiftshader ? ' (software/SwiftShader)' : gpu ? ' (hardware/ANGLE)' : ''}.`);
  lines.push(`- Labels: ${labels.react}; ${labels.flutter}. ${labels.flutterNote}`);
  lines.push(`- Overhead disclosure: ${config.measurementOverhead}`);
  lines.push(`- React tree sha256 \`${artifacts.react.treeSha256}\` (${artifacts.react.fileCount} files, ${fmtBytes(artifacts.react.rawBytes)}); Flutter tree sha256 \`${artifacts.flutter.treeSha256}\` (${artifacts.flutter.fileCount} files, ${fmtBytes(artifacts.flutter.rawBytes)}). Artifacts unchanged during run.`);
  lines.push(`- Sample order: ${report.schedule.total} seeded interleaved tasks recorded in raw.json schedule.order.`, '');
  lines.push('## Readiness definitions (different by design)', '');
  lines.push(`- React: ${readiness.react}`);
  lines.push(`- Flutter (${labels.flutter}): ${readiness.flutter}`);
  lines.push(`- Caveat: ${readiness.caveat}`, '');
  lines.push('## Artifact hashes', '');
  for (const [platform, art] of Object.entries(artifacts)) {
    lines.push(`### ${platform === 'react' ? labels.react : labels.flutter}`, '');
    lines.push(`- Path: \`${art.path}\`; tree sha256: \`${art.treeSha256}\`; ${art.fileCount} files, ${fmtBytes(art.rawBytes)} raw.`);
    for (const [file, hash] of Object.entries(art.keyFiles).sort()) lines.push(`- \`${file}\`: \`${hash}\``);
    lines.push(`- Served/requested files (cold union): ${art.served.fileCount} files, ${fmtBytes(art.served.rawBytes)} raw, ${fmtBytes(art.served.transferredBytesWithServerCompression)} with server ${config.compression} compression.`);
    lines.push('');
  }
  const demoThemes = [...new Set(report.samples.map(s => `${s.demo}|${s.theme}`))];
  const header = (cols) => lines.push(`| ${cols.join(' | ')} |`, `| ${cols.map(() => '---').join(' | ')} |`);
  const row = (cols) => lines.push(`| ${cols.join(' | ')} |`);

  lines.push('## Startup to readiness (median [IQR] (min–max) ms)', '');
  const startupCols = [];
  for (const platform of config.platforms) for (const mode of config.modes) startupCols.push(`${platform} ${mode}`);
  header(['demo / theme', ...startupCols]);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    const cols = [dt];
    for (const platform of config.platforms) for (const mode of config.modes) {
      const vals = report.samples.filter(s => s.platform === platform && s.theme === theme && s.demo === demo && s.mode === mode).map(s => s.startup.ms);
      cols.push(vals.length ? `${fmt(median(vals))} [${fmt(iqr(vals))}] (${fmt(Math.min(...vals))}–${fmt(Math.max(...vals))})` : '—');
    }
    row(cols);
  }
  lines.push('', '## Initial mount milestone (median ms; distinct from final readiness)', '');
  const mountCols = [];
  for (const platform of config.platforms) for (const mode of config.modes) mountCols.push(`${platform} ${mode}`);
  header(['demo / theme', ...mountCols]);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    const cols = [dt];
    for (const platform of config.platforms) for (const mode of config.modes) {
      const vals = report.samples.filter(s => s.platform === platform && s.theme === theme && s.demo === demo && s.mode === mode).map(s => s.startup.mountMs);
      cols.push(vals.length ? fmt(median(vals)) : '—');
    }
    row(cols);
  }
  lines.push('', '## Across-repetition variance (p95 / IQR) for key costs', '');
  header(['demo / theme', 'platform', 'startup cold p95 ms', 'startup warm p95 ms', 'interaction Task p95 ms', 'interaction Task IQR ms', 'interaction Script p95 ms', 'interaction Script IQR ms', 'passive Task p95 ms']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
      const cold = xs.filter(s => s.mode === 'cold').map(s => s.startup.ms);
      const warm = xs.filter(s => s.mode === 'warm').map(s => s.startup.ms);
      const p95 = (pick) => { const v = xs.map(pick).filter(Number.isFinite).sort((a, b) => a - b); return percentile(v, 95); };
      const taskVals = xs.map(s => s.phases.interaction.cdp.deltas.TaskDuration).filter(Number.isFinite);
      const scriptVals = xs.map(s => s.phases.interaction.cdp.deltas.ScriptDuration).filter(Number.isFinite);
      const p95sorted = (v) => { const s = v.slice().sort((a, b) => a - b); return percentile(s, 95); };
      row([dt, platform, fmt(percentile(cold.slice().sort((a, b) => a - b), 95)), fmt(percentile(warm.slice().sort((a, b) => a - b), 95)),
        fmtDuration(p95sorted(taskVals)), fmtDuration(iqr(taskVals)), fmtDuration(p95sorted(scriptVals)), fmtDuration(iqr(scriptVals)),
        fmtDuration(p95(s => s.phases.passive.cdp.deltas.TaskDuration))]);
    }
  }
  lines.push('');

  lines.push('## Passive frames and idle renderer work (median across repetitions; no pointer input)', '');
  header(['demo / theme', 'platform', 'frames', 'p50 ms', 'p95 ms', 'p99 ms', '>16.67 ms', 'rAF/s', 'Task ms/s', 'Script ms/s', 'Layout ms/s', 'Recalc ms/s']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
      const idle = (pick) => median(xs.map(s => pick(s.idleRendererWork)));
      const frames = (pick) => median(xs.map(s => pick(s.phases.passive.frames)));
      row([dt, platform,
        fmt(frames(f => f.frames), 0), fmt(frames(f => f.p50Ms)), fmt(frames(f => f.p95Ms)), fmt(frames(f => f.p99Ms)), fmt(frames(f => f.over16_67ms), 0),
        fmt(idle(w => w.rafCallbacksPerSecond)), fmt(idle(w => w.taskMsPerSecond)), fmt(idle(w => w.scriptMsPerSecond)),
        fmt(idle(w => w.layoutMsPerSecond)), fmt(idle(w => w.recalcStyleMsPerSecond))]);
    }
  }
  lines.push('');

  lines.push('## Matched real pointer interaction: frame pacing and CDP main-thread deltas (median)', '');
  header(['demo / theme', 'platform', 'recipe', 'p50 ms', 'p95 ms', 'p99 ms', '>16.67 ms', 'Task ms', 'Script ms', 'Layout ms', 'Recalc ms', 'JS heap Δ', 'DOM Nodes Δ', 'Documents Δ']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
      const medPhase = (pick) => median(xs.map(s => pick(s.phases.interaction)));
      const medDelta = (key) => median(xs.map(s => s.phases.interaction.cdp.deltas[key]));
      row([dt, platform, xs[0]?.phases.interaction.id ?? '—',
        fmt(medPhase(p => p.frames.p50Ms)), fmt(medPhase(p => p.frames.p95Ms)), fmt(medPhase(p => p.frames.p99Ms)), fmt(medPhase(p => p.frames.over16_67ms), 0),
        fmtDuration(medDelta('TaskDuration')), fmtDuration(medDelta('ScriptDuration')), fmtDuration(medDelta('LayoutDuration')), fmtDuration(medDelta('RecalcStyleDuration')),
        fmtBytes(medDelta('JSHeapUsedSize')), fmt(medDelta('Nodes'), 0), fmt(medDelta('Documents'), 0)]);
    }
  }
  lines.push('');

  lines.push('## Passive CDP deltas (median): DOM + JS heap', '');
  header(['demo / theme', 'platform', 'Task ms', 'Script ms', 'Layout ms', 'Recalc ms', 'JS heap used Δ', 'JS heap total Δ', 'Nodes Δ', 'Documents Δ', 'LayoutCount Δ', 'RecalcStyleCount Δ']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
      const med = (key) => median(xs.map(s => s.phases.passive.cdp.deltas[key]));
      row([dt, platform, fmtDuration(med('TaskDuration')), fmtDuration(med('ScriptDuration')), fmtDuration(med('LayoutDuration')), fmtDuration(med('RecalcStyleDuration')),
        fmtBytes(med('JSHeapUsedSize')), fmtBytes(med('JSHeapTotalSize')), fmt(med('Nodes'), 0), fmt(med('Documents'), 0), fmt(med('LayoutCount'), 0), fmt(med('RecalcStyleCount'), 0)]);
    }
  }
  lines.push('');

  lines.push('## Network load per navigation (median across cold+warm samples of that platform)', '');
  header(['demo / theme', 'platform', 'mode', 'requests', 'transfer', 'encoded body', 'decoded body', 'cache hits']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) for (const mode of config.modes) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform && s.mode === mode);
      if (!xs.length) continue;
      const med = (key) => median(xs.map(s => s.network[key]));
      row([dt, platform, mode, fmt(med('requests'), 0), fmtBytes(med('transferBytes')), fmtBytes(med('encodedBodyBytes')), fmtBytes(med('decodedBodyBytes')), fmt(med('cacheHits'), 0)]);
    }
  }
  lines.push('');

  lines.push('## Interaction recipes', '');
  for (const [id, recipe] of Object.entries(report.interactionRecipes)) lines.push(`- \`${id}\`: ${recipe.description}`);
  lines.push('', '## Limits and interpretation', '');
  for (const limit of report.limitations) lines.push(`- ${limit}`);
  lines.push('');
  return lines.join('\n');
}

// ---------- CLI ----------
async function main() {
  let cfg;
  try { cfg = parseArgs(process.argv.slice(2)); } catch (error) {
    if (error instanceof BenchmarkArgError) {
      console.error(`Error: ${error.message}\n\n${USAGE}`);
      process.exitCode = 2; return;
    }
    throw error;
  }
  if (cfg.help) { process.stdout.write(USAGE); return; }
  let lastLog = 0;
  try {
    const { report } = await runBenchmark(cfg, {
      onProgress: ({ task, sample, done, total }) => {
        const now = Date.now();
        if (done === total || now - lastLog > 4000) {
          lastLog = now;
          console.log(`[${done}/${total}] #${task.order} ${task.platform} ${task.mode} ${task.demo} ${task.theme} startup=${fmt(sample.startup.ms)}ms task=${fmtDuration(sample.phases.passive.cdp.deltas.TaskDuration)}`);
        }
      },
    });
    console.log(`Wrote ${join(resolve(cfg.outDir), 'raw.json')} and summary.md (${report.samples.length} samples)`);
  } catch (error) {
    console.error(`Error: ${error.message}`);
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main();
}
