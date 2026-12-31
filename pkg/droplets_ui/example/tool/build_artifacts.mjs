// Hash the built web artifacts that a release smoke report binds to.
// Kept dependency-free so it can be unit-tested without launching Chrome.
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

export const RELEASE_BUILD_ARTIFACTS = Object.freeze([
  'index.html',
  'assets/FontManifest.json',
  'main.dart.js',
  'main.dart.wasm',
  'main.dart.mjs',
  'flutter_bootstrap.js',
  'shiki_tokenize_worker.js',
]);

/**
 * Return SHA-256 digests for the release artifacts present in `buildDir`.
 *
 * A release build must contain every artifact in RELEASE_BUILD_ARTIFACTS:
 * otherwise the deployment gate could accept a build whose Wasm or syntax
 * worker was missing or mutated. Non-release callers can pass
 * `requireAll: false` to hash only the files that exist.
 */
export function hashBuildArtifacts(buildDir, { requireAll = true } = {}) {
  const hashes = {};
  const missing = [];
  for (const name of RELEASE_BUILD_ARTIFACTS) {
    const path = join(buildDir, name);
    if (existsSync(path) && statSync(path).isFile()) {
      const bytes = readFileSync(path);
      hashes[name] = createHash('sha256').update(bytes).digest('hex');
    } else {
      missing.push(name);
    }
  }
  if (requireAll && missing.length) {
    throw new Error(
      'Release build is missing required artifacts: ' + missing.join(', '),
    );
  }
  return { hashes, missing };
}
