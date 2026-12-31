#!/usr/bin/env node
// Honest browser cost benchmark for the archived React reference gallery and
// the Flutter web build (CanvasKit JS or dart2wasm/Skwasm). Real clocks only;
// no fake timers. See --help and the checked reports in docs/measurements/.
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
export const FLUTTER_BACKENDS = Object.freeze(['auto', 'canvaskit', 'skwasm']);
export const FRAME_THRESHOLDS_MS = Object.freeze([16.67, 20, 33.33, 50]);
export const CROSS_ORIGIN_HEADERS = Object.freeze({
  'Cross-Origin-Opener-Policy': 'same-origin',
  'Cross-Origin-Embedder-Policy': 'credentialless',
});
export const NEW_SIX = Object.freeze([
  'glass-carousel-basic', 'glass-carousel-vertical', 'glass-select-search',
  'glass-tabs-vertical', 'glass-tab-bar-basic', 'glass-tab-bar-lens',
]);
export const READINESS = Object.freeze({
  react: 'Final readiness: second consecutive rAF timestamp when #root has a visible element child, document.fonts.ready is resolved with status "loaded", AND every [data-glass-host] element carries data-glass-ready (when no glass hosts exist this marker clause is vacuously true). mountMs separately records the first rAF where only the visible #root child + fonts gate holds. A missing glass-ready marker times out rather than timing the CSS fallback.',
  flutter: 'Final readiness: second consecutive rAF timestamp after a Flutter rendering <canvas> is found via a robust selector chain covering flt-glass-pane.shadowRoot (flt-scene-host > flt-scene > flt-canvas-container > canvas, flt-scene-host canvas, canvas) and flutter-view canvas layouts AND its CSS box and backing store match at least 90% of the viewport (innerWidth/innerHeight * devicePixelRatio), preventing premature timing on Skwasm\'s initial 300x150 default placeholder <canvas>. mountMs separately records the first rAF where any non-zero canvas exists. Records the matched selector and DOM flags. Standard Flutter web builds do not expose per-widget shader-vs-BackdropFilter fallback state to JS; NO shader-compilation proof is claimed.',
  caveat: 'Framework-specific milestones, not equivalent paint or user-perceived readiness. React waits for DOM mount + web fonts + glass host markers (if any); Flutter waits for viewport-sized canvas allocation + two rAF frames (plus a one-time post-readiness pixel probe outside measured windows), which still does not prove every asset/font, shader compilation, or the first presented GPU frame is complete. Both record the rAF callback timestamp relative to performance.timeOrigin.',
});
export const FLUTTER_HEAP_LIMITATION = 'CDP JSHeapUsedSize/JSHeapTotalSize count V8 JavaScript heap only. For Flutter dart2js/CanvasKit this excludes CanvasKit WebAssembly linear memory; for Flutter dart2wasm/Skwasm this ALSO excludes the Dart WasmGC object heap (main.dart.wasm), Skwasm C++ WebAssembly linear memory (skwasm.wasm/skwasm_heavy.wasm), and Skwasm Web Worker heaps. Both platforms exclude GPU textures/buffers/FBOs/shaders, compositor and backdrop-filter raster surfaces, fonts, decoded images, and external ArrayBuffers.';
export const MEMORY_LIMITATIONS = Object.freeze({
  reportedMetric: 'CDP Performance.getMetrics JSHeapUsedSize / JSHeapTotalSize (V8 JS heap only)',
  excludedReact: ['GPU textures/buffers/shaders', 'compositor and CSS backdrop-filter raster surfaces', 'decoded images and fonts', 'external ArrayBuffers'],
  excludedFlutterCanvasKit: ['CanvasKit WebAssembly linear memory (canvaskit.wasm)', 'GPU textures/buffers/FBOs/shaders', 'compositor raster surfaces', 'decoded images and fonts', 'external ArrayBuffers'],
  excludedFlutterSkwasm: ['Dart WasmGC heap (main.dart.wasm)', 'Skwasm WebAssembly linear memory (skwasm.wasm / skwasm_heavy.wasm)', 'Skwasm Web Worker heaps/stacks', 'GPU textures/buffers/FBOs/shaders', 'compositor raster surfaces', 'decoded images and fonts', 'external ArrayBuffers'],
});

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
  flutterBackend: 'auto',
  processCpu: true,
  webglCalls: false,
  contentionPolicy: 'record',
  interactionPolicy: 'allow-generic',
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
const KEY_FILE = /^(index\.html|flutter_bootstrap\.js|main\.dart\.(?:js|mjs|wasm)|version\.json|assets\/index-[^/]+\.(?:js|css)|canvaskit\/(?:(?:chromium|webparagraph)\/)?(?:canvaskit|skwasm|skwasm_heavy|wimp)\.(?:js|wasm))$/;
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
      case 'flutter-backend':
        if (!FLUTTER_BACKENDS.includes(value)) argError(`--flutter-backend must be one of: ${FLUTTER_BACKENDS.join(', ')}`);
        cfg.flutterBackend = value; break;
      case 'interaction-policy':
        if (!['matched', 'allow-generic'].includes(value)) argError('--interaction-policy must be matched or allow-generic');
        cfg.interactionPolicy = value; break;
      case 'contention-policy':
        if (!['record', 'fail'].includes(value)) argError('--contention-policy must be record or fail');
        cfg.contentionPolicy = value; break;
      case 'webgl-calls':
        if (!['on', 'off'].includes(value)) argError('--webgl-calls must be on or off');
        cfg.webglCalls = value === 'on'; break;
      case 'process-cpu':
        if (!['on', 'off'].includes(value)) argError('--process-cpu must be on or off');
        cfg.processCpu = value === 'on'; break;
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
  if (cfg.webglCalls && (cfg.processCpu || cfg.flutterBackend !== 'canvaskit' ||
      cfg.platforms.length !== 1 || cfg.platforms[0] !== 'flutter')) {
    argError('--webgl-calls on requires --process-cpu off --platforms flutter --flutter-backend canvaskit');
  }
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
  --flutter-backend auto|canvaskit|skwasm
                         Required Flutter backend verified from actual network
                         requests (default auto; fails on fallback or unknown)
  --interaction-policy matched|allow-generic
                         Require an explicit component interaction recipe, or
                         record generic sweeps as unmatched (default allow-generic)
  --webgl-calls on|off   Diagnostic only. Count main-thread WebGL2 calls per window.
                         Requires --platforms flutter --flutter-backend canvaskit --process-cpu off.
  --contention-policy record|fail
                         Fail before measurement on high host load; reject a
                         contended final run after saving its diagnostic report
                         (default record). No automatic cooling wait.
  --process-cpu on|off   Sample browser-root CDP SystemInfo.getProcessInfo CPU
                         deltas when supported (default on)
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
      ...CROSS_ORIGIN_HEADERS,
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
    over20ms: sorted.filter(d => d > 20).length,
    over33_33ms: sorted.filter(d => d > 33.33).length,
    over50ms: sorted.filter(d => d > 50).length,
    budgetMs,
    fps: windowMs > 0 ? (frames.length - 1) * 1000 / windowMs : null,
    interpolation: 'linear (R-7 / Excel PERCENTILE.INC) over consecutive rAF callback intervals',
    thresholdNote: 'Raw >16.67 ms fires on healthy 60 Hz rAF jitter (16.7-16.8 ms). Use >20 ms (slight miss), >33.33 ms (dropped 60 Hz frame / 2+ vsyncs), and >50 ms (severe stall / 3+ vsyncs) alongside raw >16.67 ms.',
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

