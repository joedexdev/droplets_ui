import assert from 'node:assert/strict';
import test from 'node:test';
import { createHash } from 'node:crypto';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  REACT_READINESS_POLICY,
  componentDrawnMarkerAccepted,
  summarizeReactHosts,
  controlCanvasFamilyFromStructure,
  controlCanvasEvidenceAccepted,
  summarizeControlCanvases,
  makeReactReadinessRecord,
  waitForReactReadiness,
  buildReadinessCaptureBinding,
} from './gallery_readiness.mjs';

function controlStructure(overrides = {}) {
  return {
    canvasAriaHidden: true,
    canvasPointerEventsNone: true,
    canvasAbsolute: true,
    parentTag: 'BUTTON',
    parentSlot: 'checkbox',
    parentRole: 'checkbox',
    parentType: 'button',
    parentAriaChecked: true,
    parentOrientation: null,
    parentHasSliderThumbInput: false,
    sliderTag: null,
    sliderSlot: null,
    sliderRole: null,
    sliderOrientation: null,
    fieldTag: null,
    fieldSlot: null,
    ...overrides,
  };
}

const SWITCH_STRUCTURE = controlStructure({ parentSlot: 'switch', parentRole: 'switch' });
const RANGE_STRUCTURE = controlStructure({
  parentTag: 'DIV',
  parentSlot: 'slider-track',
  parentRole: null,
  parentType: null,
  parentAriaChecked: false,
  parentOrientation: 'horizontal',
  parentHasSliderThumbInput: true,
  sliderTag: 'DIV',
  sliderSlot: 'slider',
  sliderRole: 'group',
  sliderOrientation: 'horizontal',
  fieldTag: 'DIV',
  fieldSlot: 'field',
});

function controlCanvas(overrides = {}) {
  return {
    visible: true,
    structure: controlStructure(),
    geometryFinite: true,
    hostVisible: true,
    centered: true,
    coversHost: true,
    readable: true,
    painted: true,
    paintedPixels: 1097,
    maxAlpha: 255,
    backingWidth: 40,
    backingHeight: 57,
    cssWidth: 39.6,
    cssHeight: 57.2,
    ...overrides,
  };
}

function controlPageState(canvases, overrides = {}) {
  return {
    dpr: 1, locale: 'en-US', timeZone: 'UTC', fallbackCount: 0,
    canvasCount: canvases.length, visibleCanvasCount: canvases.length,
    hosts: [], standaloneCanvases: canvases,
    ...overrides,
  };
}

function canonicalJson(value) {
  if (Array.isArray(value)) return '[' + value.map(canonicalJson).join(',') + ']';
  if (value && typeof value === 'object') {
    return '{' + Object.keys(value).sort().map(key =>
      JSON.stringify(key) + ':' + canonicalJson(value[key])).join(',') + '}';
  }
  return JSON.stringify(value);
}

test('shared data-glass-ready host is ready without component-canvas evidence', () => {
  const summary = summarizeReactHosts([{ genericReady: true, moving: false, component: null, canvasPainted: null }]);
  assert.deepEqual({
    hostCount: summary.hostCount,
    readyCount: summary.readyCount,
    unreadyCount: summary.unreadyCount,
    genericReadyCount: summary.genericReadyCount,
    componentDrawnReadyCount: summary.componentDrawnReadyCount,
    readyMarker: summary.readyMarker,
  }, {
    hostCount: 1,
    readyCount: 1,
    unreadyCount: 0,
    genericReadyCount: 1,
    componentDrawnReadyCount: 0,
    readyMarker: 'data-glass-ready',
  });
  const record = makeReactReadinessRecord({ webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' }, {
    dpr: 1, locale: 'en-US', timeZone: 'UTC', fallbackCount: 0, canvasCount: 1,
    hosts: [{ genericReady: true, moving: false, component: null, canvasPainted: null }],
  });
  assert.equal(record.status, 'ready');
  assert.equal(record.shaderReadiness, 'data-glass-ready');
  assert.equal(record.fallback, false);
  assert.equal(record.componentDrawnReadyCount, 0);
});

