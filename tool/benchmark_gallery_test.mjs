import assert from 'node:assert/strict';
import test from 'node:test';
import { createServer as createHttpServer, request as httpRequest } from 'node:http';
import { createServer as createNetServer } from 'node:net';
import { mkdtempSync, mkdirSync, writeFileSync, symlinkSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  installWebGLCallProbe, parseArgs, BenchmarkArgError, DEFAULT_CONFIG, VIEWPORT, MIN_SAMPLE_MS, MIN_REPETITIONS,
  resolveSafePath, createStaticServer, percentile, frameStats, deltaMetrics, median, iqr,
  seededRandom, makeSchedule, inspectFlutterArtifact, discoverDemoNames, interactionPlan, interactionCoverage, requireMatchedInteractions,
  isContentionSuspected, enforceContentionPolicy, READINESS, NEW_SIX, FLUTTER_HEAP_LIMITATION,
  CROSS_ORIGIN_HEADERS, FLUTTER_BACKENDS, MEMORY_LIMITATIONS,
  classifyFlutterBackend, validateFlutterBackendPolicy, processInfoDeltas, buildSummary,
} from './benchmark_gallery.mjs';

function rawGet(port, path, { method = 'GET', headers = {} } = {}) {
  return new Promise((resolve, reject) => {
    const req = httpRequest({ host: '127.0.0.1', port, path, method, headers }, res => {
      const chunks = [];
      res.on('data', c => chunks.push(c));
      res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, body: Buffer.concat(chunks) }));
    });
    req.on('error', reject);
    req.end();
  });
}

test('parseArgs defaults preserve the required viewport, timing floor and seedable repetitions', () => {
  const cfg = parseArgs([]);
  assert.deepEqual(cfg.viewport ?? VIEWPORT, { width: 680, height: 520 });
  assert.equal(cfg.sampleMs, 1500);
  assert.ok(cfg.sampleMs >= MIN_SAMPLE_MS);
  assert.equal(cfg.repetitions, 3);
  assert.ok(cfg.repetitions >= MIN_REPETITIONS);
  assert.equal(cfg.flutterBackend, 'auto');
  assert.equal(cfg.processCpu, true);
  assert.deepEqual(cfg.themes, ['light', 'dark']);
  assert.deepEqual(cfg.modes, ['cold', 'warm']);
  assert.equal(cfg.demos, null);
  const custom = parseArgs(['--demos', 'glass-tabs-vertical,glass-tab-bar-lens', '--themes', 'light',
    '--platforms', 'flutter,react', '--modes', 'warm', '--flutter-backend', 'skwasm',
    '--process-cpu', 'off', '--repetitions=4', '--sample-ms', '2000', '--seed', '7']);
  assert.deepEqual(custom.demos, ['glass-tabs-vertical', 'glass-tab-bar-lens']);
  assert.deepEqual(custom.platforms, ['flutter', 'react']);
  assert.deepEqual(custom.modes, ['warm']);
  assert.equal(custom.flutterBackend, 'skwasm');
  assert.equal(custom.processCpu, false);
  assert.equal(custom.repetitions, 4);
  assert.equal(custom.sampleMs, 2000);
  assert.equal(custom.seed, 7);
});

test('parseArgs rejects invalid arguments with meaningful messages', () => {
  const cases = [
    [['--sample-ms', '999'], /between 1000|at least 1000/],
    [['--sample-ms', '1.5'], /integer/],
    [['--repetitions', '2'], /between 3|at least 3/],
    [['--themes', 'light,sepia'], /not one of/],
    [['--modes', 'lukewarm'], /not one of/],
    [['--platforms', 'svelte'], /not one of/],
    [['--flutter-backend', 'webgl'], /--flutter-backend must be one of/],
    [['--process-cpu', 'maybe'], /--process-cpu must be on or off/],
    [['--demos', '../escape'], /unsafe demo name/],
    [['--compression', 'zstd'], /gzip or identity/],
    [['--seed', 'abc'], /integer/],
    [['--unknown', 'x'], /Unknown option/],
    [['stray'], /Unexpected argument/],
    [['--out'], /requires a value/],
  ];
  for (const [argv, pattern] of cases) {
    assert.throws(() => parseArgs(argv), error => error instanceof BenchmarkArgError && pattern.test(error.message), argv.join(' '));
  }
});

