// Synthetic explicit-texture benchmark: appended to the exact reference
// driver's initialization, backdrop and uniform mapping by run_original.mjs.
const fixture = input.fixture;
const w = 320 * fixture.dpr, h = 224 * fixture.dpr;
target.width = w; target.height = h;
gl.viewport(0, 0, w, h);
const source = backdrop(w, h, fixture.dpr, fixture.phase);
const freshSource = canvas(w, h), freshCtx = freshSource.getContext('2d');
const composite = canvas(w, h), ctx = composite.getContext('2d');
document.body.append(composite);
composite.style.width = '320px';
composite.style.height = '224px';
const blank = canvas(1, 1);
const original = fixture.layers[0];
const retained = input.freshness === 'retained';
const idle = input.motion === 'static';
const work = {renderCalls:0, sourceCanvasDraws:0, webglDraws:0,
  compositeDraws:0, artifactCaptures:0, requestedRaf:0};
const queryExt = input.queries ? gl.getExtension('EXT_disjoint_timer_query_webgl2') : null;
const debug = gl.getExtension('WEBGL_debug_renderer_info');
const renderer = debug ? gl.getParameter(debug.UNMASKED_RENDERER_WEBGL) : null;
if (input.hardware && (!renderer || /swiftshader|software|llvmpipe|warp|basic render/i.test(renderer))) {
  throw Error('Hardware renderer not verified: ' + renderer);
}
if (input.queries && !queryExt) throw Error('Requested GPU timer extension unavailable');
const pending = [];
const gpuSamples = [];
let invalidQueries = 0, skippedQueries = 0;
function pollQueries() {
  if (!queryExt) return;
  if (gl.getParameter(queryExt.GPU_DISJOINT_EXT)) {
    invalidQueries += pending.length + gpuSamples.length;
    for (const p of pending) gl.deleteQuery(p.query);
    pending.length = 0;
    gpuSamples.length = 0;
    return;
  }
  for (let i = pending.length - 1; i >= 0; i--) {
    const p = pending[i];
    if (!gl.getQueryParameter(p.query, gl.QUERY_RESULT_AVAILABLE)) continue;
    const ns = gl.getQueryParameter(p.query, gl.QUERY_RESULT);
    gl.deleteQuery(p.query);
    pending.splice(i, 1);
    gpuSamples.push({phase:p.phase, elapsedNs:ns});
  }
}
function stage(phase) {
  if (retained) return source;
  // Horizontal scroll of the identical integer-valued opaque source, with
  // wrap. Capture is a real 2D canvas update, not a DOM snapshot.
  const shift = ((phase * 2) % 320) * fixture.dpr;
  freshCtx.drawImage(source, -shift, 0);
  freshCtx.drawImage(source, w - shift, 0);
  work.sourceCanvasDraws += 2;
  return freshSource;
}
function render(phase, timed, preflight = false) {
  work.renderCalls++;
  const start = performance.now();
  const current = stage(phase);
  const sourceEnd = performance.now();
  const layer = {...original, center: [
    original.center[0] + (preflight ? 0 : 16 * Math.sin(phase * Math.PI / 60)),
    original.center[1],
  ]};
  const params = valuesFor(layer, fixture.dpr, w, h);
  let query = null;
  if (timed && queryExt) {
    pollQueries();
    if (pending.length < 32) {
      query = gl.createQuery();
      gl.beginQuery(queryExt.TIME_ELAPSED_EXT, query);
    } else skippedQueries++;
  }
  const begin = performance.now();
  if (!retained) bindTexture(0, current, true);
  upload(params);
  gl.clearColor(0, 0, 0, 0);
  gl.clear(gl.COLOR_BUFFER_BIT);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
  work.webglDraws++;
  if (query) {
    gl.endQuery(queryExt.TIME_ELAPSED_EXT);
    pending.push({query, phase});
  }
  const drawEnd = performance.now();
  ctx.drawImage(current, 0, 0);
  ctx.drawImage(target, 0, 0);
  work.compositeDraws += 2;
  const end = performance.now();
  return {phase, sourceStageMs:sourceEnd-start, webglSubmitMs:drawEnd-begin,
    compositionSubmitMs:end-drawEnd, cycleSubmitMs:end-start};
}
// Retain only immutable source/blank textures for retained workload.
// Preserve reference sampler and exact production shader; no fabricated blur.
bindTexture(0, source, true);
bindTexture(1, blank, false);
bindTexture(2, blank, false);
bindTexture(3, blank, false);
render(0, false, true);
if (gl.getError() !== gl.NO_ERROR) throw Error('Initial WebGL error');
const capture = c => {work.artifactCaptures++; return c.toDataURL('image/png');};
const preflight = {source:capture(source),
  composite:capture(composite), layer:capture(target)};