export function parseFlutterBuildConfig(bootstrapText) {
  if (typeof bootstrapText !== 'string') return null;
  const match = bootstrapText.match(/_flutter\.buildConfig\s*=\s*(\{[\s\S]*?\});/);
  if (!match) return null;
  try { return JSON.parse(match[1]); } catch { return null; }
}

export function inspectFlutterArtifact(flutterRoot) {
  const hasMainDartJs = fs.existsSync(join(flutterRoot, 'main.dart.js'));
  const hasMainDartWasm = fs.existsSync(join(flutterRoot, 'main.dart.wasm'));
  const hasMainDartMjs = fs.existsSync(join(flutterRoot, 'main.dart.mjs'));
  const hasSkwasm = fs.existsSync(join(flutterRoot, 'canvaskit', 'skwasm.wasm'))
    || fs.existsSync(join(flutterRoot, 'canvaskit', 'skwasm_heavy.wasm'));
  const hasCanvasKit = fs.existsSync(join(flutterRoot, 'canvaskit', 'canvaskit.wasm'))
    || fs.existsSync(join(flutterRoot, 'canvaskit', 'chromium', 'canvaskit.wasm'))
    || fs.existsSync(join(flutterRoot, 'canvaskit', 'webparagraph', 'canvaskit.wasm'));
  let buildConfig = null;
  let bootstrapRenderer = null;
  try {
    const bootstrap = fs.readFileSync(join(flutterRoot, 'flutter_bootstrap.js'), 'utf8');
    buildConfig = parseFlutterBuildConfig(bootstrap);
    bootstrapRenderer = bootstrap.match(/"renderer"\s*:\s*"([^"]+)"/)?.[1]
      ?? (bootstrap.includes('skwasm') ? 'skwasm-configured' : null);
  } catch { /* leave null */ }
  const availableTargets = Array.isArray(buildConfig?.builds)
    ? buildConfig.builds.map(b => `${b.compileTarget ?? 'unknown'}/${b.renderer ?? 'unknown'}`)
    : [
        ...(hasMainDartWasm ? [`dart2wasm/${hasSkwasm ? 'skwasm' : 'unknown'}`] : []),
        ...(hasMainDartJs ? [`dart2js/${hasCanvasKit ? 'canvaskit' : (bootstrapRenderer ?? 'unknown')}`] : []),
      ];
  const compileTarget = hasMainDartWasm && hasMainDartJs ? 'dart2wasm+dart2js'
    : hasMainDartWasm ? 'dart2wasm'
    : hasMainDartJs ? 'dart2js'
    : 'unknown';
  const renderer = hasSkwasm && hasCanvasKit ? 'dual'
    : hasSkwasm ? 'skwasm'
    : hasCanvasKit ? 'canvaskit'
    : (bootstrapRenderer ?? 'unknown');
  const label = compileTarget === 'dart2wasm+dart2js'
    ? `Flutter dual-target artifact (${availableTargets.join(' + ')})`
    : compileTarget === 'dart2wasm'
      ? `Flutter dart2wasm artifact (${renderer} renderer files)`
      : compileTarget === 'dart2js'
        ? `Flutter dart2js (${renderer === 'canvaskit' ? 'CanvasKit' : renderer} renderer)`
        : `Flutter artifact (unknown target)`;
  return {
    compileTarget, renderer, label,
    hasMainDartJs, hasMainDartWasm, hasMainDartMjs, hasSkwasm, hasCanvasKit,
    availableTargets, buildConfig,
    note: 'Artifact capability metadata from files on disk only. The actual executed backend (skwasm vs canvaskit) is verified per sample from real browser network requests, not inferred from filenames.',
  };
}

export function classifyFlutterBackend(requestedEntries = []) {
  const normalized = [];
  const wasmMimeErrors = [];
  const seenPaths = new Set();
  for (const raw of requestedEntries) {
    const entry = typeof raw === 'string' ? { path: raw, status: null, contentType: null } : raw;
    if (!entry || typeof entry.path !== 'string') continue;
    let pathname = entry.path;
    try { pathname = new URL(entry.path, 'http://127.0.0.1').pathname; } catch { /* keep raw */ }
    const status = entry.status == null ? null : Number(entry.status);
    if (status != null && (!Number.isFinite(status) || status < 200 || status >= 400)) continue;
    seenPaths.add(pathname);
    normalized.push({ path: pathname, status, contentType: entry.contentType ?? null });
    if (/\.wasm$/i.test(pathname) && entry.contentType != null) {
      const mime = String(entry.contentType).split(';')[0].trim().toLowerCase();
      if (mime !== 'application/wasm') wasmMimeErrors.push({ path: pathname, contentType: entry.contentType });
    }
  }
  const paths = [...seenPaths].sort();
  const requested = {
    mainDartWasm: paths.some(p => /(?:^|\/)main\.dart\.wasm$/.test(p)),
    mainDartMjs: paths.some(p => /(?:^|\/)main\.dart\.mjs$/.test(p)),
    mainDartJs: paths.some(p => /(?:^|\/)main\.dart\.js$/.test(p)),
    skwasmWasm: paths.some(p => /(?:^|\/)canvaskit\/skwasm(?:_heavy)?\.wasm$/.test(p)),
    skwasmJs: paths.some(p => /(?:^|\/)canvaskit\/skwasm(?:_heavy)?\.js$/.test(p)),
    canvasKitWasm: paths.some(p => /(?:^|\/)canvaskit\/(?:(?:chromium|webparagraph)\/)?canvaskit\.wasm$/.test(p)),
    canvasKitJs: paths.some(p => /(?:^|\/)canvaskit\/(?:(?:chromium|webparagraph)\/)?canvaskit\.js$/.test(p)),
  };
  let observedBackend = 'unknown';
  let observedCompileTarget = 'unknown';
  let observedRenderer = 'unknown';
  if (requested.mainDartWasm && requested.mainDartJs) {
    observedBackend = 'ambiguous-dual-requested';
    observedCompileTarget = 'dart2wasm+dart2js';
    observedRenderer = 'ambiguous';
  } else if (requested.mainDartWasm && requested.skwasmWasm) {
    observedBackend = 'skwasm';
    observedCompileTarget = 'dart2wasm';
    observedRenderer = 'skwasm';
  } else if (requested.mainDartWasm) {
    observedBackend = 'dart2wasm-other';
    observedCompileTarget = 'dart2wasm';
    observedRenderer = requested.canvasKitWasm ? 'canvaskit' : 'unknown';
  } else if (requested.mainDartJs && requested.canvasKitWasm) {
    observedBackend = 'canvaskit';
    observedCompileTarget = 'dart2js';
    observedRenderer = 'canvaskit';
  } else if (requested.mainDartJs) {
    observedBackend = 'dart2js-other';
    observedCompileTarget = 'dart2js';
    observedRenderer = requested.skwasmWasm ? 'skwasm' : 'unknown';
  }
  const relevantFiles = paths.filter(p =>
    /(?:^|\/)(?:main\.dart\.(?:js|mjs|wasm)|flutter_bootstrap\.js|canvaskit\/(?:(?:chromium|webparagraph)\/)?(?:canvaskit|skwasm|skwasm_heavy|wimp)\.(?:js|wasm))$/.test(p));
  return {
    observedBackend, observedCompileTarget, observedRenderer,
    requested, relevantFiles,
    wasmMimeValid: wasmMimeErrors.length === 0,
    wasmMimeErrors,
  };
}

