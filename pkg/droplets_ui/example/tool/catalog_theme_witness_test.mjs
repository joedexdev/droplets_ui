import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import {
  THEME_LABEL,
  THEME_LIGHT_LUMINANCE_FLOOR,
  THEME_LUMINANCE_DELTA,
  THEME_WITNESS_VERSION,
  THEME_WITNESS_TIMEOUT_MS,
  THEME_WITNESS_INTERVAL_MS,
  luminance,
  themeStateFromAxNodes,
  decideThemeWitness,
  waitForThemeWitness,
} from './catalog_theme_witness.mjs';

const __here = dirname(fileURLToPath(import.meta.url));

function ax(theme) {
  return [{
    role: 'button',
    name: `${THEME_LABEL} — current ${theme} ${THEME_LABEL} — current ${theme}`,
  }];
}

function frame(cornerRgb, tag) {
  return {
    cornerRgb,
    luminance: luminance(cornerRgb),
    before: { t: 0 },
    after: { t: 1 },
    sha256: `${tag}-sha`,
    sampledRgbSha256: `${tag}-sampled`,
  };
}

function fakeClock() {
  let value = 0;
  return {
    now: () => value,
    sleep: async ms => { value += ms; },
    advance: ms => { value += ms; },
    get value() { return value; },
  };
}

test('pure decision accepts first fresh dark frame only after click and preserves 64 delta threshold', () => {
  const light = frame([251, 251, 252], 'light');
  const dark = frame([13, 14, 16], 'dark');
  const baseline = luminance(light.cornerRgb);
  assert.equal(luminance([251, 251, 252]), 0.2126 * 251 + 0.7152 * 251 + 0.0722 * 252);
  assert.equal(decideThemeWitness({
    expectedTheme: 'dark', axTheme: 'dark', frame: dark,
    baselineLuminance: baseline, clicked: false,
  }).reason, 'before-click');
  assert.equal(decideThemeWitness({
    expectedTheme: 'dark', axTheme: 'light', frame: dark,
    baselineLuminance: baseline, clicked: true,
  }).reason, 'wrong-ax-theme');
  assert.equal(decideThemeWitness({
    expectedTheme: 'dark', axTheme: 'dark', frame: light,
    baselineLuminance: baseline, clicked: true,
  }).reason, 'stale-dark-frame');
  assert.equal(decideThemeWitness({
    expectedTheme: 'dark', axTheme: 'dark', frame: dark,
    baselineLuminance: baseline, threshold: THEME_LUMINANCE_DELTA, clicked: true,
  }).accepted, true);
  // The existing check is `delta < 64` -> fail; exact boundary 64 passes.
  const darkValue = luminance(dark.cornerRgb);
  assert.equal(decideThemeWitness({
    expectedTheme: 'dark', axTheme: 'dark', frame: dark,
    baselineLuminance: darkValue + 63.9, threshold: 64, clicked: true,
  }).accepted, false);
  assert.equal(decideThemeWitness({
    expectedTheme: 'dark', axTheme: 'dark', frame: dark,
    baselineLuminance: darkValue + 64, threshold: 64, clicked: true,
  }).accepted, true);
  assert.equal(decideThemeWitness({
    expectedTheme: 'light', axTheme: 'light', frame: light,
    baselineLuminance: null, clicked: true,
  }).accepted, true);
  const staleLight = decideThemeWitness({
    expectedTheme: 'light', axTheme: 'light', frame: dark,
    baselineLuminance: null, clicked: true,
  });
  assert.equal(staleLight.accepted, false);
  assert.equal(staleLight.reason, 'stale-light-frame');
  assert.ok(staleLight.luminance < THEME_LIGHT_LUMINANCE_FLOOR);
  assert.equal(themeStateFromAxNodes(ax('light')), 'light');
  assert.equal(themeStateFromAxNodes(ax('dark')), 'dark');
  assert.equal(themeStateFromAxNodes([]), null);
  assert.equal(themeStateFromAxNodes([
    { role: 'button', name: `${THEME_LABEL} — current light` },
    { role: 'button', name: `${THEME_LABEL} — current dark` },
  ]), null);
});

test('wait helper retries stale frames then accepts the first fresh frame without extra clicks', async () => {
  const clock = fakeClock();
  const baseline = luminance([251, 251, 252]);
  const frames = [
    frame([251, 251, 252], 'stale-1'),
    frame([251, 251, 252], 'stale-2'),
    frame([13, 14, 16], 'fresh-3'),
  ];
  let captures = 0;
  let observeCalls = 0;
  const attempts = [];
  const result = await waitForThemeWitness({
    expectedTheme: 'dark',
    baselineLuminance: baseline,
    clicked: true,
    timeoutMs: 1000,
    intervalMs: 100,
    now: clock.now,
    sleep: clock.sleep,
    observeAx: async () => { observeCalls++; return ax('dark'); },
    captureFrame: async () => frames[captures++],
    onAttempt: observation => attempts.push(observation),
  });
  assert.equal(observeCalls, 3);
  assert.equal(captures, 3);
  assert.equal(result.attempts, 3);
  assert.equal(result.decision.accepted, true);
  assert.equal(result.frames.length, 3);
  assert.equal(result.frames[0].sha256, 'stale-1-sha');
  assert.equal(result.frames[1].sha256, 'stale-2-sha');
  assert.equal(result.frames[2].sha256, 'fresh-3-sha');
  assert.equal(result.frames[2].luminance, luminance([13, 14, 16]));
  assert.ok(result.decision.delta >= THEME_LUMINANCE_DELTA);
  assert.deepEqual(result.axThemes, ['dark', 'dark', 'dark']);
  assert.equal(attempts.length, 3);
  assert.equal(attempts[0].decision.reason, 'stale-dark-frame');
  assert.equal(attempts[1].decision.reason, 'stale-dark-frame');
  assert.equal(attempts[2].decision.reason, 'fresh');
});

