#!/usr/bin/env node
// Phone Chrome CDP baseline for the six new component demos against the
// archived immutable PRIVATE React reference build. It serves the build
// read-only over loopback + adb reverse, opens only its own tabs with
// Target.createTarget and closes them with Target.closeTarget. It never
// closes other tabs. Measures real rAF pacing, CDP renderer performance
// counters (JS heap only, not total app memory), glass readiness markers,
// and optional rooted PSS/GED context. Native FrameTiming is a separate
// metric and is not compared as the same clock.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { pathToFileURL } from 'node:url';

export const DEMOS = [
  'glass-carousel-basic',
  'glass-carousel-vertical',
  'glass-tab-bar-basic',
  'glass-tab-bar-lens',
  'glass-tabs-vertical',
  'glass-select-search',
];
export const BUDGET_US = 1000 / 60;
export const TOLERANCE_US = BUDGET_US + 0.5;
export const TAB_SELECTOR = '[role="tab"], [role="radio"]';

export function actionCounts(actions) {
  const list = Array.isArray(actions) ? actions : [];
  const missing = list.filter((action) => String(action).endsWith(':missing')).length;
  return { performed: list.length - missing, missing };
}

export function percentile(sorted, fraction) {
  if (!sorted.length) return null;
  const index = Math.max(0, Math.min(sorted.length - 1, Math.ceil(fraction * sorted.length) - 1));
  return sorted[index];
}

export function intervalStats(frames) {
  const sortedFrames = [...frames].sort((a, b) => a - b);
  const intervals = [];
  for (let i = 1; i < sortedFrames.length; i++) intervals.push(sortedFrames[i] - sortedFrames[i - 1]);
  const sorted = [...intervals].sort((a, b) => a - b);
  const sum = intervals.reduce((acc, value) => acc + value, 0);
  return {
    frames: frames.length,
    intervals: intervals.length,
    durationMs: frames.length > 1 ? frames[frames.length - 1] - frames[0] : 0,
    meanFps: frames.length > 1 ? (intervals.length * 1000) / sum : null,
    p50Ms: percentile(sorted, .50),
    p95Ms: percentile(sorted, .95),
    p99Ms: percentile(sorted, .99),
    maxMs: sorted.length ? sorted[sorted.length - 1] : null,
    overBudget: intervals.filter((value) => value > BUDGET_US).length,
    overTolerance: intervals.filter((value) => value > TOLERANCE_US).length,
    overDoubleBudget: intervals.filter((value) => value > BUDGET_US * 1.9).length,
    intervalsMs: intervals,
  };
}

export function safeResolve(root, urlPath) {
  if (typeof urlPath !== 'string' || !urlPath.startsWith('/')) return null;
  if (urlPath.includes('\0') || urlPath.includes('\\')) return null;
  let decoded;
  try {
    decoded = decodeURIComponent(urlPath);
  } catch {
    return null;
  }
  const resolved = path.resolve(root, `.${decoded}`);
  return resolved === root || resolved.startsWith(`${root}${path.sep}`) ? resolved : null;
}

export function hashTree(root) {
  const files = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.isFile()) files.push(full);
    }
  };
  walk(root);
  const hash = createHash('sha256');
  const keyFiles = {};
  let bytes = 0;
  for (const file of files) {
    const rel = path.relative(root, file).split(path.sep).join('/');
    const data = fs.readFileSync(file);
    bytes += data.length;
    hash.update(rel);
    hash.update('\0');
    hash.update(data);
    hash.update('\0');
    if (rel.split('/').length <= 2) keyFiles[rel] = createHash('sha256').update(data).digest('hex');
  }
  return { treeSha256: hash.digest('hex'), files: files.length, bytes, keyFiles };
}

function startServer(root, port) {
  const mime = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.ttf': 'font/ttf', '.svg': 'image/svg+xml', '.png': 'image/png', '.ico': 'image/x-icon' };
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      let pathname = '/';
      try {
        pathname = new URL(req.url ?? '/', 'http://127.0.0.1').pathname;
      } catch {
        res.writeHead(400).end('bad request');
        return;
      }
      let target = safeResolve(root, pathname);
      if (!target) {
        res.writeHead(403).end('forbidden');
        return;
      }
      try {
        if (fs.statSync(target).isDirectory()) target = path.join(target, 'index.html');
        const data = fs.readFileSync(target);
        res.writeHead(200, {
          'Content-Type': mime[path.extname(target)] ?? 'application/octet-stream',
          'Cache-Control': 'no-store',
        });
        res.end(data);
      } catch {
        res.writeHead(404).end('not found');
      }
    });
    server.on('error', reject);
    server.listen(port, '127.0.0.1', () => resolve(server));
  });
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function adb(serial, args, timeout = 15000) {
  return execFileSync('adb', ['-s', serial, ...args], { encoding: 'utf8', timeout }).trim();
}

