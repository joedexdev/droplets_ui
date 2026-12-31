// Validate the renderer and the Dart entry independently. Both JS CanvasKit
// and dart2wasm load a .wasm engine module.
export function assertHardwareRenderer(name) {
  if (typeof name !== 'string' || !name.trim() ||
      /disabled|unavailable|unknown|swiftshader|software|\bwarp\b|basic render|llvmpipe|softpipe/i.test(name)) {
    throw new Error('Hardware mode requires a non-software renderer: ' + name);
  }
}

export function verifyFlutterRuntime({ viewport, requests, hardware, pageRenderer, requireWasm }) {
  if (hardware) assertHardwareRenderer(pageRenderer);
  const paths = new Set(requests
    .filter(r => r.viewport === viewport && r.status === 200)
    .map(r => new URL(r.url).pathname));
  const js = paths.has('/main.dart.js');
  const wasm = paths.has('/main.dart.wasm');
  const skwasm = [...paths].some(p => /\/skwasm(?:_heavy)?\.wasm$/.test(p));
  if (requireWasm && (!wasm || !skwasm || js)) {
    throw new Error('Expected dart2wasm and Skwasm without JS fallback on ' + viewport);
  }
  return { js, wasm, skwasm, pageRenderer };
}