test('resolveSafePath rejects traversal, escapes, bad encodings and symlinks outside the root', async () => {
  const base = mkdtempSync(join(tmpdir(), 'bench-gallery-'));
  const root = join(base, 'root');
  mkdirSync(join(root, 'assets'), { recursive: true });
  writeFileSync(join(root, 'index.html'), '<!doctype html><title>ok</title>');
  writeFileSync(join(root, 'assets', 'app.js'), 'export const ok = 1;\n');
  writeFileSync(join(base, 'secret.txt'), 'TOP-SECRET');
  symlinkSync(join(base, 'secret.txt'), join(root, 'escape.txt'));
  try {
    assert.equal(resolveSafePath(root, '/').relative, 'index.html', "'/' maps to index.html");
    assert.equal(resolveSafePath(root, '/assets'), null, 'directory is not a file');
    assert.equal(resolveSafePath(root, '/index.html').relative, 'index.html');
    assert.equal(resolveSafePath(root, '/assets/app.js').relative, 'assets/app.js');
    for (const bad of ['/../secret.txt', '/..%2fsecret.txt', '/%2e%2e/secret.txt', '/assets/..%2f..%2fsecret.txt',
      '/escape.txt', '/assets%5c..%5csecret.txt', '/%00index.html', 'relative.js', '/%zz']) {
      assert.equal(resolveSafePath(root, bad), null, bad);
    }
    const server = await createStaticServer(root, { compression: 'gzip' });
    try {
      const rootRes = await rawGet(server.port, '/?demo=glass-tabs-vertical');
      assert.equal(rootRes.status, 200);
      assert.equal(rootRes.headers['cross-origin-opener-policy'], 'same-origin');
      assert.equal(rootRes.headers['cross-origin-embedder-policy'], 'credentialless');
      writeFileSync(join(root, 'assets', 'test.wasm'), Buffer.from([0x00, 0x61, 0x73, 0x6d]));
      const wasmRes = await rawGet(server.port, '/assets/test.wasm');
      assert.equal(wasmRes.status, 200);
      assert.equal(wasmRes.headers['content-type'], 'application/wasm');
      assert.equal(wasmRes.headers['cross-origin-opener-policy'], 'same-origin');
      assert.equal(wasmRes.headers['cross-origin-embedder-policy'], 'credentialless');
      const nested = await rawGet(server.port, '/assets/app.js', { headers: { 'Accept-Encoding': 'gzip' } });
      assert.equal(nested.status, 200);
      assert.equal(nested.headers['content-encoding'], 'gzip');
      assert.ok(Number(nested.headers['content-length']) > 0);
      assert.ok(Number(nested.headers['content-length']) < readFileSync(join(root, 'assets/app.js')).length + 32);
      const index = await rawGet(server.port, '/');
      assert.match(index.body.toString(), /<title>ok<\/title>/);
      for (const path of ['/..%2fsecret.txt', '/%2e%2e/secret.txt', '/escape.txt', '/assets/../../secret.txt', '/%00']) {
        const res = await rawGet(server.port, path);
        assert.ok([400, 404].includes(res.status), `${path} -> ${res.status}`);
        assert.ok(!res.body.toString().includes('TOP-SECRET'), path);
      }
      assert.equal((await rawGet(server.port, '/index.html', { method: 'POST' })).status, 405);
      assert.equal((await rawGet(server.port, '/index.html', { method: 'HEAD' })).status, 200);
    } finally { await server.close(); }
  } finally { rmSync(base, { recursive: true, force: true }); }
});