function adbMaybe(serial, args) {
  try {
    return adb(serial, args);
  } catch {
    return '';
  }
}

function parseMeminfo(text) {
  const match = /TOTAL PSS:\s+(\d+)\s+TOTAL RSS:\s+(\d+)/.exec(text);
  return match ? { pssKiB: Number(match[1]), rssKiB: Number(match[2]) } : null;
}

function chromeProcessIds(serial) {
  const out = adbMaybe(serial, ['shell', 'ps', '-A', '-o', 'PID,NAME']);
  return out.split(/\r?\n/).map((line) => line.trim().split(/\s+/)).filter((parts) => parts.length >= 2 && parts[1].startsWith('com.android.chrome')).map((parts) => parts[0]);
}

function snapshotChromeMemory(serial) {
  const pids = chromeProcessIds(serial);
  let pssKiB = 0, rssKiB = 0, matched = 0;
  for (const pid of pids) {
    const mem = parseMeminfo(adbMaybe(serial, ['shell', 'dumpsys', 'meminfo', '-s', pid]));
    if (mem) {
      matched++;
      pssKiB += mem.pssKiB;
      rssKiB += mem.rssKiB;
    }
  }
  return { processes: pids.length, sampled: matched, pssKiB, rssKiB };
}

function readGed(serial) {
  const out = adbMaybe(serial, ['shell', 'cat /sys/kernel/ged/hal/current_freqency; cat /sys/kernel/ged/hal/gpu_utilization']);
  const lines = out.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  if (lines.length < 2) return null;
  const freqs = (lines[0].match(/\d+/g) ?? []).map(Number);
  const utils = (lines[1].match(/\d+/g) ?? []).map(Number);
  if (!freqs.length || !utils.length) return null;
  const candidates = freqs.filter((value) => value >= 10000);
  return { frequencyKHz: candidates.length ? candidates[0] : freqs[freqs.length - 1], loadingPercent: utils[0] };
}

class Cdp {
  constructor(url) {
    this.url = url;
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = [];
  }
  async connect() {
    this.ws = new WebSocket(this.url);
    await new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve, { once: true });
      this.ws.addEventListener('error', reject, { once: true });
    });
    this.ws.addEventListener('message', (event) => {
      const message = JSON.parse(String(event.data));
      if (message.id) {
        const pending = this.pending.get(message.id);
        if (!pending) return;
        this.pending.delete(message.id);
        if (message.error) pending.reject(new Error(`${pending.method}: ${message.error.message}`));
        else pending.resolve(message.result ?? {});
        return;
      }
      for (const listener of this.listeners) listener(message);
    });
  }
  send(method, params = {}, sessionId) {
    const id = this.nextId++;
    const payload = { id, method, params };
    if (sessionId) payload.sessionId = sessionId;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`CDP timeout: ${method}`));
      }, 30000);
      this.pending.set(id, {
        method,
        resolve: (value) => { clearTimeout(timer); resolve(value); },
        reject: (error) => { clearTimeout(timer); reject(error); },
      });
      this.ws.send(JSON.stringify(payload));
    });
  }
  close() {
    try { this.ws?.close(); } catch { /* ignore */ }
  }
}

