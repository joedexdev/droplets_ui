import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import { catalogInteractionPlan } from './catalog_interactions.mjs';

const here = dirname(fileURLToPath(import.meta.url));

test('Select Search recipe exercises real popover filter typing and filtered selection', () => {
  const plan = catalogInteractionPlan.select_search_demo;
  assert.ok(plan);
  assert.deepEqual(plan.steps.map(step => step.phase), ['open', 'filter', 'choose']);
  const filter = plan.steps[1];
  assert.equal(filter.kind, 'type');
  assert.equal(filter.target.name, 'Search cities');
  assert.equal(filter.text, 'Ankara');
  assert.equal(filter.target.allowPointerProxy, undefined);
  assert.equal(filter.overlay, true);
  assert.equal(filter.witness.name, 'Berlin');
  assert.equal(filter.witness.absent, true);
  const choose = plan.steps[2];
  assert.equal(choose.target.name, 'Ankara');
  assert.equal(choose.witness.name, 'City, Ankara');
  assert.equal(choose.overlay, true);
  assert.ok(!plan.limitations.some(line => /not faked|disabled AX/i.test(line)));
});

test('disabled textbox pointer-proxy exception is removed from the harness', () => {
  const interactions = readFileSync(join(here, 'catalog_interactions.mjs'), 'utf8');
  const smoke = readFileSync(join(here, 'browser_release_smoke.mjs'), 'utf8');
  for (const source of [interactions, smoke]) {
    assert.ok(!source.includes('flutter-disabled-textbox-proxy'));
    assert.ok(!source.includes('proceeding to real typing with required value witness'));
  }
  assert.ok(!interactions.includes("?800:1200"));
});
