// Compare release captures against identical pinned React pixels.
import {createRequire} from 'node:module';
import {readFileSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {stageError} from './stage_error.mjs';
import {isDeepStrictEqual} from 'node:util';

const {PNG} = createRequire(import.meta.url)('pngjs');
const [before, after, output, ...ids] = process.argv.slice(2);
if (!ids.length) throw Error('Expected before/after capture directories, output JSON and demo IDs');
const [a,b] = [before,after].map(dir => JSON.parse(readFileSync(join(dir,'capture.json'))));
for (const key of ['pin','theme','viewport','clockStepMs','warmupMs','sourceIndexSha256']) {
  if (!a[key] || !isDeepStrictEqual(a[key],b[key])) throw Error('Different ' + key);
}
const dpr = a.dpr ?? 1;
if (dpr !== (b.dpr ?? 1) || !!a.hover !== !!b.hover) throw Error('Different capture settings');
const result = {pin:a.pin, theme:a.theme, viewport:a.viewport, dpr,
  flutter:[a.flutterMainSha256,b.flutterMainSha256], demos:{}};
const sha = data => createHash('sha256').update(data).digest('hex');
for (const id of ids) {
  const read = (dir,key) => {
    const png = PNG.sync.read(readFileSync(join(dir,id+'-'+key+'.png')));
    if (png.width !== a.viewport.width*dpr || png.height !== a.viewport.height*dpr) {
      throw Error('Wrong dimensions for ' + id);
    }
    return png;
  };
  const ref = read(before,'r');
  if (!ref.data.equals(read(after,'r').data)) throw Error('Reference drift for ' + id);
  const score = dir => {
    const frame = read(dir,'f');
    return {...stageError(ref, frame, dpr), sha256:sha(frame.data)};
  };
  const row = result.demos[id] = {reference:sha(ref.data),before:score(before),after:score(after)};
  console.log(id, row.before.mean.toFixed(4), row.after.mean.toFixed(4),
    'peak', row.before.worst.toFixed(2), row.after.worst.toFixed(2));
}
writeFileSync(output, JSON.stringify(result,null,2)+'\n',{flag:'wx'});