function initProbeSource() {
  return `(() => {
    const bench = window.__phoneBench = {
      frames: [], collecting: false, readyAt: null, mountAt: null,
      start() { this.frames = []; this.collecting = true; return performance.timeOrigin + performance.now(); },
      stop() { this.collecting = false; return { frames: this.frames.slice(), stoppedAt: performance.timeOrigin + performance.now() }; },
      snapshot() {
        const root = document.getElementById('root');
        const visible = (el) => { const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; };
        const hosts = [...document.querySelectorAll('[data-glass-host]')].filter(visible);
        return {
          readyAt: this.readyAt, mountAt: this.mountAt,
          fonts: document.fonts.status,
          rootChildren: root ? root.children.length : 0,
          hosts: hosts.map((h) => ({ label: h.getAttribute('aria-label'), ready: h.hasAttribute('data-glass-ready'), rect: (r => [r.x, r.y, r.width, r.height])(h.getBoundingClientRect()) })),
          hostCount: hosts.length,
          readyHostCount: hosts.filter((h) => h.hasAttribute('data-glass-ready')).length,
          viewport: [innerWidth, innerHeight], dpr: devicePixelRatio,
          title: document.title,
          inputCount: document.querySelectorAll('input').length,
          canvases: document.querySelectorAll('canvas').length,
          readyState: document.readyState,
        };
      },
    };
    const visible = (el) => { const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; };
    let mountStreak = 0, readyStreak = 0;
    function tick(t) {
      if (bench.collecting) bench.frames.push(t);
      const root = document.getElementById('root');
      const mount = !!root && [...root.children].some(visible) && document.fonts.status === 'loaded';
      if (mount) { mountStreak++; if (mountStreak >= 2 && bench.mountAt == null) bench.mountAt = t; } else mountStreak = 0;
      const hosts = [...document.querySelectorAll('[data-glass-host]')].filter(visible);
      const ready = mount && hosts.every((h) => h.hasAttribute('data-glass-ready'));
      if (ready) { readyStreak++; if (readyStreak >= 2 && bench.readyAt == null) bench.readyAt = t; } else readyStreak = 0;
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
    window.__phoneFind = (opts) => {
      let els = [...document.querySelectorAll(opts.sel || '*')];
      if (opts.within) {
        const within = document.querySelector(opts.within);
        els = els.filter((el) => within && within.contains(el));
      }
      if (opts.aria) els = els.filter((el) => el.getAttribute('aria-label') === opts.aria);
      if (opts.text) els = els.filter((el) => el.textContent.trim() === opts.text);
      if (opts.contains) els = els.filter((el) => el.textContent.includes(opts.contains));
      if (opts.visible) els = els.filter(visible);
      const el = els[opts.index || 0];
      if (!el) return null;
      const r = el.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2, rect: [r.x, r.y, r.width, r.height], count: els.length };
    };
  })();`;
}

async function evalValue(cdp, sessionId, expression) {
  const result = await cdp.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true }, sessionId);
  if (result.exceptionDetails) throw new Error(`evaluate failed: ${result.exceptionDetails.text}`);
  return result.result?.value;
}

async function touchTap(cdp, sessionId, x, y) {
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y, id: 1 }] }, sessionId);
  await sleep(35);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }, sessionId);
}

async function touchDrag(cdp, sessionId, from, to, steps = 8) {
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: from.x, y: from.y, id: 1 }] }, sessionId);
  for (let i = 1; i <= steps; i++) {
    await sleep(18);
    await cdp.send('Input.dispatchTouchEvent', {
      type: 'touchMove',
      touchPoints: [{ x: from.x + ((to.x - from.x) * i) / steps, y: from.y + ((to.y - from.y) * i) / steps, id: 1 }],
    }, sessionId);
  }
  await sleep(20);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }, sessionId);
}