test('frameStats computes percentiles, >16.67 ms count and handles sparse samples', () => {
  assert.equal(percentile([], 50), null);
  assert.equal(percentile([10, 20, 30, 40], 50), 25);
  assert.equal(percentile([10, 20, 30, 40], 95), 38.5);
  assert.ok(Math.abs(percentile([10, 20, 30, 40], 99) - 39.7) < 1e-9);
  const stats = frameStats([0, 10, 30, 60, 100]);
  assert.equal(stats.frames, 5);
  assert.equal(stats.intervals, 4);
  assert.equal(stats.windowMs, 100);
  assert.equal(stats.p50Ms, 25);
  assert.equal(stats.minMs, 10);
  assert.equal(stats.maxMs, 40);
  assert.equal(stats.meanIntervalMs, 25);
  assert.equal(stats.over16_67ms, 3);
  assert.equal(stats.over20ms, 2);
  assert.equal(stats.over33_33ms, 1);
  assert.equal(stats.over50ms, 0);
  assert.equal(stats.fps, 40);
  const boundary = frameStats([0, 16.67, 36.67, 70.0, 120.0, 170.01]);
  assert.equal(boundary.over16_67ms, 4);
  assert.equal(boundary.over20ms, 3);
  assert.equal(boundary.over33_33ms, 2);
  assert.equal(boundary.over50ms, 1);
  const empty = frameStats([]);
  assert.equal(empty.frames, 0);
  assert.equal(empty.p50Ms, null);
  assert.equal(empty.over16_67ms, 0);
  assert.equal(empty.over20ms, 0);
  assert.equal(empty.over33_33ms, 0);
  assert.equal(empty.over50ms, 0);
  const single = frameStats([12]);
  assert.equal(single.p50Ms, null);
  assert.equal(single.windowMs, 0);
  assert.throws(() => frameStats('nope'), /must be an array/);
});

test('deltaMetrics and median/iqr report signed deltas and dispersion', () => {
  const delta = deltaMetrics({ TaskDuration: 1, ScriptDuration: 0.5, Nodes: 10, JSHeapUsedSize: 100 },
    { TaskDuration: 1.25, ScriptDuration: 0.25, Nodes: 8, JSHeapUsedSize: 60 });
  assert.equal(delta.TaskDuration, 0.25);
  assert.equal(delta.ScriptDuration, -0.25);
  assert.equal(delta.Nodes, -2);
  assert.equal(delta.JSHeapUsedSize, -40);
  assert.equal(delta.LayoutDuration, null);
  assert.equal(median([3, 1, 2]), 2);
  assert.equal(median([4, 1, 3, 2]), 2.5);
  assert.equal(median([]), null);
  assert.equal(iqr([1, 2, 3, 4, 5]), 2);
  assert.equal(iqr([]), null);
});

test('makeSchedule is seeded, complete, order-recorded and alternates platform order across repetitions', () => {
  const args = { demos: ['glass-tabs-vertical'], themes: ['light'], platforms: ['react', 'flutter'], modes: ['cold', 'warm'], repetitions: 3, seed: 20261228 };
  const a = makeSchedule(args), b = makeSchedule(args), c = makeSchedule({ ...args, seed: 99 });
  assert.deepEqual(a, b);
  assert.notDeepEqual(a, c);
  assert.equal(a.length, 12);
  assert.deepEqual(a.map(t => t.order), Array.from({ length: 12 }, (_, i) => i + 1));
  assert.deepEqual(new Set(a.map(t => `${t.platform}/${t.mode}/${t.repetition}`)).size, 12);
  const rep = n => a.filter(t => t.repetition === n).map(t => t.platform);
  assert.deepEqual(rep(1), ['flutter', 'flutter', 'react', 'react']);
  assert.deepEqual(rep(2), ['react', 'react', 'flutter', 'flutter']);
  assert.deepEqual(rep(3), ['flutter', 'flutter', 'react', 'react']);
  const oddSeed = makeSchedule({ ...args, seed: 1 });
  assert.deepEqual(oddSeed.filter(t => t.repetition === 1).map(t => t.platform), ['react', 'react', 'flutter', 'flutter']);
  assert.equal(seededRandom(1)(), seededRandom(1)());
  assert.throws(() => makeSchedule({ ...args, demos: [] }), /at least one demo/);
});

