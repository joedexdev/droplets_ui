// Measure the untouched paired PNGs of a single pinned gallery build. A small
// number is not acceptance; the indexed source-size crops still need review.
import {createRequire} from 'node:module';
import {createHash} from 'node:crypto';
import {readFileSync, readdirSync, writeFileSync, existsSync} from 'node:fs';
import {join} from 'node:path';
import {stageError} from '../stage_error.mjs';
const {PNG} = createRequire(import.meta.url)('pngjs');
const [root, output, ...filter] = process.argv.slice(2);
if (!root || !output) throw Error('Usage: measure_catalog_stages.mjs CAPTURE_DIR REPORT.json [PROFILE ...]');
const names=JSON.parse(readFileSync(join(root,'names.json'))).sort((a,b)=>b.length-a.length);
const pin='54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const layouts={light:680,dark:680,'light-393-1x':393,'dark-393-1x':393};
const missing=[], pairs=[], profiles={}; let build=null;
for (const profile of (filter.length ? filter : Object.keys(layouts))) {
  if (!Object.hasOwn(layouts, profile)) throw Error('Unknown profile: '+profile);
  const dir=join(root,profile), file=join(dir,'capture.json');
  if (!existsSync(file)) {missing.push(...names.map(id=>profile+'/'+id)); continue;}
  const m=JSON.parse(readFileSync(file));
  if (m.pin!==pin || m.viewport.width!==layouts[profile] || m.viewport.height!==520 || m.dpr!==1 ||
      m.theme!==profile.split('-')[0] || build && m.flutterMainSha256!==build) throw Error('Profile mismatch: '+profile);
  build=m.flutterMainSha256;
  profiles[profile]={viewport:m.viewport,sourceIndexSha256:m.sourceIndexSha256,driverSha256:m.driverSha256,motionDriverSha256:m.motionDriverSha256};
  const ids=new Set(names);
  for (const f of readdirSync(dir)) if(f.endsWith('-r.png')||f.endsWith('-f.png')) ids.add(f.slice(0,-6));
  for (const stem of [...ids].sort()) {
    const id=names.find(n=>stem===n || stem.startsWith(n+'-'));
    if (!id) throw Error('Unattributable source state: '+stem);
    const files=['r','f'].map(k=>join(dir,stem+'-'+k+'.png'));
    if (!files.every(existsSync)) {missing.push(profile+'/'+stem);continue;}
    const png=files.map(f=>PNG.sync.read(readFileSync(f)));
    if (png.some(p=>p.width!==m.viewport.width || p.height!==m.viewport.height)) throw Error('PNG dimensions: '+stem);
    const {mean,worst,worstAt}=stageError(png[0],png[1]);
    const [referenceRgbaSha256,flutterRgbaSha256]=png.map(p=>createHash('sha256').update(p.data).digest('hex'));
    pairs.push({id,profile,phase:stem.slice(id.length+1)||'rest',stem,meanRgb:+mean.toFixed(3),worstTileRgb:+worst.toFixed(3),worstTileXY:worstAt,referenceRgbaSha256,flutterRgbaSha256});
  }
}
writeFileSync(output,JSON.stringify({pin,flutterMainSha256:build,metric:'Absolute RGB-channel error 0–255 at identical viewport coordinates. Full-stage mean is diluted by empty background. Worst 16x16 tile exposes localized artifacts. Different motion clocks/renderers can move features between frames; numbers are diagnostic, not pass/fail.',profiles,missing,pairs},null,2)+'\n');
console.log('Captured pairs:',pairs.length,'missing/incomplete:',missing.length);
console.table(pairs.filter(p=>p.phase==='rest').sort((a,b)=>b.meanRgb-a.meanRgb).slice(0,8).map(({id,profile,meanRgb,worstTileRgb})=>({id,profile,meanRgb,worstTileRgb})));