export async function interactionPlan(cdp, sessionId, demo, heightMs) {
  const find = (opts) => evalValue(cdp, sessionId, `window.__phoneFind(${JSON.stringify(opts)})`);
  const actions = [];
  const tap = async (point, label) => {
    if (!point) { actions.push(`${label}:missing`); return; }
    await touchTap(cdp, sessionId, point.x, point.y);
    actions.push(label);
  };
  const start = Date.now();
  if (demo === 'glass-carousel-basic' || demo === 'glass-carousel-vertical') {
    const rect = await find({ sel: '[data-glass-carousel-window], [data-glass-carousel]', visible: true });
    if (!rect) actions.push('carousel:missing');
    else {
      const vertical = demo === 'glass-carousel-vertical';
      for (let i = 0; i < 2; i++) {
        const dx = vertical ? 0 : 70, dy = vertical ? 70 : 0;
        await touchDrag(cdp, sessionId, { x: rect.x - dx, y: rect.y - dy }, { x: rect.x + dx, y: rect.y + dy });
        actions.push(`drag-${vertical ? 'v' : 'h'}-${i}`);
        await sleep(240);
      }
    }
  } else if (demo === 'glass-tab-bar-basic') {
    for (const index of [1, 2, 3, 0]) {
      await tap(await find({ sel: TAB_SELECTOR, within: '[aria-label="Music library"]', index }), `tab-${index}`);
      await sleep(180);
    }
  } else if (demo === 'glass-tab-bar-lens') {
    for (const within of ['[aria-label="Frosted lens"]', '[aria-label="Liquid lens"]']) {
      for (const index of [1, 2]) {
        await tap(await find({ sel: TAB_SELECTOR, within, index }), `${within.includes('Frosted') ? 'frosted' : 'liquid'}-${index}`);
        await sleep(200);
      }
    }
  } else if (demo === 'glass-tabs-vertical') {
    for (const index of [1, 2, 3, 0]) {
      await tap(await find({ sel: TAB_SELECTOR, within: '[aria-label="Tools"]', index }), `tool-${index}`);
      await sleep(220);
    }
  } else if (demo === 'glass-select-search') {
    const trigger = await find({ sel: '[data-glass-host]', visible: true });
    await tap(trigger, 'trigger');
    await sleep(450);
    await cdp.send('Input.insertText', { text: 'a' }, sessionId);
    actions.push('insert-a');
    await sleep(260);
    await cdp.send('Input.insertText', { text: 'n' }, sessionId);
    actions.push('insert-n');
    await sleep(360);
    await touchTap(cdp, sessionId, 8, 8);
    actions.push('outside-tap');
  }
  const remaining = heightMs - (Date.now() - start);
  if (remaining > 0) await sleep(remaining);
  return actions;
}

function metricsMap(metrics) {
  return Object.fromEntries((metrics.metrics ?? []).map((entry) => [entry.name, entry.value]));
}

function deltaMetrics(before, after) {
  const keys = ['TaskDuration', 'ScriptDuration', 'LayoutDuration', 'RecalcStyleDuration', 'JSHeapUsedSize', 'JSHeapTotalSize', 'Nodes', 'Documents'];
  const out = {};
  for (const key of keys) {
    out[key] = before[key] == null || after[key] == null ? null : after[key] - before[key];
  }
  return out;
}