test('artifact helpers detect dart2js CanvasKit and dual-target Wasm artifacts honestly', async () => {
  const jsDir = mkdtempSync(join(tmpdir(), 'flutter-js-'));
  const dualDir = mkdtempSync(join(tmpdir(), 'flutter-dual-'));
  try {
    mkdirSync(join(jsDir, 'canvaskit'), { recursive: true });
    writeFileSync(join(jsDir, 'main.dart.js'), '/* dart2js */');
    writeFileSync(join(jsDir, 'canvaskit', 'canvaskit.wasm'), 'wasm');
    writeFileSync(join(jsDir, 'flutter_bootstrap.js'), '{"renderer":"canvaskit"}');
    const jsInfo = inspectFlutterArtifact(jsDir);
    assert.equal(jsInfo.compileTarget, 'dart2js');
    assert.equal(jsInfo.renderer, 'canvaskit');
    assert.equal(jsInfo.hasMainDartWasm, false);
    assert.equal(jsInfo.hasSkwasm, false);
    assert.match(jsInfo.label, /dart2js/);
    assert.match(jsInfo.label, /CanvasKit/);
    assert.match(jsInfo.note, /real browser network requests/i);

    mkdirSync(join(dualDir, 'canvaskit'), { recursive: true });
    writeFileSync(join(dualDir, 'main.dart.js'), '/* dart2js */');
    writeFileSync(join(dualDir, 'main.dart.wasm'), 'wasm');
    writeFileSync(join(dualDir, 'main.dart.mjs'), 'mjs');
    writeFileSync(join(dualDir, 'canvaskit', 'skwasm.wasm'), 'wasm');
    writeFileSync(join(dualDir, 'canvaskit', 'canvaskit.wasm'), 'wasm');
    writeFileSync(join(dualDir, 'flutter_bootstrap.js'), '_flutter.buildConfig = {"builds":[{"compileTarget":"dart2wasm","renderer":"skwasm"},{"compileTarget":"dart2js","renderer":"canvaskit"}]};');
    const dualInfo = inspectFlutterArtifact(dualDir);
    assert.equal(dualInfo.compileTarget, 'dart2wasm+dart2js');
    assert.equal(dualInfo.renderer, 'dual');
    assert.deepEqual(dualInfo.availableTargets, ['dart2wasm/skwasm', 'dart2js/canvaskit']);
    assert.match(dualInfo.label, /dual-target/);

    assert.match(FLUTTER_HEAP_LIMITATION, /Dart WasmGC/);
    assert.match(FLUTTER_HEAP_LIMITATION, /Skwasm/);
    assert.ok(MEMORY_LIMITATIONS.excludedFlutterSkwasm.some(x => /WasmGC/.test(x)));
    assert.ok(MEMORY_LIMITATIONS.excludedFlutterSkwasm.some(x => /GPU/.test(x)));
  } finally {
    rmSync(jsDir, { recursive: true, force: true });
    rmSync(dualDir, { recursive: true, force: true });
  }
});