test('wait helper never accepts a never-fresh sequence and rejects with bounded timeout', async () => {
  const clock = fakeClock();
  const stale = frame([251, 251, 252], 'stale');
  const attempts = [];
  let captures = 0;
  await assert.rejects(
    waitForThemeWitness({
      expectedTheme: 'dark',
      baselineLuminance: luminance([251, 251, 252]),
      clicked: true,
      timeoutMs: 250,
      intervalMs: 50,
      now: clock.now,
      sleep: clock.sleep,
      observeAx: async () => ax('dark'),
      captureFrame: async () => { captures++; return stale; },
      onAttempt: observation => attempts.push(observation),
    }),
    error => /Theme witness timeout after \d+ attempt\(s\) for dark/.test(error.message) &&
      /stale-dark-frame/.test(error.message),
  );
  assert.ok(attempts.length >= 2);
  assert.equal(captures, attempts.length);
  assert.ok(attempts.every(observation => !observation.decision.accepted));
  assert.ok(clock.value >= 250);
});

test('wait helper fails closed on wrong AX theme and never captures/accepts a frame', async () => {
  const clock = fakeClock();
  let captures = 0;
  await assert.rejects(
    waitForThemeWitness({
      expectedTheme: 'dark',
      baselineLuminance: luminance([251, 251, 252]),
      clicked: true,
      timeoutMs: 200,
      intervalMs: 50,
      now: clock.now,
      sleep: clock.sleep,
      observeAx: async () => ax('light'),
      captureFrame: async () => { captures++; return frame([13, 14, 16], 'dark'); },
    }),
    error => /Theme witness timeout/.test(error.message) && /wrong-ax-theme/.test(error.message),
  );
  assert.equal(captures, 0);
});

test('wait helper requires an actual click before observing and never acts on its own', async () => {
  let observes = 0;
  let captures = 0;
  await assert.rejects(
    waitForThemeWitness({
      expectedTheme: 'light',
      clicked: false,
      observeAx: async () => { observes++; return ax('light'); },
      captureFrame: async () => { captures++; return frame([251, 251, 252], 'light'); },
    }),
    /requires an actual click/,
  );
  assert.equal(observes, 0);
  assert.equal(captures, 0);
  assert.equal(THEME_WITNESS_VERSION, 'catalog-theme-witness/1');
  assert.equal(THEME_LABEL, 'Cycle light, dark and system theme');
  assert.equal(THEME_LUMINANCE_DELTA, 64);
  assert.equal(THEME_WITNESS_TIMEOUT_MS, 8000);
  assert.equal(THEME_WITNESS_INTERVAL_MS, 100);
});

test('light witness accepts expected light AX + valid frame without requiring a dark delta', async () => {
  const clock = fakeClock();
  const result = await waitForThemeWitness({
    expectedTheme: 'light',
    baselineLuminance: null,
    clicked: true,
    timeoutMs: 100,
    intervalMs: 10,
    now: clock.now,
    sleep: clock.sleep,
    observeAx: async () => ax('light'),
    captureFrame: async () => frame([251, 251, 252], 'light'),
  });
  assert.equal(result.attempts, 1);
  assert.equal(result.decision.accepted, true);
  assert.equal(result.decision.delta, null);
});

test('light witness rejects a stale dark frame until a bright frame arrives', async () => {
  const clock = fakeClock();
  const frames = [
    frame([13, 14, 16], 'dark-stale'),
    frame([251, 251, 252], 'light-fresh'),
  ];
  let captures = 0;
  const attempts = [];
  const result = await waitForThemeWitness({
    expectedTheme: 'light',
    baselineLuminance: null,
    clicked: true,
    timeoutMs: 100,
    intervalMs: 10,
    now: clock.now,
    sleep: clock.sleep,
    observeAx: async () => ax('light'),
    captureFrame: async () => frames[captures++],
    onAttempt: observation => attempts.push(observation),
  });
  assert.equal(captures, 2);
  assert.equal(result.attempts, 2);
  assert.equal(attempts[0].decision.reason, 'stale-light-frame');
  assert.equal(attempts[1].decision.reason, 'fresh');
  assert.equal(result.decision.accepted, true);
});

test('harness integration keeps one real click per transition, removes fixed pause, and records witness', () => {
  const source = readFileSync(join(__here, 'browser_release_smoke.mjs'), 'utf8');
  const start = source.indexOf('async function setupCatalog(prefix)');
  const end = source.indexOf("await setupCatalog('catalog-');", start);
  assert.ok(start >= 0 && end > start);
  const setup = source.slice(start, end);
  assert.equal((setup.match(/await click\(themeLabel/g) ?? []).length, 1);
  assert.match(setup, /captureThemeTransition\(\{expectedTheme: 'light'\}\)/);
  assert.match(setup, /captureThemeTransition\(\{expectedTheme: 'dark', baselineLuminance: lightLuminance\}\)/);
  assert.match(setup, /waitForThemeWitness\(/);
  assert.match(setup, /catalogThemeWitness/);
  assert.doesNotMatch(setup, /pause\(500\)/);
  assert.doesNotMatch(setup, /page\.click|mouseClick|\.click\(/);
  assert.match(source, /import \{[\s\S]*waitForThemeWitness[\s\S]*\} from '\.\/catalog_theme_witness\.mjs'/);
});