test('Slide component data-glass-moving is accepted only with structural marker and painted canvas', () => {
  const host = { genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: true, paintedPixels: 8146 };
  assert.equal(componentDrawnMarkerAccepted(host), true);
  const summary = summarizeReactHosts([host]);
  assert.equal(summary.readyCount, 1);
  assert.equal(summary.componentDrawnReadyCount, 1);
  assert.equal(summary.renderedCanvasEvidenceCount, 1);
  assert.equal(summary.readyMarker, 'data-glass-moving+rendered-canvas');
  const record = makeReactReadinessRecord({ webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' }, {
    dpr: 1, locale: 'en-US', timeZone: 'UTC', fallbackCount: 0, canvasCount: 1, hosts: [host],
  });
  assert.equal(record.status, 'ready');
  assert.equal(record.fallback, false);
  assert.equal(record.shaderReadiness, 'data-glass-moving+rendered-canvas');
  assert.equal(record.readyMarker, 'data-glass-moving+rendered-canvas');
  assert.equal(record.componentDrawnReadyCount, 1);
  assert.equal(record.renderedCanvasEvidenceCount, 1);
});

test('GlassLens component data-glass-moving follows the same strict evidence rule', () => {
  const host = { genericReady: false, moving: true, component: 'glass-lens', canvasPainted: true };
  assert.equal(componentDrawnMarkerAccepted(host), true);
  const summary = summarizeReactHosts([host]);
  assert.equal(summary.status, undefined);
  assert.equal(summary.readyCount, 1);
  assert.equal(summary.readyMarker, 'data-glass-moving+rendered-canvas');
});

test('moving marker fails closed when component is unknown or canvas is blank/missing', () => {
  const cases = [
    { name: 'unknown component with painted canvas', host: { genericReady: false, moving: true, component: null, canvasPainted: true } },
    { name: 'known component with blank canvas', host: { genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: false } },
    { name: 'known component with missing canvas evidence', host: { genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: null } },
    { name: 'missing moving marker', host: { genericReady: false, moving: false, component: 'glass-slide-to-confirm', canvasPainted: true } },
  ];
  for (const { name, host } of cases) {
    assert.equal(componentDrawnMarkerAccepted(host), false, name);
    const summary = summarizeReactHosts([host]);
    assert.equal(summary.readyCount, 0, name);
    assert.equal(summary.unreadyCount, 1, name);
    const record = makeReactReadinessRecord({ webgl2: true, renderer: 'ANGLE (SwiftShader)' }, {
      dpr: 1, locale: 'en-US', timeZone: 'UTC', fallbackCount: 0, canvasCount: 1, hosts: [host],
    });
    assert.equal(record.status, 'fallback', name);
    assert.equal(record.fallback, true, name);
    assert.equal(record.readyMarker, null, name);
  }
});

test('mixed generic and component-drawn hosts report both markers', () => {
  const summary = summarizeReactHosts([
    { genericReady: true, moving: false, component: null, canvasPainted: null },
    { genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: true },
  ]);
  assert.equal(summary.readyCount, 2);
  assert.equal(summary.readyMarker, 'mixed-data-glass-ready+data-glass-moving+rendered-canvas');
});