test('classifyFlutterBackend and validateFlutterBackendPolicy enforce network-verified backend selection', () => {
  const skwasm = classifyFlutterBackend([
    { path: '/main.dart.wasm', status: 200, contentType: 'application/wasm' },
    { path: '/main.dart.mjs', status: 200, contentType: 'text/javascript; charset=utf-8' },
    { path: '/canvaskit/skwasm.wasm', status: 200, contentType: 'application/wasm' },
  ]);
  assert.equal(skwasm.observedBackend, 'skwasm');
  assert.equal(skwasm.wasmMimeValid, true);
  assert.equal(validateFlutterBackendPolicy('skwasm', skwasm).ok, true);
  assert.equal(validateFlutterBackendPolicy('auto', skwasm).ok, true);
  assert.equal(validateFlutterBackendPolicy('canvaskit', skwasm).ok, false);
  assert.match(validateFlutterBackendPolicy('canvaskit', skwasm).reason, /main\.dart\.wasm/);

  const skwasmHeavy = classifyFlutterBackend([
    { path: '/main.dart.wasm', status: 200, contentType: 'application/wasm' },
    { path: '/canvaskit/skwasm_heavy.wasm', status: 200, contentType: 'application/wasm' },
  ]);
  assert.equal(skwasmHeavy.observedBackend, 'skwasm');
  assert.equal(validateFlutterBackendPolicy('skwasm', skwasmHeavy).ok, true);

  const canvasKit = classifyFlutterBackend([
    { path: '/main.dart.js', status: 200, contentType: 'text/javascript' },
    { path: '/canvaskit/chromium/canvaskit.wasm', status: 200, contentType: 'application/wasm' },
  ]);
  assert.equal(canvasKit.observedBackend, 'canvaskit');
  assert.equal(validateFlutterBackendPolicy('canvaskit', canvasKit).ok, true);
  assert.equal(validateFlutterBackendPolicy('auto', canvasKit).ok, true);
  const fallbackCheck = validateFlutterBackendPolicy('skwasm', canvasKit);
  assert.equal(fallbackCheck.ok, false);
  assert.match(fallbackCheck.reason, /fell back to dart2js/);

  const badMime = classifyFlutterBackend([
    { path: '/main.dart.wasm', status: 200, contentType: 'application/octet-stream' },
    { path: '/canvaskit/skwasm.wasm', status: 200, contentType: 'application/wasm' },
  ]);
  assert.equal(badMime.wasmMimeValid, false);
  assert.equal(validateFlutterBackendPolicy('skwasm', badMime).ok, false);
  assert.match(validateFlutterBackendPolicy('skwasm', badMime).reason, /Content-Type/);

  const dual = classifyFlutterBackend([
    { path: '/main.dart.wasm', status: 200, contentType: 'application/wasm' },
    { path: '/main.dart.js', status: 200, contentType: 'text/javascript' },
  ]);
  assert.equal(dual.observedBackend, 'ambiguous-dual-requested');
  assert.equal(validateFlutterBackendPolicy('auto', dual).ok, false);

  const unknown = classifyFlutterBackend([{ path: '/index.html', status: 200, contentType: 'text/html' }]);
  assert.equal(unknown.observedBackend, 'unknown');
  assert.equal(validateFlutterBackendPolicy('auto', unknown).ok, false);
  assert.deepEqual(FLUTTER_BACKENDS, ['auto', 'canvaskit', 'skwasm']);
  assert.equal(CROSS_ORIGIN_HEADERS['Cross-Origin-Opener-Policy'], 'same-origin');
  assert.equal(CROSS_ORIGIN_HEADERS['Cross-Origin-Embedder-Policy'], 'credentialless');
});

test('processInfoDeltas aggregates matched Chromium process CPU deltas safely', () => {
  const before = [
    { type: 'browser', id: 1, cpuTime: 2.0 },
    { type: 'renderer', id: 10, cpuTime: 1.5 },
    { type: 'gpu-process', id: 20, cpuTime: 0.75 },
    { type: 'utility', id: 30, cpuTime: 0.2 },
  ];
  const after = [
    { type: 'browser', id: 1, cpuTime: 2.1 },
    { type: 'renderer', id: 10, cpuTime: 2.0 },
    { type: 'gpu-process', id: 20, cpuTime: 1.0 },
    { type: 'renderer', id: 99, cpuTime: 0.3 },
  ];
  const res = processInfoDeltas(before, after);
  assert.equal(res.available, true);
  assert.equal(res.matchedCount, 3);
  assert.ok(Math.abs(res.byTypeSec.browser - 0.1) < 1e-9);
  assert.ok(Math.abs(res.byTypeSec.renderer - 0.5) < 1e-9);
  assert.ok(Math.abs(res.byTypeSec['gpu-process'] - 0.25) < 1e-9);
  assert.ok(Math.abs(res.totalMatchedCpuDeltaSec - 0.85) < 1e-9);
  assert.equal(res.newProcesses.length, 1);
  assert.equal(res.newProcesses[0].id, 99);
  assert.equal(res.exitedProcesses.length, 1);
  assert.equal(res.exitedProcesses[0].id, 30);
  assert.equal(processInfoDeltas(null, after).available, false);
});