async function runDemo(cdp, args, demo, round, shared) {
  const target = await cdp.send('Target.createTarget', { url: 'about:blank' });
  const attached = await cdp.send('Target.attachToTarget', { targetId: target.targetId, flatten: true });
  const sessionId = attached.sessionId;
  try {
    await cdp.send('Page.enable', {}, sessionId);
    await cdp.send('Runtime.enable', {}, sessionId);
    await cdp.send('Performance.enable', {}, sessionId);
    // Android CDP requires integer CSS pixel viewport dimensions.
    const cssWidth = Math.round(args.width);
    const cssHeight = Math.round(args.height);
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      width: cssWidth, height: cssHeight, deviceScaleFactor: args.dpr,
      mobile: true, screenWidth: cssWidth, screenHeight: cssHeight,
      screenOrientation: { type: 'portraitPrimary', angle: 0 },
    }, sessionId);
    await cdp.send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 1 }, sessionId);
    await cdp.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'light' }] }, sessionId);
    await cdp.send('Page.addScriptToEvaluateOnNewDocument', { source: initProbeSource() }, sessionId);
    // Focus only our own tab; never touch other targets.
    adbMaybe(args.serial, ['shell', 'input keyevent KEYCODE_WAKEUP']);
    adbMaybe(args.serial, ['shell', 'wm', 'dismiss-keyguard']);
    await cdp.send('Target.activateTarget', { targetId: target.targetId });
    await cdp.send('Page.bringToFront', {}, sessionId);
    const url = `http://127.0.0.1:${args.port}/?demo=${encodeURIComponent(demo)}`;
    await cdp.send('Page.navigate', { url }, sessionId);
    const readyDeadline = Date.now() + args.readyTimeoutMs;
    let ready = false;
    while (Date.now() < readyDeadline) {
      const readyAt = await evalValue(cdp, sessionId, 'window.__phoneBench ? window.__phoneBench.readyAt : null').catch(() => null);
      const state = await evalValue(cdp, sessionId, 'document.readyState').catch(() => 'loading');
      if (readyAt != null && state === 'complete') { ready = true; break; }
      await sleep(40);
    }
    if (!ready) {
      const snap = await evalValue(cdp, sessionId, 'window.__phoneBench ? window.__phoneBench.snapshot() : null').catch(() => null);
      throw new Error(`Readiness timeout for ${demo}: ${JSON.stringify(snap)}`);
    }
    const readiness = await evalValue(cdp, sessionId, 'window.__phoneBench.snapshot()');
    const readinessProof = {
      source: 'React archived immutable dist; root visible + fonts loaded + every visible [data-glass-host] has data-glass-ready for two consecutive rAFs',
      glassStatus: readiness.hostCount === 0 ? 'no-glass-host-markers' : readiness.readyHostCount === readiness.hostCount ? 'all-visible-hosts-ready' : 'host-without-ready-marker',
      snapshot: readiness,
    };
    if (readiness.hostCount > 0 && readiness.readyHostCount !== readiness.hostCount) {
      throw new Error(`React glass host missing ready marker for ${demo}`);
    }
    await sleep(args.settleMs);
    const memBefore = shared.memory ? snapshotChromeMemory(args.serial) : null;
    const gedBefore = shared.ged ? readGed(args.serial) : null;

    const perfBefore = metricsMap(await cdp.send('Performance.getMetrics', {}, sessionId));
    await evalValue(cdp, sessionId, 'window.__phoneBench.start()');
    await sleep(args.sampleMs);
    const passiveRaw = await evalValue(cdp, sessionId, 'window.__phoneBench.stop()');
    const perfPassive = metricsMap(await cdp.send('Performance.getMetrics', {}, sessionId));

    const interactionPerfBefore = perfPassive;
    await evalValue(cdp, sessionId, 'window.__phoneBench.start()');
    const actions = await interactionPlan(cdp, sessionId, demo, args.sampleMs);
    const interactionRaw = await evalValue(cdp, sessionId, 'window.__phoneBench.stop()');
    const perfInteraction = metricsMap(await cdp.send('Performance.getMetrics', {}, sessionId));

    const gedAfter = shared.ged ? readGed(args.serial) : null;
    const memAfter = shared.memory ? snapshotChromeMemory(args.serial) : null;
    const passive = intervalStats(passiveRaw.frames);
    const interaction = intervalStats(interactionRaw.frames);
    delete passive.intervalsMs;
    delete interaction.intervalsMs;
    return {
      demo, round, url: `/?demo=${demo}`,
      readiness: readinessProof,
      passive, interaction, actions,
      heap: {
        jsHeapUsedAfterInteractionBytes: perfInteraction.JSHeapUsedSize ?? null,
        jsHeapTotalAfterInteractionBytes: perfInteraction.JSHeapTotalSize ?? null,
        passiveJsHeapUsedDeltaBytes: deltaMetrics(perfBefore, perfPassive).JSHeapUsedSize,
        interactionJsHeapUsedDeltaBytes: deltaMetrics(interactionPerfBefore, perfInteraction).JSHeapUsedSize,
        passiveJsHeapTotalDeltaBytes: deltaMetrics(perfBefore, perfPassive).JSHeapTotalSize,
        interactionCdpDeltas: deltaMetrics(interactionPerfBefore, perfInteraction),
        passiveCdpDeltas: deltaMetrics(perfBefore, perfPassive),
      },
      memory: memBefore || memAfter ? { before: memBefore, after: memAfter, scope: 'sum of com.android.chrome* process dumpsys meminfo TOTAL PSS/RSS (proportional shared pages; whole browser, not per demo)' } : null,
      gpu: gedBefore || gedAfter ? { before: gedBefore, after: gedAfter, scope: 'whole-device MediaTek GED loading/frequency sample' } : null,
      passiveFrames: passiveRaw.frames,
      interactionFrames: interactionRaw.frames,
    };
  } finally {
    await cdp.send('Target.closeTarget', { targetId: target.targetId }).catch(() => {});
  }
}

