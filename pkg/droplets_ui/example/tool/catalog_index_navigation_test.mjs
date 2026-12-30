import assert from 'node:assert/strict';
import test from 'node:test';
import { createStableIndexTarget, catalogHeaderPresent } from './catalog_index_navigation.mjs';

// Actual Source33 Range slider click geometry. Full visibility alone did
// not prove activation; three independent observations are now required.
const row = (id = 37891, dy = 0) => ({
  node: {backendDOMNodeId: id, name: 'Range slider', role: 'button'},
  rect: {left: 16, right: 215, top: 841.59375 + dy,
    bottom: 881.59375 + dy, width: 199, height: 40},
});

test('desktop index requires three stable samples of the same actual node', () => {
  const observe = createStableIndexTarget();
  assert.equal(observe([row()]), null);
  assert.equal(observe([row(37891, .1)]), null);
  const result = observe([row(37891, .2)]);
  assert.equal(result.samples.length, 3);
  assert.equal(result.rect.top, row(37891, .2).rect.top);
  assert.ok(result.samples.every(s => s.backendDOMNodeId === 37891));
});

test('missing, duplicate or replaced AX target restarts the bracket', () => {
  const observe = createStableIndexTarget();
  assert.equal(observe([row()]), null);
  assert.equal(observe([row()]), null);
  assert.equal(observe([]), null);
  assert.equal(observe([row()]), null);
  assert.equal(observe([row(), row(37892)]), null);
  assert.equal(observe([row()]), null);
  assert.equal(observe([row(37892)]), null);
  assert.equal(observe([row(37892)]), null);
  assert.equal(observe([row(37892)]).node.backendDOMNodeId, 37892);
});

test('moving or invalid geometry cannot establish a stable target', () => {
  const observe = createStableIndexTarget();
  assert.equal(observe([row()]), null);
  assert.equal(observe([row(37891, .2)]), null);
  assert.equal(observe([row(37891, .4)]), null);
  assert.equal(observe([row(37891, NaN)]), null);
  assert.equal(observe([row()]), null);
  assert.equal(observe([row()]), null);
  assert.ok(observe([row()]));
});

test('catalog header readiness accepts release StaticText and legacy banner forms', () => {
  assert.equal(catalogHeaderPresent([
    {role: 'StaticText', name: 'Component catalog'},
    {role: 'button', name: 'Button'},
  ]), true);
  assert.equal(catalogHeaderPresent([
    {role: 'banner', name: 'Component catalog Docs Docs Components'},
  ]), true);
  assert.equal(catalogHeaderPresent([
    {role: 'StaticText', name: 'Introduction'},
    {role: 'button', name: 'Explore Button'},
  ]), false);
});
