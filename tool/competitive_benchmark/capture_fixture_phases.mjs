// Untimed reference capture for the exact phases in competitive_fixture_benchmark.dart.
import { createHash } from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const args = process.argv.slice(2);
const allowed = new Set(['--fixture','--freshness','--out','--browser','--check']);
const opts = new Map();
for (let i=0;i<args.length;i++) {
  const key=args[i];
  if (!allowed.has(key)||opts.has(key)) throw Error('Unknown or repeated option '+key);
  if (key==='--check') opts.set(key,true);
  else {
    const value=args[++i];
    if (!value||value.startsWith('--')) throw Error('Missing value '+key);
    opts.set(key,value);
  }
}
const id=opts.get('--fixture')??'edge-isolated-1x';
const freshness=opts.get('--freshness')??'retained';
const phases=[0,17,30,90];
const supported=['edge-isolated-1x','edge-isolated-2x','edge-default-1x','edge-default-2x','edge-frost-tint','frost-isolated-1x','radial-card','bezel-spectral'];
if (!supported.includes(id)||!['retained','scroll'].includes(freshness)) throw Error('Unsupported fixture/freshness');
const sha=data=>createHash('sha256').update(data).digest('hex');
const pin='54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const path='src/components/liquid-glass/engine.ts';
const source=execFileSync('git',['-C',join(root,'.research/original'),'show',pin+':'+path],{
  encoding:'utf8',env:{...process.env,GIT_NO_LAZY_FETCH:'1',GIT_TERMINAL_PROMPT:'0'},timeout:10000});
const extract=name=>{
  const match=source.match(new RegExp('const '+name+' = `([\\s\\S]*?)`'));
  if (!match) throw Error('Missing pinned shader '+name);
  return match[1];
};
const vertex=extract('VERTEX'),fragment=extract('FRAGMENT');
const fixtureText=readFileSync(join(root,'tool/reference_capture/fixtures.json'),'utf8');
const original=JSON.parse(fixtureText).find(f=>f.id===id);
if (!original||original.phase!==0||original.layers.length!==1||original.layers[0].around) throw Error('Fixture no longer supported');
const driver=readFileSync(join(root,'tool/reference_capture/driver.js'),'utf8');
const retained=JSON.parse(readFileSync(join(root,'reference/captures/manifest.json'),'utf8'));
for (const [key,value] of Object.entries({commit:pin,sourceSha256:sha(source),vertexSha256:sha(vertex),fragmentSha256:sha(fragment)})) {
  if (retained.upstream[key]!==value) throw Error('Retained pin mismatch '+key);
}
if (retained.driverSha256!==sha(driver)||retained.fixtureFileSha256!==sha(fixtureText)) {
  throw Error('Reference driver/fixture source no longer matches retained manifest');
}
const fixtures=phases.map(phase=>({
  ...original,id:'phase-'+phase,
  // backdrop's integer logical x+phase is equivalent to the original
  // trial's wrapped drawImage(source,-shift) for integer logical shifts.
  phase:freshness==='scroll'?(phase*2)%320:0,
  layers:[{...original.layers[0],center:[
    original.layers[0].center[0]+16*Math.sin(phase*Math.PI/60),
    original.layers[0].center[1],
  ]}],
}));
const payload={vertex,fragment,fixtures};
new Function('input',driver);
if(opts.has('--check')){
  console.log(JSON.stringify({status:'source-check-only',id,freshness,phases,fixtures,fragmentSha256:sha(fragment)},null,2));
  process.exit(0);
}
const out=resolve(opts.get('--out')??'moving-reference-'+Date.now());
if(existsSync(out))throw Error('Use new output directory');
const browser=opts.get('--browser')??process.env.CHROME_PATH??[
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome','/usr/bin/chromium',
].find(existsSync);
if(!browser||!existsSync(browser))throw Error('Provide existing Chrome executable');
mkdirSync(out,{recursive:true});
const work=mkdtempSync(join(tmpdir(),'liquid-moving-preflight-'));
const manifest={status:'failed',fixture:id,freshness,phases,upstream:retained.upstream,
  driverSha256:sha(driver),fixtureFileSha256:sha(fixtureText),
  launcherSha256:sha(readFileSync(fileURLToPath(import.meta.url))),
  scope:'Untimed software reference capture, exact pinned driver; no hardware timing claim'};
try{
  const html=join(work,'capture.html');
  writeFileSync(html,'<!doctype html><meta charset="utf-8"><pre id="result"></pre><script>const input='+
    JSON.stringify(payload).replaceAll('<','\\u003c')+';\n'+driver+'\n</script>');
  const child=spawnSync(browser,['--headless','--use-angle=swiftshader','--enable-unsafe-swiftshader',
    '--no-first-run','--no-default-browser-check','--disable-background-networking','--force-color-profile=srgb',
    '--user-data-dir='+join(work,'profile'),'--dump-dom',pathToFileURL(html).href],{
    encoding:'utf8',maxBuffer:64*1024*1024,timeout:120000,windowsHide:true});
  writeFileSync(join(out,'chrome.log'),child.stderr??'');
  if(child.error||child.status!==0)throw Error('Capture failed '+(child.error??child.status));
  const match=child.stdout.match(/<pre id="result">([A-Za-z0-9+/=]+)<\/pre>/);
  if(!match)throw Error('Missing capture result');
  const result=JSON.parse(Buffer.from(match[1],'base64').toString('utf8'));
  if(result.error)throw Error(result.error);
  if(!Array.isArray(result.captures)||result.captures.length!==phases.length)throw Error('Incomplete capture');
  manifest.environment=result.environment;
  manifest.captures=[];
  for(let i=0;i<phases.length;i++){
    const capture=result.captures[i],expected=fixtures[i],phase=phases[i];
    if(capture.id!==expected.id||capture.phase!==expected.phase||
       capture.width!==320*original.dpr||capture.height!==224*original.dpr)throw Error('Wrong capture identity');
    for(const kind of ['source','composite','layer']){
      const png=Buffer.from(capture[kind].split(',')[1],'base64');
      if(png.subarray(0,8).toString('hex')!=='89504e470d0a1a0a')throw Error('Invalid PNG');
      const file='phase-'+phase+'-'+kind+'.png';
      writeFileSync(join(out,file),png);
      capture[kind]={file,sha256:sha(png),bytes:png.length};
    }
    manifest.captures.push({...capture,motionPhase:phase,sourceShiftLogical:expected.phase});
  }
  manifest.status='completed';
}catch(error){
  manifest.error=String(error.stack??error);
}finally{
  try{rmSync(work,{recursive:true,force:true,maxRetries:3,retryDelay:100});}
  catch(error){manifest.status='failed';manifest.cleanupError=String(error);manifest.retainedTemp=work;}
  writeFileSync(join(out,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
  console.log(manifest.status+': '+join(out,'manifest.json'));
  if(manifest.status!=='completed')process.exitCode=1;
}