test('buildSummary includes observed backend, COOP/COEP, tolerance counts, process CPU and memory exclusions', () => {
  const frames = { frames: 60, intervals: 59, windowMs: 1000, p50Ms: 16.7, p95Ms: 17.0, p99Ms: 21.0, over16_67ms: 35, over20ms: 1, over33_33ms: 0, over50ms: 0 };
  const sample = {
    demo: 'glass-tab-bar-basic', theme: 'light', platform: 'flutter', mode: 'warm', repetition: 1,
    startup: { ms: 200, mountMs: 120 },
    flutterRuntime: {
      observedBackend: 'skwasm', crossOriginIsolated: true, hasSharedArrayBuffer: true,
      workerAvailable: true, flutterCanvasSelector: 'flt-glass-pane.shadowRoot > canvas',
    },
    idleRendererWork: { rafCallbacksPerSecond: 60, taskMsPerSecond: 4, scriptMsPerSecond: 1, layoutMsPerSecond: 0, recalcStyleMsPerSecond: 0 },
    network: { requests: 10, transferBytes: 1000, encodedBodyBytes: 1000, decodedBodyBytes: 3000, cacheHits: 8 },
    phases: {
      passive: { frames, cdp: { deltas: { TaskDuration: 0.004, ScriptDuration: 0.001, LayoutDuration: 0, RecalcStyleDuration: 0, JSHeapUsedSize: -2 * 1048576, JSHeapTotalSize: 2048, Nodes: 0, Documents: 0, LayoutCount: 0, RecalcStyleCount: 0 } }, processCpu: { available: true, totalMatchedCpuDeltaSec: 0.05, byTypeSec: { renderer: 0.03, GPU: 0.015, browser: 0.005 } } },
      interaction: { id: 'tab-bar-basic-clicks', frames, cdp: { deltas: { TaskDuration: 0.02, ScriptDuration: 0.01, LayoutDuration: 0, RecalcStyleDuration: 0, JSHeapUsedSize: 2048, Nodes: 0, Documents: 0 } }, processCpu: { available: true, totalMatchedCpuDeltaSec: 0.12, byTypeSec: { renderer: 0.08, GPU: 0.03, browser: 0.01 } } },
    },
  };
  const md = buildSummary({
    generatedAt: '2026-12-29T12:00:00Z',
    config: { demos: ['glass-tab-bar-basic'], themes: ['light'], platforms: ['flutter'], modes: ['warm'], repetitions: 3, seed: 1, viewport: VIEWPORT, dpr: 1, sampleMs: 1000, settleMs: 250, compression: 'gzip', flutterBackendPolicy: 'skwasm', crossOriginHeaders: CROSS_ORIGIN_HEADERS, measurementOverhead: 'none' },
    host: { logicalCpus: 10, loadavg: [1, 1, 1], end: { loadavg: [1, 1, 1], contention: { maxLoad1: 1, suspected: false, heuristic: 'test' } } },
    browser: { version: '159', executablePath: '/bin/chrome', launchArgs: [], gpu: { renderer: 'Apple M5', swiftshader: false }, processCpuCapability: { available: true } },
    labels: { react: 'React', flutter: 'Flutter observed backend(s): skwasm', flutterArtifactLabel: 'dual', flutterObservedBackends: ['skwasm'], flutterNote: 'note' },
    artifacts: { react: { path: '/r', treeSha256: 'abc', fileCount: 1, rawBytes: 1, keyFiles: {}, served: { fileCount: 0, rawBytes: 0, transferredBytesWithServerCompression: 0 } }, flutter: { path: '/f', treeSha256: 'def', fileCount: 1, rawBytes: 1, keyFiles: {}, served: { fileCount: 0, rawBytes: 0, transferredBytesWithServerCompression: 0 } } },
    schedule: { total: 1 },
    readiness: { react: READINESS.react, flutter: READINESS.flutter, caveat: READINESS.caveat },
    interactionRecipes: {},
    limitations: ['limit'],
    samples: [sample],
  });
  assert.match(md, /Cross-origin isolation headers.*same-origin.*credentialless/);
  assert.match(md, /Verified Flutter runtime backends/);
  assert.match(md, /not claimed/);
  assert.match(md, />16\.67 \| >20 \| >33\.33 \| >50/);
  assert.match(md, /Browser-root CDP process CPU deltas/);
  assert.match(md, /\| 50\.0 \| 30\.0 \| 15\.0 \| 5\.0 \| 120\.0 \| 80\.0 \| 30\.0 \| 10\.0 \|/);
  assert.match(md, /-2\.00 MiB/);
  assert.match(md, /Memory exclusions/);
  assert.match(md, /Dart WasmGC heap/);
});

