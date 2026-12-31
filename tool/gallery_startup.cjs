// Benchmark the actual release entry, never a loading screen. Use a fresh
// browser process per sample, then reload with the same HTTP cache.
// Usage: CHROMIUM=... node tool/gallery_startup.cjs OUT ROUNDS MBPS LATENCY_MS BUILD [BUILD ...]
// Prefix a local build with br: to model the Gallery's Brotli Wasm sidecars.
const { chromium } = require('playwright'),
  fs = require('node:fs'),
  http = require('node:http'),
  path = require('node:path'),
  z = require('node:zlib'),
  crypto = require('node:crypto');
const [out, rounds, mbps, rtt, ...dirs] = process.argv.slice(2);
if (
  !dirs.length ||
  !Number.isSafeInteger(+rounds) ||
  +rounds < 1 ||
  !Number.isFinite(+mbps) ||
  +mbps < 0 ||
  !Number.isFinite(+rtt) ||
  +rtt < 0 ||
  !process.env.CHROMIUM
)
  throw Error('Expected CHROMIUM and OUT ROUNDS MBPS LATENCY_MS BUILD [BUILD ...]');
if (fs.existsSync(out + '.json') || fs.existsSync(out + '.failure.json'))
  throw Error('Output exists');
const mime = {
  html: 'text/html',
  js: 'application/javascript',
  mjs: 'application/javascript',
  wasm: 'application/wasm',
  ttf: 'font/ttf',
  otf: 'font/otf',
  json: 'application/json',
  svg: 'image/svg+xml',
  png: 'image/png',
};
const sha = (bytes) => crypto.createHash('sha256').update(bytes).digest('hex');
async function serve(dir) {
  const brotli = dir.startsWith('br:');
  if (brotli) dir = dir.slice(3);
  const cache = new Map();
  function add(p = '') {
    for (const f of fs.readdirSync(path.join(dir, p), { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const file = path.join(p, f.name);
      if (f.isDirectory()) add(file);
      if (!f.isFile() || /\.(map|gz|br|symbols)$/.test(file)) continue;
      const key = file.split(path.sep).join('/');
      const alias = key.replace(/^v\/[0-9a-f]{24}\//, '');
      if (alias !== key && cache.has('/' + alias)) {
        const original = cache.get('/' + alias);
        if (sha(fs.readFileSync(path.join(dir, file))) !== original.hash) throw Error('Cache alias mismatch');
        cache.set('/' + key, original);
        continue;
      }
      const data = fs.readFileSync(path.join(dir, file)),
        ext = file.split('.').pop();
      const br =
        brotli &&
        (file === 'main.dart.wasm' ||
          file === 'canvaskit/skwasm.wasm' ||
          file === 'canvaskit/skwasm_heavy.wasm');
      const gz = br
        ? z.brotliCompressSync(data, { params: { [z.constants.BROTLI_PARAM_QUALITY]: 11 } })
        : data.length >= 1024 && !/^(png|jpg|woff2|ico)$/.test(ext)
          ? z.gzipSync(data, { level: 9 })
          : data;
      const zipped = gz.length < data.length;
      cache.set('/' + key, {
        br,
        data: zipped ? gz : data,
        hash: sha(data),
        zipped,
        mime: mime[ext] || 'application/octet-stream',
      });
    }
  }
  add();
  const app = http.createServer((req, res) => {
    const u = new URL(req.url, 'http://localhost').pathname;
    const f = cache.get(u == '/' ? '/index.html' : u);
    if (!f) return res.writeHead(404).end();
    const headers = {
      'Content-Type': f.mime,
      'Cache-Control': u.startsWith('/assets/assets/fonts/') ? 'public, max-age=86400' : 'no-cache',
      'Cross-Origin-Opener-Policy': 'same-origin',
      'Cross-Origin-Embedder-Policy': 'credentialless',
      'X-Content-Type-Options': 'nosniff',
      ETag: '"' + f.hash + '"',
    };
    if (/^\/v\/[0-9a-f]{24}\/(assets|canvaskit)\//.test(u) ||
        /^\/main\.dart\.(js|mjs|wasm)\?v=[a-f0-9]{24}$/.test(req.url))
      headers['Cache-Control'] = 'public, max-age=86400, immutable';
    if (req.headers['if-none-match'] === headers.ETag) return res.writeHead(304, headers).end();
    if (f.zipped) headers['Content-Encoding'] = f.br ? 'br' : 'gzip';
    res.writeHead(200, { ...headers, 'Content-Length': f.data.length }).end(f.data);
  });
  await new Promise((r) => app.listen(0, '127.0.0.1', r));
  return {
    brotli,
    app,
    url: 'http://127.0.0.1:' + app.address().port + '/',
    hashes: Object.fromEntries(
      [...cache]
        .filter(([k]) => /wasm$|index.html|bootstrap.js|ttf$|FontManifest/.test(k))
        .map(([k, f]) => [k, f.hash]),
    ),
  };
}
(async () => {
  const entries = [];
  for (const dir of dirs) entries.push(dir.startsWith('https:') ? { url: dir } : await serve(dir));
  const results = [];
  for (let i = 0; i < +rounds; i++) {
    for (const index of entries.map((_, j) => (i + j) % entries.length)) {
      const browser = await chromium.launch({
        executablePath: process.env.CHROMIUM,
        args: [
          '--enable-gpu',
          '--use-angle=metal',
          '--ignore-gpu-blocklist',
          '--disable-background-timer-throttling',
        ],
        ignoreDefaultArgs: ['--disable-gpu'],
      });
      try {
        const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
        const errors = [];
        const pending = new Map();
        const completed = [];
        const describe = (request) => {
          const url = new URL(request.url());
          return url.origin === new URL(entries[index].url).origin
            ? url.pathname
            : '[external]';
        };
        page.on('requestfinished', (r) => {
          pending.delete(r);
          completed.push(describe(r));
        });
        page.on('requestfailed', (r) => {
          pending.delete(r);
          if (r.failure()?.errorText !== 'net::ERR_ABORTED')
            errors.push(describe(r) + ' ' + r.failure()?.errorText);
        });
        page.on('request', (r) => {
          pending.set(r, Date.now());
          if (/^https?:/.test(r.url()) && new URL(r.url()).origin !== new URL(entries[index].url).origin)
            errors.push('unexpected external request');
        });
        page.on('pageerror', (e) => errors.push(String(e)));
        page.on('response', (r) => {
          if (r.status() >= 400) errors.push(describe(r.request()) + ' ' + r.status());
        });
        const c = await page.context().newCDPSession(page);
        await c.send('Network.enable');
        if (+mbps)
          await c.send('Network.emulateNetworkConditions', {
            offline: false,
            latency: +rtt,
            downloadThroughput: mbps * 125000,
            uploadThroughput: mbps * 62500,
          });
        await page.addInitScript(() => {
          addEventListener(
            'flutter-first-frame',
            () => {
              window.flutterFirst = performance.now();
              requestAnimationFrame(() =>
                requestAnimationFrame(() => (window.shown = performance.now())),
              );
            },
            { once: true },
          );
        });
        for (const mode of ['cold', 'reload']) {
          completed.length = 0;
          pending.clear();
          const start = Date.now();
          try {
            if (mode === 'cold') await page.goto(entries[index].url, { waitUntil: 'commit' });
            else await page.reload({ waitUntil: 'commit' });
            await page.waitForFunction(() => window.shown > 0, null, { timeout: 120000 });
          } catch (error) {
            // Keep a stalled navigation visible even if prior pairs completed.
            const end = Date.now();
            const failure = {
              index, i, mode, elapsedMs: end - start, reason: error.name,
              pending: [...pending].map(([request, since]) => ({
                path: describe(request), elapsedMs: end - since,
              })),
              completed, errors,
            };
            fs.writeFileSync(out + '.failure.json', JSON.stringify(failure, null, 2));
            throw error;
          }
          const row = await page.evaluate(() => {
            const gl = document.createElement('canvas').getContext('webgl2');
            const renderer = gl?.getParameter(
              gl.getExtension('WEBGL_debug_renderer_info')?.UNMASKED_RENDERER_WEBGL,
            );
            const resources = performance
              .getEntries()
              .filter((r) => ['navigation', 'resource'].includes(r.entryType))
              .map((r) => [
                new URL(r.name).pathname,
                Math.round(r.startTime),
                Math.round(r.responseEnd),
                r.transferSize,
                r.encodedBodySize,
              ]);
            return {
              first: Math.round(window.flutterFirst),
              paint: Math.round(window.shown),
              isolated: crossOriginIsolated,
              renderer,
              resources,
              transfer: resources.reduce((s, r) => s + r[3], 0),
            };
          });
          console.log(index, i, mode, row.first, row.paint, row.transfer, errors);
          if (i === 0) await page.screenshot({ path: out + '-' + index + '-' + mode + '.png' });
          if (
            !row.isolated ||
            !row.renderer ||
            /swiftshader|software|llvmpipe|unknown|disabled/i.test(row.renderer) ||
            !row.resources.some((r) => r[0] === '/main.dart.wasm') ||
            !row.resources.some((r) => r[0].includes('skwasm') && r[0].endsWith('.wasm')) ||
            row.resources.some((r) => r[0] === '/main.dart.js') ||
            errors.length
          )
            throw Error(JSON.stringify({ errors, row }));
          if (mode === 'cold' && row.resources.filter((r) => r[0] === '/main.dart.wasm').length !== 1)
            throw Error('duplicate app download');
          results.push({ index, i, mode, ...row });
        }
      } finally {
        await browser.close();
      }
      fs.writeFileSync(
        out + '.json',
        JSON.stringify(
          {
            mbps: +mbps,
            rtt: +rtt,
            builds: entries.map((e) => ({ brotli: e.brotli, hashes: e.hashes })),
            results,
          },
          null,
          2,
        ),
      );
    }
  }
  for (const e of entries) e.app?.close();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