test('waitForReactReadiness probes WebGL once and polls DOM only', async () => {
  let clock = 0;
  let webglProbes = 0;
  let domReads = 0;
  const page = {
    evaluate: async fn => {
      if (fn.name === 'probeReactWebglInPage') {
        webglProbes++;
        return { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' };
      }
      if (fn.name === 'collectReactReadinessHostsInPage') {
        domReads++;
        const ready = domReads >= 2;
        return {
          dpr: 1, locale: 'en-US', timeZone: 'UTC', fallbackCount: 0, canvasCount: 1,
          hosts: [ready
            ? { genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: true }
            : { genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: false }],
        };
      }
      throw Error('Unexpected page.evaluate in test: ' + fn.name);
    },
    waitForTimeout: async () => {},
  };
  const record = await waitForReactReadiness(page, 300, {
    now: () => clock,
    sleep: async ms => { clock += ms; },
  });
  assert.equal(webglProbes, 1);
  assert.equal(domReads, 2);
  assert.equal(record.status, 'ready');
  assert.equal(record.shaderReadiness, 'data-glass-moving+rendered-canvas');
});

test('waitForReactReadiness returns fallback after timeout without extra WebGL contexts', async () => {
  let clock = 0;
  let webglProbes = 0;
  let domReads = 0;
  const page = {
    evaluate: async fn => {
      if (fn.name === 'probeReactWebglInPage') {
        webglProbes++;
        return { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' };
      }
      if (fn.name === 'collectReactReadinessHostsInPage') {
        domReads++;
        return {
          dpr: 1, locale: 'en-US', timeZone: 'UTC', fallbackCount: 0, canvasCount: 1,
          hosts: [{ genericReady: false, moving: true, component: 'glass-slide-to-confirm', canvasPainted: false }],
        };
      }
      throw Error('Unexpected page.evaluate in test: ' + fn.name);
    },
    waitForTimeout: async () => {},
  };
  const record = await waitForReactReadiness(page, 250, {
    now: () => clock,
    sleep: async ms => { clock += ms; },
  });
  assert.equal(webglProbes, 1);
  assert.ok(domReads >= 2);
  assert.equal(record.status, 'fallback');
  assert.equal(record.fallback, true);
  assert.equal(record.rejectedMovingMarkerCount, 1);
});

test('readiness policy names both markers and fail-closed canvas evidence', () => {
  assert.match(REACT_READINESS_POLICY, /data-glass-ready/);
  assert.match(REACT_READINESS_POLICY, /data-glass-moving/);
  assert.match(REACT_READINESS_POLICY, /nonzero rendered pixels/);
  assert.match(REACT_READINESS_POLICY, /fail closed/);
  assert.match(REACT_READINESS_POLICY, /probed once per page/);
});

test('readiness capture binding hashes every captured pair and detects stale artifacts', () => {
  const dir = mkdtempSync(join(tmpdir(), 'gallery-readiness-binding-'));
  try {
    mkdirSync(join(dir, 'images'));
    writeFileSync(join(dir, 'images', 'demo-r.png'), 'react-v1');
    writeFileSync(join(dir, 'images', 'demo-f.png'), 'flutter-v1');
    const meta = {
      pin: '64e81488d06060c6e5d3a4625a25d8fcf31afc0b',
      theme: 'light',
      viewport: { width: 680, height: 520 },
      dpr: 1,
      hover: false,
      warmupMs: 2720,
      extraWarmupMs: 320,
      clockStepMs: 16,
      traceIntervalMs: 0,
      strictReadiness: true,
      readyTimeoutMs: 5000,
      sourceIndexSha256: 'a'.repeat(64),
      flutterMainSha256: 'b'.repeat(64),
      driverSha256: 'c'.repeat(64),
      readinessDriverSha256: 'd'.repeat(64),
      motionDriverSha256: 'e'.repeat(64),
      readinessPolicy: REACT_READINESS_POLICY,
    };
    const first = buildReadinessCaptureBinding({
      captured: new Set(['demo']), imagesDir: join(dir, 'images'), meta,
    });
    assert.deepEqual(Object.keys(first.artifacts), ['demo-r.png', 'demo-f.png']);
    assert.equal(first.artifacts['demo-r.png'],
      createHash('sha256').update('react-v1').digest('hex'));
    assert.equal(first.readinessDriverSha256, 'd'.repeat(64));
    assert.equal(first.artifactsSha256,
      createHash('sha256').update(canonicalJson(first.artifacts)).digest('hex'));
    const bindingBody = { ...first };
    delete bindingBody.bindingSha256;
    assert.equal(first.bindingSha256,
      createHash('sha256').update(canonicalJson(bindingBody)).digest('hex'));
    // Python equivalents: json.dumps(obj, sort_keys=True, separators=(',', ':'))
    // produces the same canonical text for these ASCII fields.
    assert.match(canonicalJson(first.artifacts), /^\{"demo-f\.png":"[0-9a-f]{64}","demo-r\.png":"[0-9a-f]{64}"\}$/);

    writeFileSync(join(dir, 'images', 'demo-r.png'), 'react-v2');
    const second = buildReadinessCaptureBinding({
      captured: new Set(['demo']), imagesDir: join(dir, 'images'), meta,
    });
    assert.notEqual(second.artifacts['demo-r.png'], first.artifacts['demo-r.png']);
    assert.notEqual(second.artifactsSha256, first.artifactsSha256);
    assert.notEqual(second.bindingSha256, first.bindingSha256);
    assert.equal(second.artifacts['demo-f.png'], first.artifacts['demo-f.png']);

    assert.throws(() => buildReadinessCaptureBinding({
      captured: new Set(['demo', 'missing']), imagesDir: join(dir, 'images'), meta,
    }), /Missing captured PNG/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('JSON serialization keeps binding stable and independent from mutated file bytes', () => {
  const meta = {
    pin: 'p', theme: 'dark', viewport: { width: 680, height: 520 }, dpr: 1, hover: false,
    warmupMs: 2400, extraWarmupMs: 0, clockStepMs: 16, traceIntervalMs: 0,
    strictReadiness: true, readyTimeoutMs: 5000, sourceIndexSha256: 'a', flutterMainSha256: 'b',
    driverSha256: 'c', readinessDriverSha256: 'd', motionDriverSha256: 'e',
    readinessPolicy: 'policy',
  };
  const dir = mkdtempSync(join(tmpdir(), 'gallery-readiness-stable-'));
  try {
    writeFileSync(join(dir, 'a-r.png'), 'r');
    writeFileSync(join(dir, 'a-f.png'), 'f');
    const a = buildReadinessCaptureBinding({ captured: new Set(['a']), imagesDir: dir, meta });
    const b = buildReadinessCaptureBinding({ captured: new Set(['a']), imagesDir: dir, meta });
    assert.equal(JSON.stringify(a), JSON.stringify(b));
    assert.match(readFileSync(join(dir, 'a-r.png'), 'utf8'), /^r$/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('exact control-canvas families attest checkbox, switch, and range-slider with audit dimensions', () => {
  const families = [
    ['checkbox', controlStructure(), 40, 57, 1097],
    ['switch', SWITCH_STRUCTURE, 120, 112, 1703],
    ['range-slider', RANGE_STRUCTURE, 380, 113, 4505],
  ];
  const canvases = families.map(([family, structure, backingWidth, backingHeight, paintedPixels]) => {
    assert.equal(controlCanvasFamilyFromStructure(structure), family);
    const canvas = controlCanvas({
      structure, backingWidth, backingHeight, paintedPixels,
      cssWidth: backingWidth, cssHeight: backingHeight,
    });
    assert.equal(controlCanvasEvidenceAccepted(canvas), true, family);
    return canvas;
  });
  const summary = summarizeControlCanvases(canvases);
  assert.deepEqual({
    total: summary.total, attestedCount: summary.attestedCount,
    unattestedCount: summary.unattestedCount, allAttested: summary.allAttested,
    familyCounts: summary.familyCounts,
  }, {
    total: 3, attestedCount: 3, unattestedCount: 0, allAttested: true,
    familyCounts: { checkbox: 1, switch: 1, 'range-slider': 1 },
  });
  const record = makeReactReadinessRecord(
    { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
    controlPageState(canvases),
  );
  assert.equal(record.status, 'ready');
  assert.equal(record.fallback, false);
  assert.equal(record.shaderReadiness, 'control-canvas+rendered-canvas');
  assert.equal(record.readyMarker, 'control-canvas+rendered-canvas');
  assert.equal(record.controlCanvasStatus, 'attested');
  assert.equal(record.controlCanvasAttestedCount, 3);
  assert.equal(record.controlCanvasUnattestedCount, 0);
  assert.deepEqual(record.controlCanvasFamilies, { checkbox: 1, switch: 1, 'range-slider': 1 });
  assert.equal(record.controlCanvasEvidence.length, 3);
  assert.deepEqual(record.controlCanvasEvidence.map(c => [c.family, c.backingWidth, c.backingHeight, c.paintedPixels, c.attested]), [
    ['checkbox', 40, 57, 1097, true],
    ['switch', 120, 112, 1703, true],
    ['range-slider', 380, 113, 4505, true],
  ]);
});

test('unrelated visible canvases remain unknown and are never attested', () => {
  const unrelated = controlCanvas({
    structure: controlStructure({ parentSlot: 'unrelated-widget' }),
    paintedPixels: 5000,
  });
  assert.equal(controlCanvasFamilyFromStructure(unrelated.structure), null);
  assert.equal(controlCanvasEvidenceAccepted(unrelated), false);
  const record = makeReactReadinessRecord(
    { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
    controlPageState([unrelated]),
  );
  assert.equal(record.status, 'canvas-without-host-marker');
  assert.equal(record.fallback, false);
  assert.equal(record.readyMarker, null);
  assert.equal(record.controlCanvasAttestedCount, 0);
  assert.equal(record.controlCanvasUnattestedCount, 1);
  assert.equal(record.controlCanvasStatus, 'unattested');
  assert.equal(record.controlCanvasRejected.unknownFamily, 1);
});

test('incorrect hierarchy, role, type, orientation, or canvas source classes fail closed', () => {
  const cases = [
    ['wrong parent tag', controlStructure({ parentTag: 'DIV' })],
    ['wrong checkbox role', controlStructure({ parentRole: 'switch' })],
    ['wrong checkbox slot', controlStructure({ parentSlot: 'switch' })],
    ['missing button type', controlStructure({ parentType: null })],
    ['missing aria-checked', controlStructure({ parentAriaChecked: false })],
    ['not aria-hidden canvas', controlStructure({ canvasAriaHidden: false })],
    ['missing pointer-events-none class', controlStructure({ canvasPointerEventsNone: false })],
    ['missing absolute class', controlStructure({ canvasAbsolute: false })],
    ['switch wrong role', controlStructure({ ...SWITCH_STRUCTURE, parentRole: 'checkbox' })],
    ['slider vertical orientation', controlStructure({ ...RANGE_STRUCTURE, parentOrientation: 'vertical' })],
    ['slider wrong role', controlStructure({ ...RANGE_STRUCTURE, sliderRole: 'tablist' })],
    ['slider missing thumb input', controlStructure({ ...RANGE_STRUCTURE, parentHasSliderThumbInput: false })],
    ['slider missing field slot', controlStructure({ ...RANGE_STRUCTURE, fieldSlot: null })],
    ['slider wrong ancestor slot', controlStructure({ ...RANGE_STRUCTURE, sliderSlot: 'other' })],
  ];
  for (const [name, structure] of cases) {
    assert.equal(controlCanvasFamilyFromStructure(structure), null, name);
    const canvas = controlCanvas({ structure, paintedPixels: 1000 });
    assert.equal(controlCanvasEvidenceAccepted(canvas), false, name);
    const record = makeReactReadinessRecord(
      { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
      controlPageState([canvas]),
    );
    assert.equal(record.status, 'canvas-without-host-marker', name);
    assert.equal(record.fallback, false, name);
    assert.equal(record.controlCanvasAttestedCount, 0, name);
    assert.equal(record.controlCanvasStatus, 'unattested', name);
    assert.equal(record.controlCanvasRejected.unknownFamily, 1, name);
  }
});

test('incorrect center, coverage, visibility, or non-finite geometry fails closed', () => {
  const cases = [
    ['off-center canvas', { centered: false }],
    ['canvas does not cover host', { coversHost: false }],
    ['hidden host', { hostVisible: false }],
    ['non-finite geometry', { geometryFinite: false }],
    ['zero backing width', { backingWidth: 0 }],
  ];
  for (const [name, overrides] of cases) {
    const canvas = controlCanvas(overrides);
    assert.equal(controlCanvasEvidenceAccepted(canvas), false, name);
    const record = makeReactReadinessRecord(
      { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
      controlPageState([canvas]),
    );
    assert.equal(record.status, 'fallback', name);
    assert.equal(record.fallback, true, name);
    assert.equal(record.readyMarker, null, name);
    assert.equal(record.controlCanvasStatus, 'geometry-invalid', name);
    assert.equal(record.controlCanvasRejected.geometryInvalid, 1, name);
  }
});

test('blank control canvas fails closed', () => {
  const blank = controlCanvas({ painted: false, paintedPixels: 0, maxAlpha: 0 });
  assert.equal(controlCanvasEvidenceAccepted(blank), false);
  const record = makeReactReadinessRecord(
    { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
    controlPageState([blank]),
  );
  assert.equal(record.status, 'fallback');
  assert.equal(record.fallback, true);
  assert.equal(record.readyMarker, null);
  assert.equal(record.controlCanvasStatus, 'blank');
  assert.equal(record.controlCanvasRejected.blank, 1);
  assert.equal(record.controlCanvasAttestedCount, 0);
});

test('unreadable control canvas fails closed', () => {
  const unreadable = controlCanvas({ readable: false, painted: false, paintedPixels: 0, maxAlpha: 0 });
  assert.equal(controlCanvasEvidenceAccepted(unreadable), false);
  const record = makeReactReadinessRecord(
    { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
    controlPageState([unreadable]),
  );
  assert.equal(record.status, 'fallback');
  assert.equal(record.fallback, true);
  assert.equal(record.readyMarker, null);
  assert.equal(record.controlCanvasStatus, 'unreadable');
  assert.equal(record.controlCanvasRejected.unreadable, 1);
});

test('missing WebGL2 fails closed even when control canvases have pixels', () => {
  const canvas = controlCanvas();
  const record = makeReactReadinessRecord(
    { webgl2: false, renderer: null },
    controlPageState([canvas]),
  );
  assert.equal(record.webgl2, false);
  assert.equal(record.status, 'fallback');
  assert.equal(record.fallback, true);
  assert.equal(record.readyMarker, null);
  assert.equal(record.controlCanvasStatus, 'webgl2-unavailable');
  assert.equal(record.controlCanvasAttestedCount, 1);
});

test('partial family coverage fails closed when any visible canvas is blank or unknown', () => {
  const painted = controlCanvas();
  const blank = controlCanvas({ painted: false, paintedPixels: 0, maxAlpha: 0 });
  const partialBlank = makeReactReadinessRecord(
    { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
    controlPageState([painted, blank]),
  );
  assert.equal(partialBlank.status, 'fallback');
  assert.equal(partialBlank.fallback, true);
  assert.equal(partialBlank.controlCanvasCount, 2);
  assert.equal(partialBlank.controlCanvasAttestedCount, 1);
  assert.equal(partialBlank.controlCanvasUnattestedCount, 1);
  assert.equal(partialBlank.controlCanvasStatus, 'blank');
  assert.deepEqual(partialBlank.controlCanvasFamilies, { checkbox: 2, switch: 0, 'range-slider': 0 });

  const unknown = controlCanvas({ structure: controlStructure({ parentSlot: 'unrelated' }) });
  const partialUnknown = makeReactReadinessRecord(
    { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' },
    controlPageState([painted, unknown]),
  );
  assert.equal(partialUnknown.status, 'fallback');
  assert.equal(partialUnknown.fallback, true);
  assert.equal(partialUnknown.controlCanvasAttestedCount, 1);
  assert.equal(partialUnknown.controlCanvasUnattestedCount, 1);
  assert.equal(partialUnknown.controlCanvasStatus, 'unattested');
  assert.equal(partialUnknown.controlCanvasRejected.unknownFamily, 1);
});

test('runtime context loss leaving control canvases blank fails closed without repeated WebGL probes', async () => {
  let clock = 0;
  let webglProbes = 0;
  let domReads = 0;
  const lost = controlCanvas({ painted: false, paintedPixels: 0, maxAlpha: 0 });
  const page = {
    evaluate: async fn => {
      if (fn.name === 'probeReactWebglInPage') {
        webglProbes++;
        return { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' };
      }
      if (fn.name === 'collectReactReadinessHostsInPage') {
        domReads++;
        return controlPageState([lost]);
      }
      throw Error('Unexpected page.evaluate in test: ' + fn.name);
    },
    waitForTimeout: async () => {},
  };
  const record = await waitForReactReadiness(page, 250, {
    now: () => clock,
    sleep: async ms => { clock += ms; },
  });
  assert.equal(webglProbes, 1);
  assert.ok(domReads >= 2);
  assert.equal(record.status, 'fallback');
  assert.equal(record.fallback, true);
  assert.equal(record.controlCanvasStatus, 'blank');
});

test('control readiness polls DOM only and never creates a WebGL context per poll', async () => {
  let clock = 0;
  let webglProbes = 0;
  let domReads = 0;
  const page = {
    evaluate: async fn => {
      if (fn.name === 'probeReactWebglInPage') {
        webglProbes++;
        return { webgl2: true, renderer: 'ANGLE (Google, SwiftShader)' };
      }
      if (fn.name === 'collectReactReadinessHostsInPage') {
        domReads++;
        const painted = domReads >= 20;
        return controlPageState([painted
          ? controlCanvas()
          : controlCanvas({ painted: false, paintedPixels: 0, maxAlpha: 0 })]);
      }
      throw Error('Unexpected page.evaluate in test: ' + fn.name);
    },
    waitForTimeout: async () => {},
  };
  const record = await waitForReactReadiness(page, 5000, {
    now: () => clock,
    sleep: async ms => { clock += ms; },
  });
  assert.equal(webglProbes, 1);
  assert.equal(domReads, 20);
  assert.equal(record.status, 'ready');
  assert.equal(record.controlCanvasStatus, 'attested');
});
