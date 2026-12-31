import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync, unlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';

import {
  RELEASE_BUILD_ARTIFACTS,
  hashBuildArtifacts,
} from './build_artifacts.mjs';

function fixture() {
  const dir = mkdtempSync(join(tmpdir(), 'build-artifacts-'));
  mkdirSync(join(dir, 'assets'));
  for (const [index, name] of RELEASE_BUILD_ARTIFACTS.entries()) {
    writeFileSync(join(dir, name), `artifact-${index}:${name}\n`);
  }
  return dir;
}

test('release build hashes all startup artifacts with exact SHA-256 bytes', () => {
  const dir = fixture();
  try {
    const { hashes, missing } = hashBuildArtifacts(dir);
    assert.deepEqual(missing, []);
    assert.deepEqual(Object.keys(hashes).sort(), [...RELEASE_BUILD_ARTIFACTS].sort());
    for (const [index, name] of RELEASE_BUILD_ARTIFACTS.entries()) {
      const expected = createHash('sha256')
        .update(`artifact-${index}:${name}\n`)
        .digest('hex');
      assert.equal(hashes[name], expected, name);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('release hash map changes when any required artifact is mutated', () => {
  const dir = fixture();
  try {
    const before = hashBuildArtifacts(dir).hashes;
    for (const name of RELEASE_BUILD_ARTIFACTS) {
      const original = `artifact:${name}\n`;
      writeFileSync(join(dir, name), original);
      const initial = hashBuildArtifacts(dir).hashes[name];
      writeFileSync(join(dir, name), original + 'mutated');
      const mutated = hashBuildArtifacts(dir).hashes[name];
      assert.notEqual(initial, mutated, `${name} mutation must change its digest`);
      writeFileSync(join(dir, name), original);
      assert.equal(hashBuildArtifacts(dir).hashes[name], initial, name);
    }
    assert.deepEqual(hashBuildArtifacts(dir).hashes, hashBuildArtifacts(dir).hashes);
    assert.equal(Object.keys(before).length, RELEASE_BUILD_ARTIFACTS.length);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('release build fails closed when any required artifact is missing', () => {
  for (const name of RELEASE_BUILD_ARTIFACTS) {
    const dir = fixture();
    try {
      unlinkSync(join(dir, name));
      assert.throws(
        () => hashBuildArtifacts(dir),
        new RegExp(`missing required artifacts:.*${name.replaceAll('.', '\\.')}`),
      );
      const partial = hashBuildArtifacts(dir, { requireAll: false });
      assert.ok(partial.missing.includes(name));
      assert.equal(partial.hashes[name], undefined);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});