export function validateFlutterBackendPolicy(policy, observed) {
  if (!FLUTTER_BACKENDS.includes(policy)) {
    return { ok: false, reason: `Unknown --flutter-backend policy "${policy}"` };
  }
  if (!observed || typeof observed !== 'object') {
    return { ok: false, reason: 'Missing observed Flutter backend classification' };
  }
  if (Array.isArray(observed.wasmMimeErrors) && observed.wasmMimeErrors.length > 0) {
    return { ok: false, reason: `Invalid Content-Type for WebAssembly asset(s): ${JSON.stringify(observed.wasmMimeErrors)}` };
  }
  const { observedBackend, requested } = observed;
  if (policy === 'skwasm') {
    if (observedBackend === 'skwasm' && requested?.mainDartWasm && requested?.skwasmWasm && !requested?.mainDartJs) {
      return { ok: true, reason: null };
    }
    if (requested?.mainDartJs && !requested?.mainDartWasm) {
      return { ok: false, reason: `Requested --flutter-backend skwasm, but page fell back to dart2js (${observedBackend}): main.dart.js was requested without main.dart.wasm` };
    }
    return { ok: false, reason: `Requested --flutter-backend skwasm, but observed "${observedBackend}" (requested=${JSON.stringify(requested)})` };
  }
  if (policy === 'canvaskit') {
    if (observedBackend === 'canvaskit' && requested?.mainDartJs && requested?.canvasKitWasm && !requested?.mainDartWasm) {
      return { ok: true, reason: null };
    }
    if (requested?.mainDartWasm && !requested?.mainDartJs) {
      return { ok: false, reason: `Requested --flutter-backend canvaskit, but page loaded dart2wasm (${observedBackend}): main.dart.wasm was requested without main.dart.js; pass a JS-only build or --flutter-backend auto|skwasm` };
    }
    return { ok: false, reason: `Requested --flutter-backend canvaskit, but observed "${observedBackend}" (requested=${JSON.stringify(requested)})` };
  }
  if (observedBackend === 'unknown' || observedBackend === 'ambiguous-dual-requested') {
    return { ok: false, reason: `Could not unambiguously verify Flutter backend under --flutter-backend auto (observed="${observedBackend}", requested=${JSON.stringify(requested)})` };
  }
  return { ok: true, reason: null };
}

