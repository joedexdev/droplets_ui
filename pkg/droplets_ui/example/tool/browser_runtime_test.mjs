import assert from 'node:assert/strict';
import test from 'node:test';
import { assertHardwareRenderer, verifyFlutterRuntime } from './browser_runtime.mjs';

test('empty, disabled, and CPU renderers fail the hardware gate', () => {
  for (const value of [null, '', ' ', 'Disabled', 'SwiftShader', 'ANGLE (WARP)', 'Mesa llvmpipe']) {
    assert.throws(() => assertHardwareRenderer(value), /non-software/);
  }
  assertHardwareRenderer('ANGLE (Apple, ANGLE Metal Renderer: Apple M5)');
});

test('Wasm evidence needs app and engine responses in the active viewport', () => {
  const app = {url: 'https://example.org/main.dart.wasm?v=2', status: 200, viewport: 'mobile'};
  const sk = {...app, url: 'https://example.org/canvaskit/skwasm.wasm'};
  const js = {...app, url: 'https://example.org/main.dart.js'};
  const verify = requests => verifyFlutterRuntime({viewport:'mobile', requests, requireWasm:true});
  assert.equal(verify([app, sk]).wasm, true);
  for (const inputs of [[sk], [app], [app, sk, js], [sk, {...app, status:404}],
    [sk, {...app, viewport:'desktop'}], [js, {...sk, url:'https://example.org/canvaskit.wasm'}]]) {
    assert.throws(() => verify(inputs), /without JS fallback/);
  }
  assert.throws(() => verifyFlutterRuntime({viewport:'mobile', requests:[app, sk],
    hardware:true, pageRenderer:'Disabled'}), /non-software/);
});