const setupThroughPreflightMs = performance.now() - input.startedMs;
const nextFrame = () => new Promise(resolve => {
  work.requestedRaf++;
  requestAnimationFrame(resolve);
});
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
async function waitIdle(start, duration) {
  while (performance.now() - start < duration) {
    await delay(Math.ceil(duration - (performance.now() - start)));
  }
}
const snapshot = () => ({...work});
const delta = (a,b) => Object.fromEntries(Object.keys(a).map(k=>[k,b[k]-a[k]]));
const preflightWork = snapshot();
let phase = 0;
const warmStart = performance.now();
if (idle) {
  await waitIdle(warmStart,input.warmupMs);
} else {
  while (performance.now() - warmStart < input.warmupMs) {
    await nextFrame();
    render(phase++, false);
  }
}
const warmupElapsedMs = performance.now() - warmStart;
const warmupDeltas = delta(preflightWork,snapshot());
phase = 0;
const samples = [];
const measureBefore = snapshot();
// Host RSS observation marker, outside the measured interval. No animation
// callback is requested just to observe an idle page.
if (idle) document.documentElement.dataset.liquidTrialWindow = 'measurement';
const startTime = performance.now();
let prev = null;
if (idle) {
  await waitIdle(startTime,input.measurementMs);
} else {
  while (performance.now() - startTime < input.measurementMs) {
    const ts = await nextFrame();
    const row = render(phase++, true);
    row.rafTimestampMs = ts;
    row.rafIntervalMs = prev == null ? null : ts - prev;
    prev = ts;
    samples.push(row);
  }
}
const elapsedMs = performance.now() - startTime;
const measurementDeltas = delta(measureBefore,snapshot());
if (idle) document.documentElement.dataset.liquidTrialWindow = 'ended';
// Bounded drain; unresolved queries are explicitly not measurements.
const drainStart = performance.now();
while (pending.length && performance.now() - drainStart < 2000) {
  await nextFrame();
  pollQueries();
}
pollQueries();
const unresolvedQueries = pending.length;
for (const p of pending) gl.deleteQuery(p.query);
if (gl.isContextLost() || gl.getError() !== gl.NO_ERROR) throw Error('WebGL context/error after trial');
emit({status:'completed', fixture:fixture.id, dpr:fixture.dpr, width:w, height:h,
  freshness:input.freshness, motion:input.motion, setupThroughPreflightMs, elapsedMs, warmupMs:input.warmupMs,
  measurementMs:input.measurementMs, samples, gpuSamples, invalidQueries,
  unresolvedQueries, skippedQueries, preflight,
  ...(idle ? {staticIdle:{phase:0, preflightWork, warmupElapsedMs,
    measurementElapsedMs:elapsedMs, warmupDeltas, measurementDeltas,
    zeroWorkPassed:Object.values(warmupDeltas).every(v=>v===0) &&
      Object.values(measurementDeltas).every(v=>v===0),
    rafCallbackRows:[], note:'No rAF callbacks requested during static idle. Empty samples are valid; no implied presentation/GPU timings.'}} : {}),
  environment:{userAgent:navigator.userAgent, renderer,
    version:gl.getParameter(gl.VERSION), actualDevicePixelRatio:devicePixelRatio,
    contextAttributes:gl.getContextAttributes(), timerQueryEnabled:!!queryExt},
  scope:'Synthetic shader + explicit canvas composition; no DOM capture, full engine scheduling, presentation FPS or Flutter-equivalent hardware timing claim.'});
