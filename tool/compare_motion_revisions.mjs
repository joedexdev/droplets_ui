// Compare two captures against the same React frames. Keep drift between
// independent reference runs visible instead of crediting it to Flutter.
import {createHash} from 'node:crypto';
import {readFileSync, writeFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {join} from 'node:path';
import {isDeepStrictEqual} from 'node:util';
import {compareMotion} from './gallery_motion.mjs';

const {PNG} = createRequire(import.meta.url)('pngjs');
const [before, after, output] = process.argv.slice(2);
if (!output) throw Error('Expected two theme-motion directories and a new report path');
const json = (dir, file) => JSON.parse(readFileSync(join(dir, file + '.json')));
const [a, b] = [before, after].map(dir => json(dir, 'capture'));
const report = {};
for (const key of ['pin', 'theme', 'viewport', 'warmupMs', 'clockStepMs',
  'traceIntervalMs', 'traceEndMs', 'densePhaseOnsetMs', 'driverSha256', 'motionDriverSha256']) {
  if (a[key] == null || !isDeepStrictEqual(a[key], b[key])) throw Error('Mismatched ' + key);
  report[key] = a[key];
}
report.flutter = [a.flutterMainSha256, b.flutterMainSha256];
report.react = [a.sourceIndexSha256, b.sourceIndexSha256];
const demos = dir => json(dir, 'motion').map(d => d.name).sort();
const names = demos(before);
if (!names.length || !isDeepStrictEqual(names, demos(after))) throw Error('Mismatched demos');
report.demos = [];
for (const name of names) {
  const timeline = json(before, name + '-r');
  const ids = frames => frames.map(({id, time, phase}) => [id, time, phase]);
  const reference = createHash('sha256');
  const image = (dir, id, key) => {
    const png = PNG.sync.read(readFileSync(join(dir, id + '-' + key + '.png')));
    if (png.width !== a.viewport.width || png.height !== a.viewport.height) {
      throw Error('Unexpected viewport at ' + id);
    }
    return png;
  };
  const metrics = [];
  for (const dir of [before, after]) {
    const flutter = json(dir, name + '-f');
    if (!isDeepStrictEqual(ids(timeline), ids(json(dir, name + '-r')))) {
      throw Error('Mismatched reference timeline for ' + name);
    }
    let pixels = 0, drift = 0, delta = 0, changedReferenceFrames = 0;
    let current;
    const result = compareMotion(timeline, flutter, (id, key) => {
      if (key === 'r') {
        current = image(before, id, key);
        if (dir === before) reference.update(current.data);
        return current;
      }
      const candidate = image(dir, id, key);
      const repeated = dir === before ? current : image(dir, id, 'r');
      let frameDrift = 0;
      for (let i = 0; i < current.data.length; i++) {
        if (i % 4 === 3) continue;
        delta += Math.abs(candidate.data[i] - current.data[i]);
        frameDrift += Math.abs(repeated.data[i] - current.data[i]);
      }
      if (frameDrift) changedReferenceFrames++;
      drift += frameDrift;
      pixels += current.width * current.height;
      return candidate;
    });
    metrics.push({...result, meanRgbError: delta / (pixels * 3),
      repeatedReferenceError: drift / (pixels * 3), changedReferenceFrames});
  }
  const summary = {name, referencePixelsSha256: reference.digest('hex'),
    before: metrics[0], after: metrics[1]};
  report.demos.push(summary);
  console.log(name);
  console.table(metrics.map(({timingMs, motionError, meanRgbError,
    repeatedReferenceError, changedReferenceFrames}) =>
    ({timingMs, motionError, meanRgbError, repeatedReferenceError, changedReferenceFrames})));
}
writeFileSync(output, JSON.stringify(report, null, 2) + '\n', {flag: 'wx'});