export function processInfoDeltas(beforeList, afterList) {
  if (!Array.isArray(beforeList) || !Array.isArray(afterList)) {
    return { available: false, reason: 'processInfo arrays unavailable' };
  }
  const keyOf = (p) => `${p?.type ?? 'unknown'}:${p?.id ?? 'unknown'}`;
  const beforeMap = new Map();
  for (const p of beforeList) {
    if (p && Number.isFinite(Number(p.cpuTime))) beforeMap.set(keyOf(p), { type: p.type ?? 'unknown', id: p.id, cpuTime: Number(p.cpuTime) });
  }
  const byType = {};
  const matched = [];
  const newProcesses = [];
  const exitedProcesses = [];
  const afterKeys = new Set();
  for (const p of afterList) {
    if (!p || !Number.isFinite(Number(p.cpuTime))) continue;
    const key = keyOf(p);
    afterKeys.add(key);
    const type = p.type ?? 'unknown';
    const afterCpu = Number(p.cpuTime);
    const prev = beforeMap.get(key);
    if (!prev) {
      newProcesses.push({ type, id: p.id, cpuTime: afterCpu });
      continue;
    }
    const delta = afterCpu - prev.cpuTime;
    const safeDelta = Number.isFinite(delta) ? delta : null;
    matched.push({ type, id: p.id, deltaSec: safeDelta });
    if (safeDelta != null) byType[type] = (byType[type] ?? 0) + safeDelta;
  }
  for (const [key, prev] of beforeMap.entries()) {
    if (!afterKeys.has(key)) exitedProcesses.push({ type: prev.type, id: prev.id, cpuTime: prev.cpuTime });
  }
  const totalMatchedCpuDeltaSec = Object.values(byType).reduce((a, b) => a + b, 0);
  return {
    available: true,
    matchedCount: matched.length,
    totalMatchedCpuDeltaSec,
    byTypeSec: byType,
    newProcesses,
    exitedProcesses,
    caveat: 'Browser-root CDP SystemInfo.getProcessInfo aggregates all Chromium processes/threads (including GPU process and Skwasm Web Workers) and cannot isolate per-widget cost. Processes started/exited mid-window are reported separately and excluded from matched totals.',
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

// Injected only for dedicated CanvasKit diagnostics. Worker contexts are out
// of reach of this probe. Never use an instrumented run as a timing baseline.
export function installWebGLCallProbe(scope = window) {
  const proto = scope.WebGL2RenderingContext.prototype;
  const names = ['createTexture', 'texStorage2D', 'texSubImage2D', 'bindFramebuffer',
    'framebufferTexture2D', 'linkProgram', 'drawArrays', 'drawElements',
    'drawArraysInstanced', 'drawElementsInstanced', 'readPixels'];
  let active = null;
  for (const name of names) {
    const original = proto[name];
    if (typeof original !== 'function') throw Error('Missing WebGL2 method ' + name);
    proto[name] = function (...args) {
      if (active) active[name]++;
      return Reflect.apply(original, this, args);
    };
  }
  scope.__galleryCalls = {
    start() { active = Object.fromEntries(names.map(key => [key, 0])); },
    stop() { const counts = active; active = null; return counts; },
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
  const findFlutterCanvas = () => {
    const pane = document.querySelector('flt-glass-pane');
    const sr = pane && pane.shadowRoot;
    const flutterView = document.querySelector('flutter-view');
    const viewSr = flutterView && flutterView.shadowRoot;
    const attempts = [
      ['flt-glass-pane.shadowRoot > flt-scene-host flt-scene flt-canvas-container canvas', () => sr && sr.querySelector('flt-scene-host flt-scene flt-canvas-container canvas')],
      ['flt-glass-pane.shadowRoot > flt-scene-host canvas', () => sr && sr.querySelector('flt-scene-host canvas')],
      ['flt-glass-pane.shadowRoot > canvas', () => sr && sr.querySelector('canvas')],
      ['flutter-view.shadowRoot > canvas', () => viewSr && viewSr.querySelector('canvas')],
      ['flt-glass-pane canvas', () => pane && pane.querySelector('canvas')],
      ['flutter-view canvas', () => flutterView && flutterView.querySelector('canvas')],
      ['flt-scene-host canvas', () => document.querySelector('flt-scene-host canvas')],
    ];
    for (const [selector, fn] of attempts) {
      let el = null;
      try { el = fn(); } catch { el = null; }
      if (el) {
        return {
          canvas: el, selector,
          hasGlassPane: !!pane, hasShadowRoot: !!sr, hasFlutterView: !!flutterView,
          hasSceneHost: !!((sr && sr.querySelector('flt-scene-host')) || (viewSr && viewSr.querySelector('flt-scene-host')) || document.querySelector('flt-scene-host')),
        };
      }
    }
    return {
      canvas: null, selector: null,
      hasGlassPane: !!pane, hasShadowRoot: !!sr, hasFlutterView: !!flutterView,
      hasSceneHost: !!((sr && sr.querySelector('flt-scene-host')) || (viewSr && viewSr.querySelector('flt-scene-host')) || document.querySelector('flt-scene-host')),
    };
  };
  const flutterReady = () => {
    const found = findFlutterCanvas();
    return !!(found.canvas && found.canvas.width > 0 && found.canvas.height > 0);
  };
  const flutterSized = () => {
    const found = findFlutterCanvas();
    const canvas = found.canvas;
    if (!canvas) return false;
    const rect = canvas.getBoundingClientRect();
    const vw = window.innerWidth || 0;
    const vh = window.innerHeight || 0;
    const dpr = window.devicePixelRatio || 1;
    // Reject the default HTML 300x150 placeholder canvas created by Skwasm
    // before its first layout/frame resize.
    return rect.width >= vw * 0.9 && rect.height >= vh * 0.9
      && canvas.width >= vw * dpr * 0.9 && canvas.height >= vh * dpr * 0.9;
  };
  const check = platform === 'react' ? reactReady : flutterReady;
  const glassReady = () => {
    const hosts = document.querySelectorAll('[data-glass-host]');
    for (const host of hosts) if (!host.hasAttribute('data-glass-ready')) return false;
    return true;
  };
  const finalCheck = platform === 'react' ? glassReady : flutterSized;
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
      const found = findFlutterCanvas();
      const canvas = found.canvas;
      return {
        mountAt: state.mountAt, readyAt: state.readyAt, now: performance.now(), readyState: document.readyState,
        fontsStatus: document.fonts ? document.fonts.status : 'unsupported',
        fontsSettled, probeErrors: state.probeErrors.slice(),
        reactRootChildren: document.querySelector('#root')?.children.length ?? 0,
        flutterCanvas: canvas ? { width: canvas.width, height: canvas.height, selector: found.selector } : null,
        flutterDom: { hasGlassPane: found.hasGlassPane, hasShadowRoot: found.hasShadowRoot, hasFlutterView: found.hasFlutterView, hasSceneHost: found.hasSceneHost },
        crossOriginIsolated: Boolean(window.crossOriginIsolated),
        hasSharedArrayBuffer: typeof SharedArrayBuffer === 'function',
        workerAvailable: typeof Worker === 'function',
        webAssemblyAvailable: typeof WebAssembly === 'object',
        supportsDart2Wasm: window._flutter && 'supportsDart2Wasm' in window._flutter ? Boolean(window._flutter.supportsDart2Wasm) : null,
        hasFlutterCanvasKit: Boolean(window.flutterCanvasKit),
        hasSkwasmInstance: Boolean(window._flutter_skwasmInstance),
        ...glassCounts(),
      };
    },
    start() { window.__galleryCalls?.start(); state.frames = []; state.collecting = true; return performance.now(); },
    stop() {
      state.collecting = false;
      return { frames: state.frames.slice(), stoppedAt: performance.now(), webglCalls: window.__galleryCalls?.stop() };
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

export function interactionCoverage(demo) {
  return { recipe: DEMO_RECIPES[demo] ?? 'generic-pointer-sweep',
    matched: Object.hasOwn(DEMO_RECIPES, demo) };
}

export function requireMatchedInteractions(demos, policy) {
  const missing = demos.filter(name => !interactionCoverage(name).matched);
  if (policy === 'matched' && missing.length) {
    throw new BenchmarkArgError('Missing component interaction recipes: ' + missing.join(', '));
  }
}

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

async function sampleProcessInfo(browserCdp) {
  if (!browserCdp) return null;
  try {
    const res = await browserCdp.send('SystemInfo.getProcessInfo');
    return Array.isArray(res?.processInfo) ? res.processInfo : null;
  } catch {
    return null;
  }
}

function resourceSummary(page) {
  return page.evaluate(() => {
    const nav = performance.getEntriesByType('navigation')[0];
    const entries = [];
    if (nav) entries.push({
      name: '(navigation)', path: '(navigation)', transferSize: nav.transferSize, encodedBodySize: nav.encodedBodySize,
      decodedBodySize: nav.decodedBodySize, duration: nav.duration,
    });
    for (const r of performance.getEntriesByType('resource')) {
      let path = r.name;
      try { path = new URL(r.name).pathname; } catch { /* keep raw */ }
      entries.push({
        name: path, path, transferSize: r.transferSize,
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
      resourcePaths: entries.filter(e => e.path !== '(navigation)').map(e => e.path),
    };
  });
}

async function renderProbe(page, platform, observedBackend = null) {
  return page.evaluate(({ kind, backend }) => {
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
        shaderReadiness: hosts.length > 0 ? (readyHosts === hosts.length ? 'data-glass-ready' : 'incomplete') : 'no-glass-host',
        shaderProofClaimed: false,
        reason: visible ? (hosts.length && readyHosts !== hosts.length ? `glass hosts not ready (${readyHosts}/${hosts.length})` : undefined) : 'root child has zero box or is hidden',
      };
    }
    const pane = document.querySelector('flt-glass-pane');
    const sr = pane && pane.shadowRoot;
    const flutterView = document.querySelector('flutter-view');
    const viewSr = flutterView && flutterView.shadowRoot;
    const attempts = [
      ['flt-glass-pane.shadowRoot > flt-scene-host flt-scene flt-canvas-container canvas', () => sr && sr.querySelector('flt-scene-host flt-scene flt-canvas-container canvas')],
      ['flt-glass-pane.shadowRoot > flt-scene-host canvas', () => sr && sr.querySelector('flt-scene-host canvas')],
      ['flt-glass-pane.shadowRoot > canvas', () => sr && sr.querySelector('canvas')],
      ['flutter-view.shadowRoot > canvas', () => viewSr && viewSr.querySelector('canvas')],
      ['flt-glass-pane canvas', () => pane && pane.querySelector('canvas')],
      ['flutter-view canvas', () => flutterView && flutterView.querySelector('canvas')],
      ['flt-scene-host canvas', () => document.querySelector('flt-scene-host canvas')],
    ];
    let canvas = null, canvasSelector = null;
    for (const [selector, fn] of attempts) {
      let el = null;
      try { el = fn(); } catch { el = null; }
      if (el) { canvas = el; canvasSelector = selector; break; }
    }
    if (!canvas || !(canvas.width > 0 && canvas.height > 0)) {
      return { ok: false, reason: 'missing Flutter rendering canvas or zero backing store', canvasSelector };
    }
    const rect = canvas.getBoundingClientRect();
    const hasSceneHost = !!((sr && sr.querySelector('flt-scene-host')) || (viewSr && viewSr.querySelector('flt-scene-host')) || document.querySelector('flt-scene-host'));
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
    const isSkwasm = backend === 'skwasm' || Boolean(window._flutter_skwasmInstance);
    return {
      ok: true,
      kind: isSkwasm ? 'skwasm-canvas' : 'canvaskit-scene-canvas',
      canvas: { width: canvas.width, height: canvas.height, cssWidth: Math.round(rect.width), cssHeight: Math.round(rect.height) },
      canvasSelector,
      sceneHost: hasSceneHost,
      flutterView: Boolean(flutterView),
      pixelProbe,
      shaderReadiness: 'unobserved-public-api',
      shaderProofClaimed: false,
      note: 'Canvas presence and optional 2D drawImage sample do NOT prove custom shader execution (vs BackdropFilter fallback) via public JS API. For Skwasm, OffscreenCanvas swap buffers may appear blank/uniform or throw on main-thread drawImage.',
    };
  }, { kind: platform, backend: observedBackend });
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

export function enforceContentionPolicy(policy, loads, cpus, phase) {
  if (policy === 'fail' && isContentionSuspected(loads, cpus)) {
    throw Error(`Host contention detected during ${phase}; this run is not accepted. Retry after competing work finishes.`);
  }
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
  requireMatchedInteractions(demos, cfg.interactionPolicy);
  fs.mkdirSync(outDir, { recursive: true });

  const hostStart = {
    platform: os.platform(), release: os.release(), arch: os.arch(),
    logicalCpus: os.cpus().length, totalMemBytes: os.totalmem(),
    loadavg: os.loadavg(), sampledAt: new Date().toISOString(),
  };
  enforceContentionPolicy(cfg.contentionPolicy, [hostStart.loadavg[0]], hostStart.logicalCpus, 'preflight');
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
  let browserCdp = null;
  let processCpuCapability = { available: false, reason: 'disabled via --process-cpu off' };
  if (cfg.processCpu) {
    try {
      browserCdp = await browser.newBrowserCDPSession();
      const probe = await browserCdp.send('SystemInfo.getProcessInfo');
      if (Array.isArray(probe?.processInfo) && probe.processInfo.length > 0) {
        processCpuCapability = { available: true, initialProcessCount: probe.processInfo.length };
      } else {
        processCpuCapability = { available: false, reason: 'SystemInfo.getProcessInfo returned no processes' };
        browserCdp = null;
      }
    } catch (error) {
      processCpuCapability = { available: false, reason: String(error) };
      browserCdp = null;
    }
  }
  const gpu = await gpuInfo(browser);
  const browserInfo = { executablePath: cfg.chromePath, version: browser.version?.() ?? 'unknown', launchArgs, gpu, processCpuCapability };
  const samples = [];
  const hostLoads = [hostStart.loadavg[0]];
  const startedAt = new Date().toISOString();
  const checkpoint = () => {
    fs.writeFileSync(join(outDir, 'raw.partial.json'), JSON.stringify({ config: cfg, samples }, null, 2));
  };
  try {
    for (const task of schedule) {
      const loadBefore = os.loadavg();
      const origin = task.platform === 'react' ? reactServer.url : flutterServer.url;
      const url = `${origin}/?demo=${encodeURIComponent(task.demo)}`;
      const context = await browser.newContext({
        viewport: { ...VIEWPORT }, deviceScaleFactor: DPR, colorScheme: task.theme,
        serviceWorkers: 'block', locale: 'en-US', timezoneId: 'UTC',
      });
      const page = await context.newPage();
      const pageErrors = [];
      let navResponses = [];
      const failedRequests = [];
      page.on('pageerror', error => pageErrors.push(String(error)));
      page.on('response', response => {
        try {
          const parsed = new URL(response.url());
          if (parsed.origin !== origin) return;
          const headers = response.headers();
          navResponses.push({
            path: parsed.pathname,
            status: response.status(),
            contentType: headers['content-type'] ?? null,
            coop: headers['cross-origin-opener-policy'] ?? null,
            coep: headers['cross-origin-embedder-policy'] ?? null,
            fromServiceWorker: response.fromServiceWorker(),
          });
        } catch { /* ignore non-http URLs */ }
      });
      page.on('requestfailed', req => {
        failedRequests.push({ url: req.url(), failure: req.failure()?.errorText ?? 'unknown' });
      });
      let sample;
      try {
        if (cfg.webglCalls) await context.addInitScript(installWebGLCallProbe);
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
        navResponses = [];
        await page.goto(url, { waitUntil: 'commit', timeout: navTimeout });
        const snap = await waitReady();
        const startupMs = snap.readyAt;
        if (!Number.isFinite(startupMs) || startupMs <= 0) throw Error(`Invalid readiness timestamp for ${task.platform} ${task.demo}`);
        const networkRaw = await resourceSummary(page);
        const navEntry = navResponses.find(r => r.path === '/' || r.path === '/index.html') ?? navResponses[0] ?? null;
        const crossOriginHeadersObserved = {
          coop: navEntry?.coop ?? null,
          coep: navEntry?.coep ?? null,
          coopOk: String(navEntry?.coop ?? '').toLowerCase() === 'same-origin',
          coepOk: String(navEntry?.coep ?? '').toLowerCase() === 'credentialless',
        };
        let flutterRuntime = null;
        if (task.platform === 'flutter') {
          // Combine live Playwright response events (which carry Content-Type
          // and HTTP status) with Resource Timing paths (which also capture
          // cache-served entries).
          const combined = [
            ...navResponses,
            ...(networkRaw.resourcePaths ?? []).map(p => ({ path: p, status: null, contentType: null })),
          ];
          const classified = classifyFlutterBackend(combined);
          const policyCheck = validateFlutterBackendPolicy(cfg.flutterBackend, classified);
          if (!policyCheck.ok) {
            throw Error(`${policyCheck.reason}; failedRequests=${JSON.stringify(failedRequests)}`);
          }
          flutterRuntime = {
            requestedPolicy: cfg.flutterBackend,
            ...classified,
            crossOriginIsolated: snap.crossOriginIsolated,
            hasSharedArrayBuffer: snap.hasSharedArrayBuffer,
            workerAvailable: snap.workerAvailable,
            webAssemblyAvailable: snap.webAssemblyAvailable,
            supportsDart2Wasm: snap.supportsDart2Wasm,
            hasFlutterCanvasKit: snap.hasFlutterCanvasKit,
            hasSkwasmInstance: snap.hasSkwasmInstance,
            flutterDom: snap.flutterDom,
            flutterCanvasSelector: snap.flutterCanvas?.selector ?? null,
            crossOriginHeadersObserved,
          };
        }
        const render = await renderProbe(page, task.platform, flutterRuntime?.observedBackend ?? null);
        if (!render.ok) throw Error(`Readiness render gate failed for ${task.platform} ${task.demo}: ${render.reason || JSON.stringify(render)}`);
        if (task.platform === 'flutter' && flutterRuntime?.observedBackend === 'canvaskit'
          && render.pixelProbe?.available && render.pixelProbe.nonUniform === false) {
          throw Error(`CanvasKit canvas pixel probe is uniform/blank for ${task.demo}; refusing to time a possible fallback or unpainted canvas`);
        }
        await sleep(cfg.settleMs);
        const network = await resourceSummary(page);
        const { resourcePaths: _omitPaths, ...networkSummary } = network;

        const cdpPassiveBefore = await cdpMetrics(cdp);
        const procPassiveBefore = await sampleProcessInfo(browserCdp);
        const passiveStartedAt = await page.evaluate(() => window.__bench.start());
        await sleep(cfg.sampleMs);
        const passiveStopped = await page.evaluate(() => window.__bench.stop());
        const procPassiveAfter = await sampleProcessInfo(browserCdp);
        const cdpPassiveAfter = await cdpMetrics(cdp);

        const plan = interactionPlan(task.demo, cfg.sampleMs);
        const cdpInteractionBefore = cdpPassiveAfter;
        const procInteractionBefore = procPassiveAfter;
        const interactionStartedAt = await page.evaluate(() => window.__bench.start());
        const pointer = await runPlan(page, plan);
        const interactionStopped = await page.evaluate(() => window.__bench.stop());
        const procInteractionAfter = await sampleProcessInfo(browserCdp);
        const cdpInteractionAfter = await cdpMetrics(cdp);

        const passiveDurationMs = passiveStopped.stoppedAt - passiveStartedAt;
        if (cfg.webglCalls && (!passiveStopped.webglCalls || !interactionStopped.webglCalls)) {
          throw Error('WebGL2 call probe failed to install');
        }
        const interactionDurationMs = interactionStopped.stoppedAt - interactionStartedAt;
        const passiveFrames = frameStats(passiveStopped.frames);
        const interactionFrames = frameStats(interactionStopped.frames);
        const passiveDeltas = deltaMetrics(cdpPassiveBefore, cdpPassiveAfter);
        const interactionDeltas = deltaMetrics(cdpInteractionBefore, cdpInteractionAfter);
        const passiveProcessCpu = cfg.processCpu && browserCdp
          ? processInfoDeltas(procPassiveBefore, procPassiveAfter)
          : { available: false, reason: processCpuCapability.reason };
        const interactionProcessCpu = cfg.processCpu && browserCdp
          ? processInfoDeltas(procInteractionBefore, procInteractionAfter)
          : { available: false, reason: processCpuCapability.reason };
        const loadAfter = os.loadavg();
        hostLoads.push(loadAfter[0]);
        const platformLabel = task.platform === 'react'
          ? 'React reference build'
          : `Flutter ${flutterRuntime.observedCompileTarget} (${flutterRuntime.observedRenderer} observed)`;
        sample = {
          order: task.order, demo: task.demo, theme: task.theme, platform: task.platform,
          platformLabel,
          repetition: task.repetition, mode: task.mode, url: `/?demo=${task.demo}`,
          crossOriginIsolation: {
            crossOriginIsolated: snap.crossOriginIsolated,
            hasSharedArrayBuffer: snap.hasSharedArrayBuffer,
            workerAvailable: snap.workerAvailable,
            ...crossOriginHeadersObserved,
          },
          flutterRuntime,
          startup: {
            ms: startupMs, mountMs: snap.mountAt, readyState: snap.readyState, fontsStatus: snap.fontsStatus,
            readyAt: snap.readyAt, glassHosts: snap.glassHosts, glassReadyHosts: snap.glassReadyHosts,
            renderProbe: render,
          },
          host: { loadavgBefore: loadBefore, loadavgAfter: loadAfter, logicalCpus: hostStart.logicalCpus },
          wasmLinearMemoryBytes: null,
          wasmGcHeapBytes: null,
          gpuMemoryBytes: null,
          network: networkSummary,
          failedRequests,
          phases: {
            passive: {
              durationMs: passiveDurationMs, frames: passiveFrames,
              cdp: { before: cdpPassiveBefore, after: cdpPassiveAfter, deltas: passiveDeltas },
              processCpu: passiveProcessCpu,
              ...(cfg.webglCalls ? { webglCalls: passiveStopped.webglCalls } : {}),
            },
            interaction: {
              id: plan.id, description: plan.description, durationMs: interactionDurationMs,
              pointerEventsSent: pointer.sent, pointerElapsedMs: pointer.elapsedMs,
              frames: interactionFrames,
              cdp: { before: cdpInteractionBefore, after: cdpInteractionAfter, deltas: interactionDeltas },
              processCpu: interactionProcessCpu,
              ...(cfg.webglCalls ? { webglCalls: interactionStopped.webglCalls } : {}),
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
  const observedFlutterBackends = [...new Set(samples.filter(s => s.platform === 'flutter').map(s => s.flutterRuntime?.observedBackend).filter(Boolean))];
  const report = {
    schema: 'benchmark_gallery/2',
    generatedAt: new Date().toISOString(),
    startedAt, finishedAt: new Date().toISOString(),
    host: { ...hostStart, end: hostEnd },
    browser: browserInfo,
    config: {
      viewport: { ...VIEWPORT }, dpr: DPR, compression: cfg.compression,
      sampleMs: cfg.sampleMs, settleMs: cfg.settleMs, repetitions: cfg.repetitions,
      seed: cfg.seed, themes: cfg.themes, platforms: cfg.platforms, modes: cfg.modes,
      flutterBackendPolicy: cfg.flutterBackend, processCpu: cfg.processCpu, webglCalls: !!cfg.webglCalls,
      contentionPolicy: cfg.contentionPolicy ?? 'record',
      interactionPolicy: cfg.interactionPolicy ?? 'allow-generic',
      crossOriginHeaders: { ...CROSS_ORIGIN_HEADERS },
      demos, readyTimeoutMs: cfg.readyTimeoutMs,
      node: process.version,
      platformNote: 'serviceWorkers blocked; COOP same-origin + COEP credentialless + application/wasm MIME served on both origins; fresh ephemeral context per sample; warm mode performs one unmeasured prior navigation in the same context; one Chromium process, tasks strictly sequential (no concurrent pages)',
      cacheHeaderNote: 'Local benchmark server sends Cache-Control: public, max-age=31536000 for reproducible warm HTTP cache behavior, which differs from production hosting no-cache headers in tool/hosting/gallery.inc.',
      measurementOverhead: 'No CDP Tracing, no screenshots, no readPixels, no fake timers. One rAF probe loop runs from document start; CDP Performance.getMetrics and optional browser-root SystemInfo.getProcessInfo snapshots are taken only at phase boundaries outside the frame windows. A one-time DOM/canvas render probe runs after readiness and before settle (outside measured windows).',
    },
    labels: {
      react: 'React reference build',
      flutter: observedFlutterBackends.length
        ? `Flutter observed backend(s): ${observedFlutterBackends.join(', ')}`
        : flutterRenderer.label,
      flutterArtifactLabel: flutterRenderer.label,
      flutterCompileTarget: flutterRenderer.compileTarget,
      flutterRenderer: flutterRenderer.renderer,
      flutterObservedBackends: observedFlutterBackends,
      flutterNote: flutterRenderer.note,
    },
    readiness: { react: READINESS.react, flutter: READINESS.flutter, caveat: READINESS.caveat },
    memoryLimitations: MEMORY_LIMITATIONS,
    limitations: [
      FLUTTER_HEAP_LIMITATION,
      'CDP Performance durations describe the renderer main thread only: TaskDuration, ScriptDuration, LayoutDuration and RecalcStyleDuration. Flutter paints into a CanvasKit or Skwasm canvas, so its near-zero DOM layout/style deltas are NOT evidence of less layout or paint work; Skwasm Web Workers and Skia/WebGL/Metal GPU work run off the main thread. Do not compare React main-thread ScriptDuration directly against Flutter Skwasm main-thread ScriptDuration without process-level CPU deltas.',
      'Browser-root CDP SystemInfo.getProcessInfo CPU deltas (when available) aggregate all Chromium processes/threads (including gpu-process and renderer workers). They help expose off-main-thread Skwasm and GPU work, but cannot isolate per-widget cost or exclude background browser housekeeping.',
      'Raw >16.67 ms rAF interval count fires on healthy 60 Hz frames due to normal 16.7-16.8 ms callback jitter. Interpret >20 ms (slight miss), >33.33 ms (dropped 60 Hz frame / 2+ vsyncs), and >50 ms (severe stall / 3+ vsyncs) alongside raw >16.67 ms. rAF timestamps are callback pacing on headless Chrome, not GPU presentation timestamps or input-to-photon latency.',
      'Startup readiness definitions differ by framework (see readiness). They are deterministic milestones, not equivalent user-perceived first paint. No shader-compilation proof (vs BackdropFilter fallback) is claimed for Flutter because public JS API does not expose per-widget fallback state.',
      'Desktop headless Chrome with ANGLE/Metal is NOT representative of mobile Chrome/Android GPUs, touch latency, thermal throttling, or real display compositor vsync.',
      'Wasm linear memory, Dart WasmGC heap, Skwasm Web Worker heaps, and GPU memory are NOT measured (wasmLinearMemoryBytes, wasmGcHeapBytes, gpuMemoryBytes are all null).',
      'Local server sends Cache-Control: public, max-age=31536000 for reproducible warm HTTP cache behavior, which differs from production hosting no-cache headers.',
      'With repetitions=3 (n=3), across-repetition p95 is close to the observed maximum; report medians, IQRs, and min-max ranges rather than treating n=3 p95 as a reliable tail estimate.',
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
    demoInteractionMap: Object.fromEntries(demos.map(d => [d, interactionCoverage(d)])),
    samples,
  };
  fs.writeFileSync(join(outDir, 'raw.json'), JSON.stringify(report, null, 2));
  const summary = buildSummary(report);
  fs.writeFileSync(join(outDir, 'summary.md'), summary);
  try { fs.unlinkSync(join(outDir, 'raw.partial.json')); } catch { /* optional */ }
  enforceContentionPolicy(cfg.contentionPolicy, hostLoads, hostStart.logicalCpus, 'measurement (raw.json and summary.md retained)');
  return { report, summary };
}

// ---------- summary ----------
const fmt = (value, digits = 1) => value == null || !Number.isFinite(value) ? '—' : Number(value).toFixed(digits);
const fmtBytes = (bytes) => {
  if (bytes == null || !Number.isFinite(bytes)) return '—';
  const abs = Math.abs(bytes);
  if (abs >= 1048576) return `${(bytes / 1048576).toFixed(2)} MiB`;
  if (abs >= 1024) return `${(bytes / 1024).toFixed(1)} KiB`;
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
  if (config.webglCalls) {
    lines.push('# CanvasKit WebGL2 diagnostics', '',
      'Main-thread API calls only. Instrumentation changes timing. These counts do not measure GPU time or memory.', '',
      '| Demo | Theme | Repetition | Window | Textures created | Framebuffer binds | Programs linked | Draws |',
      '|---|---|---:|---|---:|---:|---:|---:|');
    for (const sample of report.samples) {
      for (const [phase, window] of Object.entries(sample.phases)) {
        const c = window.webglCalls;
        const draws = c.drawArrays + c.drawElements + c.drawArraysInstanced + c.drawElementsInstanced;
        lines.push([sample.demo, sample.theme, sample.repetition, phase, c.createTexture,
          c.bindFramebuffer, c.linkProgram, draws].join(' | '));
      }
    }
    return lines.join('\n') + '\n';
  }
  lines.push('# Browser cost benchmark summary', '');
  lines.push(`- Generated: ${report.generatedAt}`);
  lines.push(`- Scope: ${config.demos.length} demo(s) [${config.demos.join(', ')}], themes ${config.themes.join('/')}, platforms ${config.platforms.join('/')}, modes ${config.modes.join('/')}, ${config.repetitions} repetitions, seed ${config.seed}.`);
  lines.push(`- Viewport: ${config.viewport.width}×${config.viewport.height} CSS px, DPR ${config.dpr}; sample window ${config.sampleMs} ms passive + ${config.sampleMs} ms pointer interaction, settle ${config.settleMs} ms; server compression: ${config.compression}.`);
  lines.push(`- Cross-origin isolation headers (both origins): COOP \`${config.crossOriginHeaders?.['Cross-Origin-Opener-Policy'] ?? 'none'}\`, COEP \`${config.crossOriginHeaders?.['Cross-Origin-Embedder-Policy'] ?? 'none'}\`. Flutter backend policy: \`${config.flutterBackendPolicy ?? 'auto'}\`; observed: ${(labels.flutterObservedBackends ?? []).join(', ') || 'none'}.`);
  lines.push(`- Host: ${host.logicalCpus} logical CPUs, loadavg(1m/5m/15m) start ${host.loadavg.map(v => v.toFixed(2)).join('/')} → end ${host.end.loadavg.map(v => v.toFixed(2)).join('/')}; max 1-min sample load ${fmt(host.end.contention.maxLoad1, 2)}; background compilation contention suspected: **${host.end.contention.suspected ? 'YES' : 'no'}** (${host.end.contention.heuristic}).`);
  const gpu = report.browser?.gpu;
  const procCap = report.browser?.processCpuCapability;
  lines.push(`- Browser: ${report.browser?.version ?? 'unknown'} at \`${report.browser?.executablePath ?? '—'}\`; launch args: ${(report.browser?.launchArgs ?? []).join(' ') || 'none'}; GPU renderer: ${gpu?.renderer ?? 'unavailable'}${gpu?.swiftshader ? ' (software/SwiftShader)' : gpu ? ' (hardware/ANGLE)' : ''}; process CPU deltas: ${procCap?.available ? 'enabled (CDP SystemInfo.getProcessInfo)' : `unavailable (${procCap?.reason ?? 'not sampled'})`}.`);
  lines.push(`- Labels: ${labels.react}; ${labels.flutter} (disk artifact: ${labels.flutterArtifactLabel ?? labels.flutter}). ${labels.flutterNote}`);
  lines.push(`- Acceptance policies: host contention=${config.contentionPolicy ?? 'record'}, interactions=${config.interactionPolicy ?? 'allow-generic'}.`);
  lines.push(`- Overhead disclosure: ${config.measurementOverhead}`);
  lines.push(`- Cache disclosure: ${config.cacheHeaderNote ?? 'max-age=31536000'}`);
  lines.push(`- React tree sha256 \`${artifacts.react.treeSha256}\` (${artifacts.react.fileCount} files, ${fmtBytes(artifacts.react.rawBytes)}); Flutter tree sha256 \`${artifacts.flutter.treeSha256}\` (${artifacts.flutter.fileCount} files, ${fmtBytes(artifacts.flutter.rawBytes)}). Artifacts unchanged during run.`);
  lines.push(`- Sample order: ${report.schedule.total} seeded interleaved tasks recorded in raw.json schedule.order.`, '');
  const flutterSamples = report.samples.filter(s => s.platform === 'flutter' && s.flutterRuntime);
  if (flutterSamples.length) {
    lines.push('## Verified Flutter runtime backends (from actual network requests)', '');
    const backends = [...new Set(flutterSamples.map(s => s.flutterRuntime.observedBackend))];
    const coiCount = flutterSamples.filter(s => s.flutterRuntime.crossOriginIsolated).length;
    const sabCount = flutterSamples.filter(s => s.flutterRuntime.hasSharedArrayBuffer).length;
    const workerCount = flutterSamples.filter(s => s.flutterRuntime.workerAvailable).length;
    const selectors = [...new Set(flutterSamples.map(s => s.flutterRuntime.flutterCanvasSelector).filter(Boolean))];
    lines.push(`- Observed backend(s): ${backends.join(', ')} (${flutterSamples.length}/${flutterSamples.length} passed \`--flutter-backend ${config.flutterBackendPolicy ?? 'auto'}\` network verification).`);
    lines.push(`- Cross-origin isolated: ${coiCount}/${flutterSamples.length}; \`SharedArrayBuffer\`: ${sabCount}/${flutterSamples.length}; \`Worker\`: ${workerCount}/${flutterSamples.length}.`);
    lines.push(`- Matched canvas selector(s): ${selectors.map(s => `\`${s}\``).join(', ') || 'none'}.`);
    lines.push(`- Shader compilation proof: **not claimed** (\`unobserved-public-api\`).`, '');
  }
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
  lines.push('Raw `>16.67 ms` fires on healthy 60 Hz rAF jitter (16.7–16.8 ms); `>20 ms`, `>33.33 ms`, and `>50 ms` provide nominal jitter tolerance.', '');
  header(['demo / theme', 'platform', 'frames', 'p50 ms', 'p95 ms', 'p99 ms', '>16.67', '>20', '>33.33', '>50', 'rAF/s', 'Task ms/s', 'Script ms/s', 'Layout ms/s', 'Recalc ms/s']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
      const idle = (pick) => median(xs.map(s => pick(s.idleRendererWork)));
      const frames = (pick) => median(xs.map(s => pick(s.phases.passive.frames)));
      row([dt, platform,
        fmt(frames(f => f.frames), 0), fmt(frames(f => f.p50Ms)), fmt(frames(f => f.p95Ms)), fmt(frames(f => f.p99Ms)),
        fmt(frames(f => f.over16_67ms), 0), fmt(frames(f => f.over20ms), 0), fmt(frames(f => f.over33_33ms), 0), fmt(frames(f => f.over50ms), 0),
        fmt(idle(w => w.rafCallbacksPerSecond)), fmt(idle(w => w.taskMsPerSecond)), fmt(idle(w => w.scriptMsPerSecond)),
        fmt(idle(w => w.layoutMsPerSecond)), fmt(idle(w => w.recalcStyleMsPerSecond))]);
    }
  }
  lines.push('');

  lines.push('## Matched real pointer interaction: frame pacing and CDP main-thread deltas (median)', '');
  header(['demo / theme', 'platform', 'recipe', 'p50 ms', 'p95 ms', 'p99 ms', '>16.67', '>20', '>33.33', '>50', 'Task ms', 'Script ms', 'Layout ms', 'Recalc ms', 'JS heap Δ', 'DOM Nodes Δ', 'Documents Δ']);
  for (const dt of demoThemes) {
    const [demo, theme] = dt.split('|');
    for (const platform of config.platforms) {
      const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
      const medPhase = (pick) => median(xs.map(s => pick(s.phases.interaction)));
      const medDelta = (key) => median(xs.map(s => s.phases.interaction.cdp.deltas[key]));
      row([dt, platform, xs[0]?.phases.interaction.id ?? '—',
        fmt(medPhase(p => p.frames.p50Ms)), fmt(medPhase(p => p.frames.p95Ms)), fmt(medPhase(p => p.frames.p99Ms)),
        fmt(medPhase(p => p.frames.over16_67ms), 0), fmt(medPhase(p => p.frames.over20ms), 0), fmt(medPhase(p => p.frames.over33_33ms), 0), fmt(medPhase(p => p.frames.over50ms), 0),
        fmtDuration(medDelta('TaskDuration')), fmtDuration(medDelta('ScriptDuration')), fmtDuration(medDelta('LayoutDuration')), fmtDuration(medDelta('RecalcStyleDuration')),
        fmtBytes(medDelta('JSHeapUsedSize')), fmt(medDelta('Nodes'), 0), fmt(medDelta('Documents'), 0)]);
    }
  }
  lines.push('');

  const hasProcessCpu = report.samples.some(s => s.phases.passive.processCpu?.available || s.phases.interaction.processCpu?.available);
  if (hasProcessCpu) {
    lines.push('## Browser-root CDP process CPU deltas (median ms; includes workers & GPU process)', '');
    lines.push('Aggregates all matched Chromium processes via `SystemInfo.getProcessInfo` (not per-widget attribution; started/exited PIDs excluded).', '');
    header(['demo / theme', 'platform', 'passive total ms', 'passive renderer ms', 'passive gpu ms', 'passive browser ms', 'interaction total ms', 'interaction renderer ms', 'interaction gpu ms', 'interaction browser ms']);
    for (const dt of demoThemes) {
      const [demo, theme] = dt.split('|');
      for (const platform of config.platforms) {
        const xs = report.samples.filter(s => s.demo === demo && s.theme === theme && s.platform === platform);
        const cpuMs = (phase, key) => median(xs.map(s => {
          const pc = s.phases[phase].processCpu;
          if (!pc?.available) return null;
          const v = key === 'total'
            ? pc.totalMatchedCpuDeltaSec
            : key === 'gpu'
              ? (pc.byTypeSec?.GPU ?? pc.byTypeSec?.['gpu-process'])
              : pc.byTypeSec?.[key];
          return Number.isFinite(v) ? v * 1000 : null;
        }));
        row([dt, platform,
          fmt(cpuMs('passive', 'total')), fmt(cpuMs('passive', 'renderer')), fmt(cpuMs('passive', 'gpu')), fmt(cpuMs('passive', 'browser')),
          fmt(cpuMs('interaction', 'total')), fmt(cpuMs('interaction', 'renderer')), fmt(cpuMs('interaction', 'gpu')), fmt(cpuMs('interaction', 'browser'))]);
      }
    }
    lines.push('');
  }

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
  lines.push('', '## Memory exclusions (explicit)', '');
  lines.push(`- Reported metric: ${MEMORY_LIMITATIONS.reportedMetric}.`);
  lines.push(`- Excluded (React): ${MEMORY_LIMITATIONS.excludedReact.join(', ')}.`);
  lines.push(`- Excluded (Flutter dart2js/CanvasKit): ${MEMORY_LIMITATIONS.excludedFlutterCanvasKit.join(', ')}.`);
  lines.push(`- Excluded (Flutter dart2wasm/Skwasm): ${MEMORY_LIMITATIONS.excludedFlutterSkwasm.join(', ')}.`);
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