export function summarizeChrome(samples) {
  const grouped = new Map();
  for (const sample of samples) {
    if (!grouped.has(sample.demo)) grouped.set(sample.demo, []);
    grouped.get(sample.demo).push(sample);
  }
  const median = (values) => {
    const clean = values.filter((value) => value != null).sort((a, b) => a - b);
    if (!clean.length) return null;
    const mid = Math.floor(clean.length / 2);
    return clean.length % 2 ? clean[mid] : (clean[mid - 1] + clean[mid]) / 2;
  };
  return [...grouped.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([demo, rows]) => ({
    demo,
    samples: rows.length,
    passiveFramesMedian: median(rows.map((row) => row.passive.frames)),
    passiveP50MedianMs: median(rows.map((row) => row.passive.p50Ms)),
    passiveP95MedianMs: median(rows.map((row) => row.passive.p95Ms)),
    passiveP99MedianMs: median(rows.map((row) => row.passive.p99Ms)),
    passiveOverToleranceMedian: median(rows.map((row) => row.passive.overTolerance)),
    interactionP50MedianMs: median(rows.map((row) => row.interaction.p50Ms)),
    interactionP95MedianMs: median(rows.map((row) => row.interaction.p95Ms)),
    interactionP99MedianMs: median(rows.map((row) => row.interaction.p99Ms)),
    interactionOverToleranceMedian: median(rows.map((row) => row.interaction.overTolerance)),
    interactionOverDoubleBudgetMedian: median(rows.map((row) => row.interaction.overDoubleBudget)),
    readyHostsMedian: median(rows.map((row) => row.readiness.snapshot.hostCount)),
    interactionActionsMedian: median(rows.map((row) => actionCounts(row.actions).performed)),
    interactionMissingActionsMedian: median(rows.map((row) => actionCounts(row.actions).missing)),
    jsHeapUsedAfterMedianKiB: median(rows.map((row) => row.heap?.jsHeapUsedAfterInteractionBytes == null ? null : row.heap.jsHeapUsedAfterInteractionBytes / 1024)),
  }));
}

