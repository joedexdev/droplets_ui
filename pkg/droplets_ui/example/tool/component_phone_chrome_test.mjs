import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';

import {
  BUDGET_US,
  TOLERANCE_US,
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
