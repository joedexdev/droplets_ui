import assert from 'node:assert/strict';
import test from 'node:test';
import { createServer as createHttpServer, request as httpRequest } from 'node:http';
import { createServer as createNetServer } from 'node:net';
import { mkdtempSync, mkdirSync, writeFileSync, symlinkSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  parseArgs, BenchmarkArgError, DEFAULT_CONFIG, VIEWPORT, MIN_SAMPLE_MS, MIN_REPETITIONS,
  resolveSafePath, createStaticServer, percentile, frameStats, deltaMetrics, median, iqr,
  seededRandom, makeSchedule, inspectFlutterArtifact, discoverDemoNames, interactionPlan,
  isContentionSuspected, READINESS, NEW_SIX, FLUTTER_HEAP_LIMITATION,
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
  assert.deepEqual(cfg.themes, ['light', 'dark']);
  assert.deepEqual(cfg.modes, ['cold', 'warm']);
  assert.equal(cfg.demos, null);
  const custom = parseArgs(['--demos', 'glass-tabs-vertical,glass-tab-bar-lens', '--themes', 'light',
    '--platforms', 'flutter,react', '--modes', 'warm', '--repetitions=4', '--sample-ms', '2000', '--seed', '7']);
  assert.deepEqual(custom.demos, ['glass-tabs-vertical', 'glass-tab-bar-lens']);
  assert.deepEqual(custom.platforms, ['flutter', 'react']);
  assert.deepEqual(custom.modes, ['warm']);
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
      assert.equal((await rawGet(server.port, '/?demo=glass-tabs-vertical')).status, 200);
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
  assert.equal(stats.fps, 40);
  const boundary = frameStats([0, 16.67, 33.34]);
  assert.equal(boundary.over16_67ms, 0);
  const empty = frameStats([]);
  assert.equal(empty.frames, 0);
  assert.equal(empty.p50Ms, null);
  assert.equal(empty.over16_67ms, 0);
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

test('artifact helpers detect dart2js CanvasKit and never label the artifact Wasm', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'flutter-art-'));
  try {
    writeFileSync(join(dir, 'main.dart.js'), '/* dart2js */');
    writeFileSync(join(dir, 'flutter_bootstrap.js'), '{"renderer":"canvaskit"}');
    const info = inspectFlutterArtifact(dir);
    assert.equal(info.compileTarget, 'dart2js');
    assert.equal(info.renderer, 'canvaskit');
    assert.match(info.label, /dart2js/);
    assert.match(info.label, /CanvasKit/);
    assert.ok(!/Wasm build|main\.dart\.wasm/i.test(info.label));
    assert.match(info.note, /not a Wasm-compiled Flutter build/);
    assert.match(FLUTTER_HEAP_LIMITATION, /CanvasKit WebAssembly linear memory/);
  } finally { rmSync(dir, { recursive: true, force: true }); }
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
