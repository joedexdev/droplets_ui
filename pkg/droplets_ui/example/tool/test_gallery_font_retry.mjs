// Reproducible headless-browser regression tests for optimize_gallery.py's
// startup font fetch retry wrapper.
// Run with NODE_PATH (for playwright) and optional PYTHON / PLAYWRIGHT_BROWSERS_PATH / CHROMIUM.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PYTHON = process.env.PYTHON || 'python3';
const BASE = 'v/0123456789abcdef01234567/';

function buildScript(fontUrls, opts = {}) {
  const code = `
import json, sys
sys.path.insert(0, ${JSON.stringify(HERE)})
from optimize_gallery import font_retry_script
print(font_retry_script(${JSON.stringify(BASE)}, ${JSON.stringify(fontUrls)}, **${JSON.stringify(opts)}))
`;
  return execFileSync(PYTHON, ['-B', '-c', code], { encoding: 'utf8' });
}

function makePayload(size = 2048, seed = 65) {
  const buf = Buffer.alloc(size);
  for (let i = 0; i < size; i++) buf[i] = (seed + (i % 61)) & 0xff;
  return buf;
}

const FAST_OPTS = {
  header_timeout_ms: 400,
  stall_timeout_ms: 300,
  retry_delays_ms: [40, 80],
  safety_restore_ms: 15000,
};

let browser;
let server;
let origin;
let routes = new Map();
let hits = [];