test('interaction plans are matched, deterministic and stay inside the sample window', () => {
  for (const demo of NEW_SIX) {
    const plan = interactionPlan(demo, 1000);
    assert.equal(plan.id === 'generic-pointer-sweep', false, demo);
    assert.equal(plan.steps.length > 2, true, demo);
    assert.deepEqual(plan, interactionPlan(demo, 1000));
    assert.ok(plan.steps.every(s => s.atMs >= 0 && s.atMs <= 980), demo);
    assert.ok(plan.steps.every(s => s.x >= 0 && s.x <= 680 && s.y >= 0 && s.y <= 520), demo);
  }
  assert.equal(interactionPlan('unknown-demo', 1000).id, 'generic-pointer-sweep');
  assert.ok(READINESS.react !== READINESS.flutter);
  assert.match(READINESS.react, /data-glass-ready/);
  assert.match(READINESS.flutter, /flt-glass-pane/);
  assert.match(READINESS.caveat, /not equivalent/);
  assert.equal(isContentionSuspected([1, 1.2], 10), false);
  assert.equal(isContentionSuspected([1, 8], 10), true);
  assert.equal(isContentionSuspected([8, 3], 10), true);
});

test('strict contention acceptance rejects noisy runs without changing recorded policy', () => {
  assert.equal(parseArgs(['--contention-policy', 'fail']).contentionPolicy, 'fail');
  assert.throws(() => parseArgs(['--contention-policy', 'ignore']), /record or fail/);
  assert.doesNotThrow(() => enforceContentionPolicy('record', [12, 20], 10, 'test'));
  assert.doesNotThrow(() => enforceContentionPolicy('fail', [1, 2], 10, 'test'));
  assert.throws(() => enforceContentionPolicy('fail', [8], 10, 'preflight'), /preflight/);
  assert.throws(() => enforceContentionPolicy('fail', [1, 7], 10, 'measurement'), /not accepted/);
});

test('component interaction claims reject generic pointer sweeps', () => {
  assert.deepEqual(interactionCoverage('unknown-demo'), {
    recipe:'generic-pointer-sweep', matched:false,
  });
  assert.equal(parseArgs(['--interaction-policy','matched']).interactionPolicy,'matched');
  assert.throws(()=>parseArgs(['--interaction-policy','fake']),/matched or allow-generic/);
  assert.doesNotThrow(()=>requireMatchedInteractions(NEW_SIX,'matched'));
  assert.throws(()=>requireMatchedInteractions(['unknown-demo'],'matched'),/Missing component/);
  assert.doesNotThrow(()=>requireMatchedInteractions(['unknown-demo'],'allow-generic'));
});

test('WebGL2 diagnostics cannot be confused with process CPU or worker measurements', () => {
  assert.equal(parseArgs([]).webglCalls, false);
  const args = ['--webgl-calls', 'on', '--flutter-backend', 'canvaskit', '--platforms', 'flutter'];
  assert.throws(() => parseArgs(args), /requires/);
  args.push('--process-cpu', 'off');
  assert.equal(parseArgs(args).webglCalls, true);
  args[3] = 'skwasm';
  assert.throws(() => parseArgs(args), /requires/);
});

test('WebGL2 probe forwards calls, excludes warmup and isolates windows', () => {
  const prototype = new Proxy({}, { get: (target, key) => target[key] ??
    function (id) { return [this.label, key, id]; } });
  const scope = { WebGL2RenderingContext: { prototype } };
  installWebGLCallProbe(scope);
  const gl = Object.assign(Object.create(prototype), {label: 'ctx'});
  gl.createTexture();
  scope.__galleryCalls.start();
  assert.deepEqual(gl.bindFramebuffer(5), ['ctx', 'bindFramebuffer', 5]);
  const passive = scope.__galleryCalls.stop();
  gl.bindFramebuffer(7);
  scope.__galleryCalls.start();
  gl.createTexture();
  const interaction = scope.__galleryCalls.stop();
  assert.deepEqual([passive.createTexture, passive.bindFramebuffer], [0, 1]);
  assert.deepEqual([interaction.createTexture, interaction.bindFramebuffer], [1, 0]);
});
