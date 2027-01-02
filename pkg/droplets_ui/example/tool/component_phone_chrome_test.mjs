import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';

import {
  BUDGET_US,
  TAB_SELECTOR,
  TOLERANCE_US,
  actionCounts,
  interactionPlan,
  intervalStats,
  percentile,
  safeResolve,
  summarizeChrome,
} from './component_phone_chrome.mjs';

test('percentile uses nearest rank', () => {
  assert.equal(percentile([], 0.95), null);
  assert.equal(percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0.5), 5);
  assert.equal(percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0.95), 10);
});

test('intervalStats separates budget, tolerance and dropped frames', () => {
  const base = 100;
  // Intervals: 16.6, 17.0 (tolerance only), 33.4 (double budget), 16.6.
  const frames = [base, base + 16.6, base + 33.6, base + 67.0, base + 83.6];
  const stats = intervalStats(frames);
  assert.equal(stats.frames, 5);
  assert.equal(stats.intervals, 4);
  assert.equal(stats.overBudget, 2); // 17.0 > 16.667, 33.4
  assert.equal(stats.overTolerance, 1); // 33.4 > 17.167
  assert.equal(stats.overDoubleBudget, 1);
  assert.ok(stats.p95Ms > BUDGET_US);
  assert.ok(TOLERANCE_US > BUDGET_US);
  assert.equal(intervalStats([]).p95Ms, null);
});

test('safeResolve rejects traversal and escapes', () => {
  const root = path.resolve('/tmp/react-dist');
  assert.equal(safeResolve(root, '/assets/index.js'), path.join(root, 'assets/index.js'));
  assert.equal(safeResolve(root, '/../secret.txt'), null);
  assert.equal(safeResolve(root, '/%2e%2e/secret.txt'), null);
  assert.equal(safeResolve(root, '/assets\\..\\x'), null);
  assert.equal(safeResolve(root, 'relative'), null);
});

test('summarizeChrome reports per-demo medians and preserves eligibility', () => {
  const row = (demo, p95, hosts) => ({
    demo,
    passive: { frames: 90, p50Ms: 16.7, p95Ms: p95, p99Ms: p95 + 1, overTolerance: 1 },
    interaction: { p50Ms: 16.7, p95Ms: p95 + 2, p99Ms: p95 + 4, overTolerance: 2, overDoubleBudget: 0 },
    readiness: { snapshot: { hostCount: hosts } },
  });
  const summary = summarizeChrome([
    row('glass-tab-bar-basic', 16.8, 1),
    row('glass-tab-bar-basic', 18.0, 2),
    row('glass-select-search', 16.7, 1),
  ]);
  const tabs = summary.find((item) => item.demo === 'glass-tab-bar-basic');
  assert.equal(tabs.samples, 2);
  assert.equal(tabs.passiveP95MedianMs, 17.4);
  assert.equal(tabs.readyHostsMedian, 1.5);
  assert.equal(summary.length, 2);
});

test('summarizeChrome excludes missing actions from performed action counts', () => {
  const row = (actions) => ({
    demo: 'glass-tabs-vertical',
    passive: { frames: 90, p50Ms: 16.7, p95Ms: 16.7, p99Ms: 17, overTolerance: 0 },
    interaction: { p50Ms: 16.7, p95Ms: 16.7, p99Ms: 17, overTolerance: 0, overDoubleBudget: 0 },
    readiness: { snapshot: { hostCount: 1 } },
    actions,
  });
  const missing = summarizeChrome([
    row(['tool-1:missing', 'tool-2:missing', 'tool-3:missing', 'tool-0:missing']),
  ])[0];
  assert.equal(missing.interactionActionsMedian, 0);
  assert.equal(missing.interactionMissingActionsMedian, 4);
  const mixed = summarizeChrome([row(['tap-1', 'tap-2:missing', 'tap-3'])])[0];
  assert.equal(mixed.interactionActionsMedian, 2);
  assert.equal(mixed.interactionMissingActionsMedian, 1);
  assert.deepEqual(actionCounts(undefined), { performed: 0, missing: 0 });
});

test('vertical tabs interaction plan finds role=radio segmented controls', async () => {
  const finds = [];
  const touchEvents = [];
  const cdp = {
    async send(method, params) {
      if (method === 'Runtime.evaluate') {
        const match = /^window\.__phoneFind\((.*)\)$/.exec(params.expression);
        assert.ok(match, params.expression);
        const opts = JSON.parse(match[1]);
        finds.push(opts);
        const found = opts.sel.includes('[role="radio"]') &&
          opts.within === '[aria-label="Tools"]';
        return {
          result: {
            value: found
              ? { x: 20, y: 40, rect: [0, 20, 40, 40], count: 4 }
              : null,
          },
        };
      }
      if (method === 'Input.dispatchTouchEvent') {
        touchEvents.push(params);
        return {};
      }
      throw new Error(`unexpected CDP method ${method}`);
    },
  };
  const actions = await interactionPlan(
    cdp,
    'session-1',
    'glass-tabs-vertical',
    0,
  );
  assert.deepEqual(actions, ['tool-1', 'tool-2', 'tool-3', 'tool-0']);
  assert.equal(finds.length, 4);
  assert.ok(finds.every((opts) => opts.sel === TAB_SELECTOR));
  assert.ok(TAB_SELECTOR.includes('[role="tab"]'));
  assert.ok(TAB_SELECTOR.includes('[role="radio"]'));
  assert.equal(touchEvents.filter((event) => event.type === 'touchStart').length, 4);
  assert.equal(touchEvents.filter((event) => event.type === 'touchEnd').length, 4);
});
