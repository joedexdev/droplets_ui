import { createHash } from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
const pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const upstream = join(root, '.research', 'original');
const sourcePath = 'src/components/liquid-glass/engine.ts';
const sha = data => createHash('sha256').update(data).digest('hex');
// Read the committed object, not a mutable working-copy shader.
const source = execFileSync('git', ['-C', upstream, 'show', `${pin}:${sourcePath}`], { encoding: 'utf8' });
const shader = name => {
  const match = source.match(new RegExp('const ' + name + ' = `([\\s\\S]*?)`'));
  if (!match) throw new Error(`Missing pinned ${name} shader`);
  return match[1];
};
const vertex = shader('VERTEX');
const fragment = shader('FRAGMENT');
const args = process.argv.slice(2);
const arg = key => { const i = args.indexOf(key); return i < 0 ? undefined : args[i + 1]; };
const browser = arg('--browser') ?? process.env.CHROME_PATH ?? [
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/usr/bin/chromium', '/usr/bin/google-chrome',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find(existsSync);
if (!browser) throw new Error('Specify an existing Chromium executable with --browser or CHROME_PATH');
const out = resolve(root, 'reference/captures');
const fixtures = JSON.parse(readFileSync(join(here, 'fixtures.json'), 'utf8'));
const selected = arg('--fixture') ? fixtures.filter(f => f.id === arg('--fixture')) : fixtures;
if (!selected.length) throw new Error('Unknown fixture');
const work = mkdtempSync(join(tmpdir(), 'liquid-reference-'));
try {
  const payload = JSON.stringify({ vertex, fragment, fixtures: selected }).replaceAll('<', '\\u003c');
  const driver = readFileSync(join(here, 'driver.js'), 'utf8');
  const html = join(work, 'capture.html');
  writeFileSync(html, `<!doctype html><meta charset="utf-8"><pre id="result"></pre><script>const input=${payload};\n${driver}\n</script>`);
  // One disposable browser instance. Explicit software ANGLE makes this an optical reference,
  // never a hardware-performance measurement. Do not alter the user's browser/profile.
  const result = spawnSync(browser, ['--headless', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
    '--no-first-run', '--no-default-browser-check', '--disable-background-networking',
    `--user-data-dir=${join(work, 'profile')}`, '--dump-dom', pathToFileURL(html).href],
  { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, timeout: 120000, windowsHide: true });
  if (result.error || result.status !== 0) throw new Error(`Browser capture failed: ${result.error ?? result.status}\n${result.stderr}`);
  const match = result.stdout.match(/<pre id="result">([A-Za-z0-9+/=]+)<\/pre>/);
  if (!match) throw new Error(`Missing browser result: ${result.stderr}\n${result.stdout.slice(0, 1000)}`);
  const report = JSON.parse(Buffer.from(match[1], 'base64').toString('utf8'));
  if (report.error) throw new Error(report.error);
  mkdirSync(out, { recursive: true });
  for (const item of report.captures) {
    for (const [key, suffix] of [['source', '-source.png'], ['composite', '.png'], ['layer', '-layer.png']]) {
      const bytes = Buffer.from(item[key].split(',')[1], 'base64');
      if (bytes.subarray(0, 8).toString('hex') !== '89504e470d0a1a0a') throw new Error('Invalid PNG');
      const name = item.id + suffix;
      writeFileSync(join(out, name), bytes);
      item[key] = { file: name, sha256: sha(bytes), bytes: bytes.length };
    }
    console.log(`${item.id}: ${item.width}x${item.height} ${item.composite.sha256}`);
  }
  const manifest = { upstream: { commit: pin, path: sourcePath, sourceSha256: sha(source), vertexSha256: sha(vertex), fragmentSha256: sha(fragment) },
    environment: report.environment, driverSha256: sha(driver), fixtureFileSha256: sha(readFileSync(join(here, 'fixtures.json'))),
    captureScope: 'Pinned GLSL, explicit synthetic textures and uniforms; no React, DOM capture, CSS shadows, browser input, or hardware performance claim.',
    captures: report.captures };
  writeFileSync(join(out, arg('--fixture') ? `manifest-${selected[0].id}.json` : 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
} finally {
  rmSync(work, { recursive: true, force: true, maxRetries: 3, retryDelay: 100 });
}