test.before(async () => {
  server = http.createServer((req, res) => {
    const u = new URL(req.url, 'http://127.0.0.1');
    const rec = {
      method: req.method,
      path: u.pathname + u.search,
      cacheControl: req.headers['cache-control'] || null,
      at: Date.now(),
    };
    hits.push(rec);
    const handler = routes.get(u.pathname + u.search) || routes.get(u.pathname);
    if (!handler) {
      res.writeHead(404).end('not found');
      return;
    }
    const matchingHits = hits.filter((h) => h.path === rec.path);
    handler(req, res, matchingHits.length, rec);
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  origin = `http://127.0.0.1:${server.address().port}`;
  browser = await chromium.launch({
    headless: true,
    ...(process.env.CHROMIUM ? { executablePath: process.env.CHROMIUM } : {}),
  });
});

test.after(async () => {
  await browser?.close();
  await new Promise((resolve) => server?.close(resolve));
});

test.beforeEach(() => {
  routes = new Map();
  hits = [];
});

function servePage(pagePath, fontUrls, { preload = [], opts = FAST_OPTS, extraHead = '' } = {}) {
  const script = buildScript(fontUrls, opts);
  const links = preload
    .map(
      (u) =>
        `<link rel="preload" as="fetch" crossorigin="anonymous" href="${BASE}${u}">`,
    )
    .join('\n');
  routes.set(pagePath, (_req, res) => {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(
      `<!doctype html><html><head><base href="/">` +
        `<script>
          window.__rawFetch = window.fetch;
          window.__origCalls = [];
          window.__origFetch = function (input, init) {
            window.__origCalls.push({
              url: typeof input === 'string' || input instanceof URL ? String(input) : input?.url,
              method: init?.method ?? (input instanceof Request ? input.method : 'GET'),
              hasInit: init !== undefined,
            });
            return window.__rawFetch.call(this, input, init);
          };
          window.fetch = window.__origFetch;
        </script>` +
        `${script}${links}${extraHead}</head><body></body></html>`,
    );
  });
}

async function openPage(pagePath) {
  const ctx = await browser.newContext();
  const page = await ctx.newPage();
  await page.goto(origin + pagePath, { waitUntil: 'commit' });
  await page.waitForFunction(() => Boolean(window.__origFetch));
  return { ctx, page };
}

function hitsFor(p) {
  return hits.filter((h) => h.path === p);
}

test('normal healthy font reuses preload once and restores window.fetch', async () => {
  const font = 'assets/assets/fonts/Healthy.ttf';
  const fullPath = '/' + BASE + font;
  const payload = makePayload(4096, 33);
  routes.set(fullPath, (_req, res) => {
    res.writeHead(200, {
      'Content-Type': 'font/ttf',
      'Cache-Control': 'public, max-age=86400, immutable',
      'Content-Length': payload.length,
    });
    res.end(payload);
  });
  servePage('/normal.html', [font], { preload: [font] });
  const { ctx, page } = await openPage('/normal.html');
  try {
    await page.waitForTimeout(80);
    const result = await page.evaluate(async (url) => {
      const patchedDuringStartup = window.fetch !== window.__origFetch;
      const res = await fetch(url);
      const bytes = Array.from(new Uint8Array(await res.arrayBuffer()));
      return {
        patchedDuringStartup,
        restoredAfter: window.fetch === window.__origFetch,
        status: res.status,
        contentType: res.headers.get('content-type'),
        bytes,
      };
    }, BASE + font);
    assert.equal(result.patchedDuringStartup, true);
    assert.equal(result.restoredAfter, true);
    assert.equal(result.status, 200);
    assert.equal(result.contentType, 'font/ttf');
    assert.deepEqual(Buffer.from(result.bytes), payload);
    assert.equal(hitsFor(fullPath).length, 1);
  } finally {
    await ctx.close();
  }
});

test('slow healthy font making steady progress completes in one attempt', async () => {
  const font = 'assets/assets/fonts/SlowHealthy.ttf';
  const fullPath = '/' + BASE + font;
  const payload = makePayload(1000, 41);
  routes.set(fullPath, (req, res) => {
    res.writeHead(200, {
      'Content-Type': 'font/ttf',
      'Content-Length': payload.length,
    });
    const timers = [];
    const chunks = 5;
    const size = payload.length / chunks;
    for (let i = 0; i < chunks; i++) {
      timers.push(
        setTimeout(() => {
          if (res.destroyed) return;
          const slice = payload.subarray(i * size, (i + 1) * size);
          if (i === chunks - 1) res.end(slice);
          else res.write(slice);
        }, i * 160), // 640ms total > 300ms stall_timeout_ms
      );
    }
    req.on('close', () => timers.forEach(clearTimeout));
  });
  servePage('/slow.html', [font]);
  const { ctx, page } = await openPage('/slow.html');
  try {
    const result = await page.evaluate(async (url) => {
      const t0 = performance.now();
      const res = await fetch(url);
      const bytes = Array.from(new Uint8Array(await res.arrayBuffer()));
      return {
        elapsed: Math.round(performance.now() - t0),
        bytes,
        restored: window.fetch === window.__origFetch,
      };
    }, BASE + font);
    assert.ok(result.elapsed >= 600, `expected slow transfer >= 600ms, got ${result.elapsed}`);
    assert.deepEqual(Buffer.from(result.bytes), payload);
    assert.equal(hitsFor(fullPath).length, 1);
    assert.equal(result.restored, true);
  } finally {
    await ctx.close();
  }
});

test('stalled mid-body gzipped preload recovers via cache reload retry', async () => {
  const font = 'assets/assets/fonts/StalledGzip.ttf';
  const fullPath = '/' + BASE + font;
  const payload = makePayload(8192, 55);
  const gz = zlib.gzipSync(payload, { level: 6 });
  routes.set(fullPath, (req, res, attempt) => {
    res.writeHead(200, {
      'Content-Type': 'font/ttf',
      'Content-Encoding': 'gzip',
      'Content-Length': gz.length,
      'Cache-Control': 'public, max-age=86400, immutable',
    });
    if (attempt === 1) {
      res.write(gz.subarray(0, 64));
      const t = setTimeout(() => {
        if (!res.destroyed) res.end(gz.subarray(64));
      }, 20000);
      req.on('close', () => clearTimeout(t));
      return;
    }
    res.end(gz);
  });
  servePage('/stall-gz.html', [font], { preload: [font] });
  const { ctx, page } = await openPage('/stall-gz.html');
  try {
    await page.waitForTimeout(80);
    const result = await page.evaluate(async (url) => {
      const t0 = performance.now();
      const res = await fetch(url);
      const bytes = Array.from(new Uint8Array(await res.arrayBuffer()));
      return {
        elapsed: Math.round(performance.now() - t0),
        bytes,
        enc: res.headers.get('content-encoding'),
        len: res.headers.get('content-length'),
        restored: window.fetch === window.__origFetch,
      };
    }, BASE + font);
    assert.deepEqual(Buffer.from(result.bytes), payload);
    assert.equal(result.enc, null);
    assert.equal(result.len, null);
    assert.ok(result.elapsed >= 280 && result.elapsed < 2500, `elapsed=${result.elapsed}`);
    const reqs = hitsFor(fullPath);
    assert.equal(reqs.length, 2);
    assert.equal(reqs[1].cacheControl, 'no-cache');
    assert.equal(result.restored, true);
  } finally {
    await ctx.close();
  }
});

test('stalled headers recover via retry', async () => {
  const font = 'assets/assets/fonts/StalledHeaders.ttf';
  const fullPath = '/' + BASE + font;
  const payload = makePayload(1024, 17);
  routes.set(fullPath, (req, res, attempt) => {
    if (attempt === 1) {
      const t = setTimeout(() => {
        if (!res.destroyed) {
          res.writeHead(200, { 'Content-Type': 'font/ttf' });
          res.end(payload);
        }
      }, 20000);
      req.on('close', () => clearTimeout(t));
      return;
    }
    res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': payload.length });
    res.end(payload);
  });
  servePage('/stall-hdr.html', [font]);
  const { ctx, page } = await openPage('/stall-hdr.html');
  try {
    const result = await page.evaluate(async (url) => {
      const t0 = performance.now();
      const res = await fetch(url);
      const bytes = Array.from(new Uint8Array(await res.arrayBuffer()));
      return {
        elapsed: Math.round(performance.now() - t0),
        bytes,
        restored: window.fetch === window.__origFetch,
      };
    }, BASE + font);
    assert.deepEqual(Buffer.from(result.bytes), payload);
    assert.ok(result.elapsed >= 380 && result.elapsed < 2500, `elapsed=${result.elapsed}`);
    assert.equal(hitsFor(fullPath).length, 2);
    assert.equal(result.restored, true);
  } finally {
    await ctx.close();
  }
});

test('dropped connection and dropped mid-body recover via retry', async () => {
  const fontDrop = 'assets/assets/fonts/Dropped.ttf';
  const fontMid = 'assets/assets/fonts/DroppedMid.ttf';
  const pDrop = makePayload(1024, 9);
  const pMid = makePayload(2048, 21);
  routes.set('/' + BASE + fontDrop, (req, res, attempt) => {
    if (attempt === 1) {
      req.socket.destroy();
      return;
    }
    res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': pDrop.length });
    res.end(pDrop);
  });
  routes.set('/' + BASE + fontMid, (req, res, attempt) => {
    if (attempt === 1) {
      res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': pMid.length });
      res.write(pMid.subarray(0, 64));
      setTimeout(() => req.socket.destroy(), 20);
      return;
    }
    res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': pMid.length });
    res.end(pMid);
  });
  servePage('/dropped.html', [fontDrop, fontMid]);
  const { ctx, page } = await openPage('/dropped.html');
  try {
    const result = await page.evaluate(async ([u1, u2]) => {
      const [r1, r2] = await Promise.all([fetch(u1), fetch(u2)]);
      return {
        b1: Array.from(new Uint8Array(await r1.arrayBuffer())),
        b2: Array.from(new Uint8Array(await r2.arrayBuffer())),
        restored: window.fetch === window.__origFetch,
      };
    }, [BASE + fontDrop, BASE + fontMid]);
    assert.deepEqual(Buffer.from(result.b1), pDrop);
    assert.deepEqual(Buffer.from(result.b2), pMid);
    assert.equal(hitsFor('/' + BASE + fontDrop).length, 2);
    assert.equal(hitsFor('/' + BASE + fontMid).length, 2);
    assert.equal(result.restored, true);
  } finally {
    await ctx.close();
  }
});

for (const stage of ['headers', 'body']) {
  test(`a consistently slow ${stage} response can finish on retry`, async () => {
    const font = 'assets/assets/fonts/Slow.ttf';
    const payload = makePayload();
    const url = '/' + BASE + font;
    routes.set(url, (req, res) => {
      if (stage === 'body') res.write(payload.subarray(0, 64));
      const delay = stage === 'body' ? 410 : 520;
      const timer = setTimeout(() => {
        res.end(stage === 'body' ? payload.subarray(64) : payload);
      }, delay);
      req.on('close', () => clearTimeout(timer));
    });
    servePage('/slow-retry.html', [font]);
    const { ctx, page } = await openPage('/slow-retry.html');
    try {
      const bytes = await page.evaluate(async (u) =>
        Array.from(new Uint8Array(await (await fetch(u)).arrayBuffer())), url);
      assert.deepEqual(bytes, Array.from(payload));
      assert.equal(hitsFor(url).length, 2);
    } finally {
      await ctx.close();
    }
  });
}

test('persistent stall and persistent drop fail bounded after three attempts', async () => {
  const fontStall = 'assets/assets/fonts/AlwaysStall.ttf';
  const fontDrop = 'assets/assets/fonts/AlwaysDrop.ttf';
  routes.set('/' + BASE + fontStall, (req, res) => {
    res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': 4096 });
    res.write(Buffer.alloc(64, 7));
    const t = setTimeout(() => {
      if (!res.destroyed) res.end();
    }, 20000);
    req.on('close', () => clearTimeout(t));
  });
  routes.set('/' + BASE + fontDrop, (req) => {
    req.socket.destroy();
  });
  servePage('/bounded.html', [fontStall, fontDrop]);
  const { ctx, page } = await openPage('/bounded.html');
  try {
    const result = await page.evaluate(async ([u1, u2]) => {
      const run = async (u) => {
        const t0 = performance.now();
        try {
          await fetch(u);
          return { rejected: false, elapsed: Math.round(performance.now() - t0) };
        } catch (err) {
          return {
            rejected: true,
            name: err?.name || 'Error',
            elapsed: Math.round(performance.now() - t0),
          };
        }
      };
      const [stall, drop] = await Promise.all([run(u1), run(u2)]);
      return { stall, drop, restored: window.fetch === window.__origFetch };
    }, [BASE + fontStall, BASE + fontDrop]);
    assert.equal(result.stall.rejected, true);
    assert.ok(result.stall.elapsed >= 950 && result.stall.elapsed < 3500, `stall=${result.stall.elapsed}`);
    assert.equal(hitsFor('/' + BASE + fontStall).length, 3);
    assert.equal(result.drop.rejected, true);
    assert.ok(result.drop.elapsed < 2000, `drop=${result.drop.elapsed}`);
    assert.equal(hitsFor('/' + BASE + fontDrop).length, 3);
    assert.equal(result.restored, true);
  } finally {
    await ctx.close();
  }
});

test('unrelated requests, non-GET, query variants, unversioned fonts, and 404 pass through untouched', async () => {
  const font = 'assets/assets/fonts/Target.ttf';
  const manifest = 'assets/FontManifest.json';
  const unversioned = '/assets/assets/fonts/Target.ttf';
  const fullPath = '/' + BASE + font;
  routes.set(fullPath, (req, res) => {
    if (req.method === 'POST') {
      req.socket.destroy();
      return;
    }
    res.writeHead(404).end('missing');
  });
  routes.set('/' + BASE + font + '?bust=1', (req) => req.socket.destroy());
  routes.set(unversioned, (req) => req.socket.destroy());
  routes.set('/' + BASE + manifest, (req, res) => {
    res.writeHead(200, { 'Content-Type': 'application/json', 'Content-Length': 100 });
    res.write('[');
    const t = setTimeout(() => {
      if (!res.destroyed) res.end(']'.padEnd(99, ' '));
    }, 550); // longer than stall_timeout_ms: must NOT be aborted!
    req.on('close', () => clearTimeout(t));
  });
  servePage('/passthrough.html', [font]);
  const { ctx, page } = await openPage('/passthrough.html');
  try {
    const result = await page.evaluate(
      async ({ fontUrl, manifestUrl, unversionedUrl }) => {
        const failCount = async (fn) => {
          try {
            await fn();
            return 'ok';
          } catch {
            return 'err';
          }
        };
        const manifestText = await (await fetch(manifestUrl)).text();
        const postRes = await failCount(() => fetch(fontUrl, { method: 'POST' }));
        const queryRes = await failCount(() => fetch(fontUrl + '?bust=1'));
        const unvRes = await failCount(() => fetch(unversionedUrl));
        const reqPostRes = await failCount(() =>
          fetch(new Request(fontUrl, { method: 'POST' })),
        );
        const stillPatched = window.fetch !== window.__origFetch;
        const missingStatus = (await fetch(fontUrl)).status;
        const restored = window.fetch === window.__origFetch;
        return {
          manifestLen: manifestText.length,
          postRes,
          queryRes,
          unvRes,
          reqPostRes,
          stillPatched,
          missingStatus,
          restored,
          origCalls: window.__origCalls,
        };
      },
      { fontUrl: BASE + font, manifestUrl: BASE + manifest, unversionedUrl: unversioned },
    );
    assert.equal(result.manifestLen, 100);
    assert.equal(result.postRes, 'err');
    assert.equal(result.queryRes, 'err');
    assert.equal(result.unvRes, 'err');
    assert.equal(result.reqPostRes, 'err');
    assert.equal(result.stillPatched, true);
    assert.equal(result.missingStatus, 404);
    assert.equal(result.restored, true);
    assert.equal(result.origCalls.length, 6);
    assert.equal(result.origCalls.filter((c) => c.method === 'POST').length, 2);
    assert.equal(result.origCalls[0].hasInit, false);
    assert.equal(hitsFor('/' + BASE + manifest).length, 1);
    assert.equal(hits.filter((h) => h.path === fullPath && h.method === 'GET').length, 1);
    assert.equal(hitsFor(fullPath + '?bust=1').length, 1);
    assert.equal(hitsFor(unversioned).length, 1);
  } finally {
    await ctx.close();
  }
});

test('flutter-first-frame, caller AbortSignal, Request GET, and later wrapper preservation', async () => {
  const f1 = 'assets/assets/fonts/One.ttf';
  const f2 = 'assets/assets/fonts/Two.ttf';
  const payload = makePayload(512, 77);
  routes.set('/' + BASE + f1, (req, res, attempt) => {
    if (attempt === 1) {
      res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': payload.length });
      res.write(payload.subarray(0, 32));
      const t = setTimeout(() => {
        if (!res.destroyed) res.end(payload.subarray(32));
      }, 20000);
      req.on('close', () => clearTimeout(t));
      return;
    }
    res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': payload.length });
    res.end(payload);
  });
  routes.set('/' + BASE + f2, (_req, res) => {
    res.writeHead(200, { 'Content-Type': 'font/ttf', 'Content-Length': payload.length });
    res.end(payload);
  });

  // Case A: flutter-first-frame restores fetch even when a font was never requested
  servePage('/first-frame.html', [f1, f2]);
  let opened = await openPage('/first-frame.html');
  try {
    const restored = await opened.page.evaluate(() => {
      const before = window.fetch !== window.__origFetch;
      dispatchEvent(new Event('flutter-first-frame'));
      return { before, after: window.fetch === window.__origFetch };
    });
    assert.deepEqual(restored, { before: true, after: true });
  } finally {
    await opened.ctx.close();
  }

  // Case B: caller AbortSignal stops retrying immediately and restores fetch
  servePage('/caller-abort.html', [f1]);
  opened = await openPage('/caller-abort.html');
  try {
    const res = await opened.page.evaluate(async (u) => {
      const ac = new AbortController();
      setTimeout(() => ac.abort(), 80);
      try {
        await fetch(u, { signal: ac.signal });
        return { aborted: false };
      } catch (e) {
        return {
          aborted: true,
          name: e?.name,
          restored: window.fetch === window.__origFetch,
        };
      }
    }, BASE + f1);
    assert.equal(res.aborted, true);
    assert.equal(res.name, 'AbortError');
    assert.equal(res.restored, true);
    assert.equal(hitsFor('/' + BASE + f1).length, 1);
  } finally {
    await opened.ctx.close();
  }

  // Case C: Request GET recovers from stall, and a later window.fetch wrapper is preserved
  hits = [];
  servePage('/request-get.html', [f1]);
  opened = await openPage('/request-get.html');
  try {
    const res = await opened.page.evaluate(async (u) => {
      const outer = (input, init) => outerOrig(input, init);
      const outerOrig = window.fetch;
      window.fetch = outer;
      const r = await fetch(new Request(u, { method: 'GET' }));
      const bytes = Array.from(new Uint8Array(await r.arrayBuffer()));
      return { bytes, outerKept: window.fetch === outer };
    }, BASE + f1);
    assert.deepEqual(Buffer.from(res.bytes), payload);
    assert.equal(res.outerKept, true);
    assert.equal(hitsFor('/' + BASE + f1).length, 2);
  } finally {
    await opened.ctx.close();
  }
});
