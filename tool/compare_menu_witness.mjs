// Open the actual controls using their independently measured accessible bounds.
// Verify the resulting menuitem/checked state; never treat a screenshot alone as a pass.
import { createRequire } from 'node:module';
import { createServer } from 'node:http';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {
  prepareMotionClock,
  freezeAnimations,
  advanceMotionClock,
} from './gallery_motion.mjs';
const { chromium } = createRequire(import.meta.url)('playwright');
const [build, out, theme = 'light', variant = 'both'] = process.argv.slice(2);
if (
  !build ||
  !out ||
  !['light', 'dark'].includes(theme) ||
  !['r', 'f', 'both'].includes(variant)
) {
  throw Error(
    'Usage: node tool/compare_menu_witness.mjs BUILD OUTPUT light|dark [r|f|both]',
  );
}
const dir = path.resolve(out, theme);
fs.mkdirSync(dir, { recursive: true });
const sha = (file) =>
  createHash('sha256').update(fs.readFileSync(file)).digest('hex');
// Compare only a gallery build already tied to the checked-in upstream pin.
const pin = JSON.parse(fs.readFileSync('reference/upstream_manifest.json'))
  .sources[0].commit;
const manifest = JSON.parse(
  fs.readFileSync(path.join(build, 'flutter-build.json')),
);
const archive = fs.openSync(path.join(build, 'upstream.tar'), 'r');
try {
  const actual = execFileSync('git', ['get-tar-commit-id'], {
    stdio: [archive, 'pipe', 'pipe'],
    encoding: 'utf8',
  }).trim();
  if (
    actual !== pin ||
    manifest.pin !== pin ||
    manifest.mainSha256 !== sha(path.join(build, 'flutter/main.dart.js'))
  ) {
    throw Error(
      'The React archive or compiled Flutter image does not match the reference manifest.',
    );
  }
} finally {
  fs.closeSync(archive);
}
const browser = await chromium.launch({
  executablePath: process.env.CHROMIUM,
  args: [
    '--enable-unsafe-swiftshader',
    '--enable-webgl',
    '--ignore-gpu-blocklist',
  ],
});
const records = [];
const serverFor = async (base) => {
  const server = createServer((req, res) => {
    const u = new URL(req.url, 'http://localhost'),
      filename = path.resolve(
        base,
        '.' + (u.pathname === '/' ? '/index.html' : u.pathname),
      );
    if (
      !filename.startsWith(base + path.sep) ||
      !fs.statSync(filename, { throwIfNoEntry: false })?.isFile()
    ) {
      res.writeHead(404);
      res.end();
      return;
    }
    res.setHeader(
      'Content-Type',
      {
        '.js': 'text/javascript',
        '.html': 'text/html',
        '.css': 'text/css',
        '.wasm': 'application/wasm',
        '.json': 'application/json',
        '.ttf': 'font/ttf',
      }[path.extname(filename)] ?? 'application/octet-stream',
    );
    fs.createReadStream(filename).pipe(res);
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  return server;
};
async function locate(p, name) {
  const locators = [
    p.getByRole('button', { name, exact: true }),
    p.getByRole('menuitem', { name, exact: true }),
    p.getByRole('menuitemcheckbox', { name, exact: true }),
    p.getByRole('menuitemradio', { name, exact: true }),
    p.getByRole('checkbox', { name, exact: true }),
    p.getByRole('radio', { name, exact: true }),
    p.getByLabel(name, { exact: true }),
    p.getByText(name, { exact: true }),
  ];
  for (const loc of locators) {
    for (const e of await loc.all()) {
      const box = await e.boundingBox();
      if (box && box.width > 0 && box.height > 0) {
        return { e, box };
      }
    }
  }
  throw Error(
    'No visible accessible control: ' +
      name +
      '; ' +
      (await p.locator('body').ariaSnapshot()).slice(0, 750),
  );
}
const probes = [
  {
    slug: 'glass-dropdown-menu-group',
    trigger: { r: 'More', f: 'More message actions' },
    expect: 'Mark as read',
  },
  {
    slug: 'glass-menu-basic',
    trigger: 'More',
    expect: 'Move to',
    nested: 'Favourites',
  },
  {
    slug: 'glass-menu-options',
    trigger: 'View',
    expect: 'Preview',
    check: 'Preview',
  },
  ...['Open above', 'Open to the left', 'Open to the right', 'Open below'].map(
    (trigger, i) => ({
      slug: 'glass-menu-sides',
      trigger,
      expect: 'Rename',
      part: ['top', 'left', 'right', 'bottom'][i],
    }),
  ),
];
const preparation = async (page, key, url) => {
  await prepareMotionClock(page, Date.UTC(2026, 0, 1));
  await page.goto(url);
  await page.waitForSelector(key === 'r' ? '#root > *' : 'flt-glass-pane', {
    state: 'attached',
  });
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(850);
  await freezeAnimations(page);
  await advanceMotionClock(page, 2400);
};
async function semantics(page, key) {
  if (key === 'f') {
    const h = page.locator('flt-semantics-placeholder');
    if (await h.count()) await h.first().evaluate((n) => n.click());
    await advanceMotionClock(page, 96);
  }
}
async function optionState(page, label) {
  const { e } = await locate(page, label);
  const state = await e.evaluate((n) => {
    for (let i = 0; i < 6 && n; i++, n = n.parentElement) {
      if (n.hasAttribute('aria-checked'))
        return [
          n.role || n.getAttribute('role'),
          n.getAttribute('aria-checked'),
        ];
      if (
        n instanceof HTMLInputElement &&
        ['radio', 'checkbox'].includes(n.type)
      )
        return [n.type, String(n.checked)];
    }
    return null;
  });
  if (state) return { via: state[0], value: state[1] === 'true' };
  const snapshot = await page.locator('body').ariaSnapshot();
  const match =
    label === 'Preview'
      ? /Preview: (on|off)/.exec(snapshot)
      : /Sort: (Name|Date modified|Size)/.exec(snapshot);
  if (!match)
    throw Error(
      'Unavailable check state for ' + label + ': ' + snapshot.slice(-1400),
    );
  return {
    via: 'live region (no menu-row checked role)',
    value: label === 'Preview' ? match[1] === 'on' : match[1] === label,
  };
}
try {
  for (const k of variant === 'both' ? ['r', 'f'] : [variant]) {
    const base = path.resolve(build, k === 'r' ? 'react/dist' : 'flutter'),
      server = await serverFor(base);
    try {
      for (const q of probes.filter(
        (q) => !process.env.PROBES || q.slug.includes(process.env.PROBES),
      )) {
        const opts = {
          viewport: { width: 680, height: 520 },
          colorScheme: theme,
          deviceScaleFactor: 1,
        };
        const visual = await browser.newPage(opts),
          probe = k === 'r' ? visual : await browser.newPage(opts);
        const rec = {
          renderer: k,
          slug: q.slug,
          part: q.part,
          trigger: typeof q.trigger === 'object' ? q.trigger[k] : q.trigger,
          inputs: [],
          images: [],
        };
        records.push(rec);
        try {
          const pages = Array.from(new Set([visual, probe]));
          let tick = (ms) =>
            Promise.all(pages.map((p) => advanceMotionClock(p, ms)));
          const url =
            'http://127.0.0.1:' + server.address().port + '/?demo=' + q.slug;
          await Promise.all(pages.map((p) => preparation(p, k, url)));
          await semantics(probe, k);
          const step = async (label, mode = 'click') => {
            const { box } = await locate(probe, label),
              x = box.x + box.width / 2,
              y = box.y + box.height / 2;
            rec.inputs.push({ label, mode, x, y });
            await Promise.all(
              pages.map(async (p) => {
                if (mode === 'hover') await p.mouse.move(x, y);
                else {
                  await p.mouse.click(x, y);
                  await p.mouse.move(4, 4);
                }
              }),
            );
            if (mode === 'hover') await tick(500);
          };
          const shot = async (phase) => {
            const file =
              q.slug +
              (q.part ? '-' + q.part : '') +
              '-' +
              phase +
              '-' +
              k +
              '.png';
            await visual.screenshot({ path: path.join(dir, file) });
            rec.images.push({ phase, file, sha256: sha(path.join(dir, file)) });
          };
          await shot('rest');
          await step(rec.trigger);
          await tick(272);
          await shot('arriving');
          await tick(688);
          await locate(probe, q.expect);
          await shot('open');
          let expected = q.expect;
          if (q.nested) {
            await step(q.expect, 'hover');
            try {
              await locate(probe, q.nested);
            } catch {
              await step(q.expect);
            }
            await tick(960);
            await locate(probe, q.nested);
            await shot('nested');
            rec.nestedConfirmed = q.nested;
            expected = q.nested;
          }
          if (q.check) {
            for (const [label, phase] of [
              [q.check, 'checked'],
              ['Date modified', 'radio'],
            ]) {
              const was = await optionState(probe, label);
              await step(label);
              await tick(350);
              const now = await optionState(probe, label);
              if (was.value || !now.value)
                throw Error(
                  label + ' toggle failed: ' + JSON.stringify({ was, now }),
                );
              (rec.selections ??= []).push({ label, was, now });
              await shot(phase);
            }
          }
          // Only now enable a11y on the visually captured page. It can change the normal drawing path.
          if (visual !== probe) await semantics(visual, k);
          await locate(visual, expected);
          if (q.check) {
            for (const label of [q.check, 'Date modified']) {
              const final = await optionState(visual, label);
              if (!final.value)
                throw Error('Normal input replay did not change ' + label);
            }
          }
          rec.openConfirmed = q.expect;
          rec.passed = true;
        } catch (e) {
          rec.passed = false;
          rec.reason = String(e.message);
          console.error(q.slug, k, rec.reason);
        } finally {
          await visual.close();
          if (visual !== probe) await probe.close();
          fs.writeFileSync(
            path.join(dir, 'witness-' + k + '.json'),
            JSON.stringify(
              {
                theme,
                upstream: pin,
                artifact: sha(
                  path.join(base, k === 'r' ? 'index.html' : 'main.dart.js'),
                ),
                capture:
                  'ordinary pointer, never enable semantics on visual page until after all screenshots',
                records: records.filter((r) => r.renderer === k),
              },
              null,
              2,
            ),
          );
        }
      }
    } finally {
      server.close();
    }
  }
} finally {
  await browser.close();
}
if (records.some((r) => !r.passed)) process.exitCode = 2;
