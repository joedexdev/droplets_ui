// Structural validation for Flutter's compiled web shader assets.
//
// Flutter compiles .frag source into a JSON asset (for example
// {"format_version":2,"sksl":{"entrypoint":"...","shader":"...","stage":1,"uniforms":[]}}).
// Checking that structure proves only that a non-empty compiler artifact was
// packaged; it does NOT prove semantic equivalence to the GLSL source bytes.
import { createHash } from 'node:crypto';

const CODE_KEYS = ['shader', 'code', 'glsl', 'metal', 'spirv', 'haderCode'];

export function validateCompiledShaderAsset(bytes) {
  if (!bytes || bytes.length === 0) {
    throw new Error('Compiled shader asset is empty');
  }
  let asset;
  try {
    const text = bytes.toString('utf8').replace(/^\uFEFF/, '').trim();
    if (!text) throw new Error('whitespace only');
    asset = JSON.parse(text);
  } catch (error) {
    throw new Error('Compiled shader asset is not valid JSON: ' + error.message);
  }
  if (!asset || typeof asset !== 'object' || Array.isArray(asset)) {
    throw new Error('Compiled shader asset must be a JSON object');
  }
  const formatVersion = asset.format_version;
  if (!Number.isInteger(formatVersion) || formatVersion < 1) {
    throw new Error('Compiled shader asset has missing or invalid format_version');
  }
  const backendEntries = Object.entries(asset).filter(
    ([key, value]) =>
      key !== 'format_version' && value && typeof value === 'object' && !Array.isArray(value),
  );
  if (!backendEntries.length) {
    throw new Error('Compiled shader asset has no backend shader code');
  }
  for (const [backend, value] of backendEntries) {
    const code = CODE_KEYS.map(key => value[key]).find(
      candidate => typeof candidate === 'string' && candidate.length > 0,
    );
    if (!code) {
      throw new Error(
        `Compiled shader backend "${backend}" has missing or empty shader code`,
      );
    }
  }
  return {
    sha256: createHash('sha256').update(bytes).digest('hex'),
    bytes: bytes.length,
    formatVersion,
    backends: backendEntries.map(([backend]) => backend).sort(),
  };
}