function parseArgs(argv) {
  const out = {
    dist: null, out: null, port: 8731, cdpPort: 9222, serial: null,
    width: 392.73, height: 850.91, dpr: 2.75, sampleMs: 1500, settleMs: 300,
    rounds: 2, readyTimeoutMs: 20000, memory: true, ged: false, keepRoot: false,
  };
  const mapping = {
    '--dist': ['dist', String], '--out': ['out', String], '--port': ['port', Number],
    '--cdp-port': ['cdpPort', Number], '--serial': ['serial', String],
    '--width': ['width', Number], '--height': ['height', Number], '--dpr': ['dpr', Number],
    '--sample-ms': ['sampleMs', Number], '--settle-ms': ['settleMs', Number],
    '--rounds': ['rounds', Number], '--ready-timeout-ms': ['readyTimeoutMs', Number],
    '--memory': ['memory', Boolean], '--ged': ['ged', Boolean], '--keep-root': ['keepRoot', Boolean],
  };
  for (let i = 0; i < argv.length; i++) {
    const key = argv[i];
    if (!mapping[key]) throw new Error(`Unknown option ${key}`);
    const [name, type] = mapping[key];
    if (type === Boolean) {
      out[name] = true;
    } else {
      if (i + 1 >= argv.length) throw new Error(`Missing value for ${key}`);
      out[name] = type(argv[++i]);
    }
  }
  if (!out.dist || !out.out) throw new Error('Require --dist and --out');
  return out;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const dist = fs.realpathSync(args.dist);
  const outPath = path.resolve(args.out);
  if (fs.existsSync(outPath)) throw new Error('Choose a new output file');
  let serial = args.serial;
  if (!serial) {
    const devices = execFileSync('adb', ['devices'], { encoding: 'utf8' }).split(/\r?\n/).slice(1)
      .map((line) => line.trim().split(/\s+/))
      .filter((parts) => parts.length >= 2 && parts[1] === 'device');
    if (devices.length !== 1) throw new Error('Attach one device or pass --serial');
    serial = devices[0][0];
  }
  const artifactsBefore = hashTree(dist);
  const originalRoot = adbMaybe(serial, ['shell', 'getprop', 'service.adb.root']) === '1';
  let rooted = originalRoot;
  if (args.ged && !originalRoot) {
    try {
      adb(serial, ['root'], 20000);
      adb(serial, ['wait-for-device'], 25000);
      rooted = adbMaybe(serial, ['shell', 'id']).startsWith('uid=0');
    } catch {
      rooted = false;
    }
  }
  const server = await startServer(dist, args.port);
  let reverse = false;
  let cdp = null;
  const samples = [];
  try {
    adb(serial, ['reverse', `tcp:${args.port}`, `tcp:${args.port}`]);
    reverse = true;
    adb(serial, ['forward', `tcp:${args.cdpPort}`, 'localabstract:chrome_devtools_remote']);
    const version = await (await fetch(`http://127.0.0.1:${args.cdpPort}/json/version`)).json();
    const display = adbMaybe(serial, ['shell', 'dumpsys display']);
    const rate = /renderFrameRate\s+([\d.]+)/.exec(display) ?? /fps=([\d.]+)/.exec(display);
    cdp = new Cdp(version.webSocketDebuggerUrl);
    await cdp.connect();
    const shared = { memory: args.memory, ged: args.ged && rooted };
    const schedule = [];
    for (let round = 0; round < args.rounds; round++) {
      const shift = (round * 2) % DEMOS.length;
      const rotated = [...DEMOS.slice(shift), ...DEMOS.slice(0, shift)];
      for (const demo of rotated) schedule.push({ demo, round });
    }
    for (const task of schedule) {
      const sample = await runDemo(cdp, { ...args, serial }, task.demo, task.round, shared);
      samples.push(sample);
      const counts = actionCounts(sample.actions);
      console.log(`${sample.demo} r${sample.round} passive p95=${sample.passive.p95Ms?.toFixed(2)}ms overTol=${sample.passive.overTolerance} interaction p95=${sample.interaction.p95Ms?.toFixed(2)}ms overTol=${sample.interaction.overTolerance} actions=${counts.performed} missing=${counts.missing} hosts=${sample.readiness.snapshot.hostCount}`);
    }
    const artifactsAfter = hashTree(dist);
    if (artifactsAfter.treeSha256 !== artifactsBefore.treeSha256) {
      throw new Error('Immutable React dist changed during run');
    }
    const report = {
      schema: 'component-phone-chrome/1',
      capturedAt: new Date().toISOString(),
      device: {
        model: adbMaybe(serial, ['shell', 'getprop ro.product.model']),
        hardware: adbMaybe(serial, ['shell', 'getprop ro.hardware']),
        androidRelease: adbMaybe(serial, ['shell', 'getprop ro.build.version.release']),
        sdk: adbMaybe(serial, ['shell', 'getprop ro.build.version.sdk']),
      },
      display: { renderFrameRate: rate ? Number(rate[1]) : null },
      browser: { product: version.Browser, protocol: version['Protocol-Version'] },
      viewport: { requestedWidth: args.width, requestedHeight: args.height, width: Math.round(args.width), height: Math.round(args.height), dpr: args.dpr },
      config: { sampleMs: args.sampleMs, settleMs: args.settleMs, rounds: args.rounds, budgetMs: BUDGET_US, toleranceMs: TOLERANCE_US },
      artifacts: { before: artifactsBefore, after: artifactsAfter },
      adbd: { originalRoot, rootedForGed: rooted, restoredRootState: false },
      readiness: {
        definition: 'Second consecutive real rAF where #root has a visible child, document.fonts.status==="loaded", and every visible [data-glass-host] carries data-glass-ready.',
        caveat: 'React readiness is a framework-specific marker gate, not user-perceived first paint. JS heap excludes GPU/compositor/CSS surfaces and is not total app memory.',
      },
      metrics: {
        raf: 'rAF callback interval p50/p95/p99; nominal 60 Hz budget 16.667 ms, tolerance +0.5 ms. Not presentation timestamps or input-to-photon latency.',
        nativeComparison: 'Phone native Flutter FrameTiming build/raster/total is a different clock/metric and is not conflated with browser rAF.',
      },
      samples,
      summary: summarizeChrome(samples),
    };
    fs.writeFileSync(outPath, `${JSON.stringify(report, null, 2)}\n`);
  } finally {
    cdp?.close();
    if (reverse) adbMaybe(serial, ['reverse', `--remove`, `tcp:${args.port}`]);
    adbMaybe(serial, ['forward', '--remove', `tcp:${args.cdpPort}`]);
    await new Promise((resolve) => server.close(resolve));
    if (args.ged && !originalRoot && !args.keepRoot) {
      adbMaybe(serial, ['unroot']);
      adbMaybe(serial, ['wait-for-device']);
      if (fs.existsSync(outPath)) {
        const report = JSON.parse(fs.readFileSync(outPath, 'utf8'));
        report.adbd.restoredRootState = adbMaybe(serial, ['shell', 'id']).startsWith('uid=2000');
        fs.writeFileSync(outPath, `${JSON.stringify(report, null, 2)}\n`);
      }
    }
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(`component_phone_chrome failed: ${error.stack ?? error}`);
    process.exit(1);
  });
}
