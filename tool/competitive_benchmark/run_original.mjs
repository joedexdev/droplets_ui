import { createHash } from 'node:crypto';
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
const args = process.argv.slice(2);
const opt = (key, fallback) => {
  const i = args.indexOf(key);
  return i < 0 ? fallback : args[i + 1];
};
const hardware = args.includes('--hardware');
const software = args.includes('--software');
if (hardware === software) throw Error('Choose exactly one of --hardware or --software');
const fixtureId = opt('--fixture', 'edge-isolated-1x');
const freshness = opt('--freshness', 'retained');
const motion = opt('--motion', 'animated');
const seconds = Number(opt('--seconds', '30'));
const warmup = Number(opt('--warmup', '5'));
const timeout = Number(opt('--timeout', String(seconds + warmup + 60)));
const angle = opt('--angle', 'default');
if (!['default','d3d11','gl','vulkan'].includes(angle) || (software && angle !== 'default')) {
  throw Error('Invalid hardware ANGLE override');
}
if (!['retained','scroll'].includes(freshness) ||
    !['static','animated'].includes(motion) ||
    args.filter(a=>a==='--motion').length > 1 ||
    (motion==='static' && freshness!=='retained') ||
    !Number.isInteger(seconds) || seconds < 1 || seconds > 120 ||
    !Number.isInteger(warmup) || warmup < 0 || warmup > 30 ||
    !Number.isInteger(timeout) || timeout <= seconds + warmup || timeout > 240) {
  throw Error('Invalid durations/freshness/motion; static requires retained source');
}
const out = resolve(opt('--out', 'original-' + fixtureId + '-' + Date.now()));
const chrome = opt('--browser', process.env.CHROME_PATH) ?? [
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome', '/usr/bin/chromium',
].find(existsSync);
const pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const sourcePath = 'src/components/liquid-glass/engine.ts';
const gitEnv = {...process.env, GIT_NO_LAZY_FETCH:'1', GIT_TERMINAL_PROMPT:'0'};
const source = execFileSync('git', ['-C', join(root,'.research/original'), 'show', pin + ':' + sourcePath],
  {encoding:'utf8', env:gitEnv, timeout:10000});
const shader = name => {
  const match = source.match(new RegExp('const ' + name + ' = `([\\s\\S]*?)`'));
  if (!match) throw Error('Missing pinned shader: ' + name);
  return match[1];
};
const fixtureText = readFileSync(join(root,'tool/reference_capture/fixtures.json'), 'utf8');
const fixture = JSON.parse(fixtureText).find(f => f.id === fixtureId);
if (!fixture || fixture.layers.length !== 1 || fixture.phase !== 0 || fixture.layers[0].around ||
    !['edge-isolated-1x','edge-isolated-2x','edge-default-1x','edge-default-2x','edge-frost-tint','frost-isolated-1x','radial-card','bezel-spectral'].includes(fixtureId)) {
  throw Error('Only supported single-layer phase-zero reference fixtures');
}
const reference = readFileSync(join(root,'tool/reference_capture/driver.js'),'utf8');
const marker = '    const captures = [];';
if (reference.split(marker).length !== 2 || !reference.includes('(() => {')) throw Error('Reference driver structure changed');
const init = reference.split(marker)[0].replace('(() => {','(async () => {');
const trial = readFileSync(join(here,'original_trial.js'),'utf8');
const payload = {vertex:shader('VERTEX'), fragment:shader('FRAGMENT'), fixture, freshness, motion,
  hardware, queries:args.includes('--queries'), measurementMs:seconds*1000, warmupMs:warmup*1000};
const body = init + '\n' + trial + '\n} catch (error) { emit({error:String(error.stack ?? error)}); }\n})();';
// Validate the generated script without evaluating browser code.
new Function('input', body);
if (args.includes('--check')) {
  console.log('Pinned shader, fixture and composed benchmark JavaScript parsed; no browser started.');
  process.exit(0);
}
if (!chrome || !existsSync(chrome)) throw Error('Provide installed Chrome --browser <path>');
const sha = data => createHash('sha256').update(data).digest('hex');
mkdirSync(dirname(out),{recursive:true});
mkdirSync(out);
const temp = mkdtempSync(join(tmpdir(),'liquid-original-bench-'));
const profile = join(temp,'profile');
const pagePath = join(temp,'trial.html');
writeFileSync(pagePath, '<!doctype html><meta charset="utf-8"><pre id="result" hidden></pre><script>const input=' +
  JSON.stringify(payload).replaceAll('<','\\u003c') + ';input.startedMs=performance.now();\n' + body + '\n</script>');
const report = {status:'failed', upstream:{commit:pin, sourcePath, sourceSha256:sha(source),
  vertexSha256:sha(payload.vertex), fragmentSha256:sha(payload.fragment)},
  referenceDriverSha256:sha(reference), fixtureFileSha256:sha(fixtureText),
  trialSha256:sha(trial), launcherSha256:sha(readFileSync(fileURLToPath(import.meta.url))),
  configuration:{fixture,freshness,motion,hardware,queries:payload.queries,seconds,warmup,timeout,angle},
  startedUtc:new Date().toISOString()};
const deadline = Date.now() + timeout*1000;
const remaining = () => Math.max(0, deadline-Date.now());
const sleep = ms => new Promise(r=>setTimeout(r,ms));
let child, socket, log='', childError;
// Sample the owned Chrome root process near the observed browser-side
// measurement boundaries. This is host RSS/working set, not renderer/GPU
// memory or a synchronized process-tree total.
const rss = {};
function observeRss(label) {
  if (Object.hasOwn(rss,label)) return;
  const row = {pid:child.pid, observedUtc:new Date().toISOString(), bytes:null};
  try {
    if (process.platform==='win32') {
      const value=execFileSync('powershell.exe',['-NoProfile','-NonInteractive','-Command',
        '(Get-Process -Id '+child.pid+').WorkingSet64'],
        {encoding:'utf8',windowsHide:true,timeout:5000}).trim();
      row.bytes=Number(value);
    } else if (process.platform==='linux') {
      const match=readFileSync('/proc/'+child.pid+'/status','utf8').match(/^VmRSS:\s+(\d+)\s+kB/m);
      row.bytes=match ? Number(match[1])*1024 : null;
    } else {
      row.bytes=Number(execFileSync('ps',['-o','rss=','-p',String(child.pid)],
        {encoding:'utf8',timeout:5000}).trim())*1024;
    }
    if (!Number.isSafeInteger(row.bytes)||row.bytes<=0) throw Error('RSS unavailable');
  } catch(e) {row.bytes=null;row.error=String(e);}
  row.completedUtc=new Date().toISOString();
  rss[label]=row;
}
let seq=0;
const pending=new Map();
function waitExit(p,ms) {
  if (!p || p.exitCode !== null || p.signalCode !== null) return Promise.resolve(true);
  return new Promise(resolve=>{
    const cb=()=>{clearTimeout(timer);resolve(true);};
    const timer=setTimeout(()=>{p.off('exit',cb);resolve(false);},ms);
    p.once('exit',cb);
  });
}
async function until(label, fn) {
  while (remaining()>0) {
    if (childError) throw childError;
    if (child && child.exitCode !== null) throw Error('Browser exited: ' + child.exitCode);
    const value=await fn();
    if (value) return value;
    await sleep(Math.min(200,remaining()));
  }
  throw Error('Timed out: '+label);
}
function call(method,params={},ms=Math.min(5000,remaining())) {
  if (ms<=0) return Promise.reject(Error('Deadline reached: '+method));
  return new Promise((resolve,reject)=>{
    const id=++seq;
    const timer=setTimeout(()=>{pending.delete(id);reject(Error('CDP timeout '+method));},ms);
    pending.set(id,{resolve,reject,timer});
    try {socket.send(JSON.stringify({id,method,params}));}
    catch(e) {clearTimeout(timer);pending.delete(id);reject(e);}
  });
}
try {
  const flags=['--headless','--no-first-run','--no-default-browser-check',
    '--disable-background-networking','--force-color-profile=srgb',
    '--remote-debugging-address=127.0.0.1','--remote-debugging-port=0',
    '--user-data-dir='+profile,'--window-size=800,600','--force-device-scale-factor='+fixture.dpr];
  if (software) flags.push('--use-angle=swiftshader','--enable-unsafe-swiftshader');
  else if (angle !== 'default') flags.push('--use-angle='+angle);
  child=spawn(chrome,[...flags,pathToFileURL(pagePath).href],
    {windowsHide:true,stdio:['ignore','pipe','pipe']});
  child.on('error',e=>{childError=e;});
  for (const stream of [child.stdout,child.stderr]) stream.on('data',b=>{log=(log+b.toString()).slice(-100000);});
  const port=await until('DevTools port',()=>{
    const p=join(profile,'DevToolsActivePort');
    if (!existsSync(p)) return null;
    const n=Number(readFileSync(p,'utf8').split(/\r?\n/)[0]);
    return Number.isInteger(n)&&n>0?n:null;
  });
  const target=await until('trial page',async()=>{
    try {
      const r=await fetch('http://127.0.0.1:'+port+'/json/list',{signal:AbortSignal.timeout(Math.min(1000,remaining()))});
      return (await r.json()).find(t=>t.type==='page'&&t.url.startsWith('file:'));
    }catch{return null;}
  });
  socket=new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error('CDP connect timeout')),Math.min(5000,remaining()));
    socket.addEventListener('open',()=>{clearTimeout(timer);resolve();},{once:true});
    socket.addEventListener('error',()=>{clearTimeout(timer);reject(Error('CDP socket error'));},{once:true});
  });
  socket.addEventListener('message',e=>{
    const m=JSON.parse(String(e.data)), p=pending.get(m.id);
    if (!p) return;
    clearTimeout(p.timer);pending.delete(m.id);
    if (m.error) p.reject(Error(JSON.stringify(m.error))); else p.resolve(m.result);
  });
  // Shader compilation and the initial native GPU readback can temporarily
  // block the renderer thread. A single delayed CDP poll is not proof of a
  // failed workload; retain the timeout observations and obey the original
  // outer deadline. Do not restart the browser or substitute software.
  report.resultPollTimeouts = 0;
  const encoded=await until('trial result',async()=>{
    try {
      const expression=motion==='static'
        ? "({result:document.querySelector('#result')?.textContent || '',window:document.documentElement.dataset.liquidTrialWindow || ''})"
        : "document.querySelector('#result')?.textContent || ''";
      const r=await call('Runtime.evaluate',{expression,returnByValue:true},Math.min(15000,remaining()));
      if (motion==='animated') return r.result.value;
      const observed=r.result.value;
      if (observed.window==='measurement') observeRss('start');
      if (observed.window==='ended') observeRss('end');
      return observed.result;
    } catch (e) {
      if (String(e).includes('CDP timeout Runtime.evaluate')) {
        report.resultPollTimeouts++;
        return null;
      }
      throw e;
    }
  });
  const result=JSON.parse(Buffer.from(encoded,'base64').toString('utf8'));
  if (result.error) throw Error(result.error);
  if (result.status!=='completed'||result.fixture!==fixtureId||result.freshness!==freshness||
      result.motion!==motion||result.elapsedMs<seconds*1000||
      (motion==='animated'&&!result.samples.length)) throw Error('Incomplete result');
  for (const key of ['source','composite','layer']) {
    const png=Buffer.from(result.preflight[key].split(',')[1],'base64');
    if (png.subarray(0,8).toString('hex')!=='89504e470d0a1a0a') throw Error('Invalid preflight PNG');
    const name=key+'.png';
    writeFileSync(join(out,name),png);
    result.preflight[key]={file:name,sha256:sha(png)};
  }
  report.result=result;
  if (motion==='static') {
    result.processRssStartBytes=rss.start?.bytes ?? null;
    result.processRssEndBytes=rss.end?.bytes ?? null;
    result.processRssObservations={...rss,scope:'Owned Chrome root process working set/RSS, host observations near browser idle boundaries; excludes child renderer/GPU processes; not exact synchronized snapshots.'};
    const s=result.staticIdle;
    const keys=['renderCalls','sourceCanvasDraws','webglDraws','compositeDraws','artifactCaptures','requestedRaf'];
    if (!s||s.phase!==0||s.zeroWorkPassed!==true||
        s.warmupElapsedMs<warmup*1000||s.measurementElapsedMs!==result.elapsedMs||
        s.preflightWork?.renderCalls!==1||s.preflightWork?.webglDraws!==1||
        s.preflightWork?.artifactCaptures!==3||
        !keys.every(k=>s.warmupDeltas?.[k]===0&&s.measurementDeltas?.[k]===0)||
        result.samples.length||result.gpuSamples.length||s.rafCallbackRows?.length!==0||
        !(result.processRssStartBytes>0)||!(result.processRssEndBytes>0)) {
      throw Error('Static zero-work or owned process RSS evidence incomplete');
    }
  }
  report.status='completed';
}catch(e){report.error=String(e.stack??e);}
finally{
  if(socket) {
    try{await call('Browser.close',{},2000);}catch{}
    try{socket.close();}catch{}
  }
  if(child&&!await waitExit(child,3000)){
    if(process.platform==='win32'&&child.pid) spawnSync('taskkill.exe',['/PID',String(child.pid),'/T','/F'],{timeout:3000,windowsHide:true});
    else child.kill('SIGKILL');
    if(!await waitExit(child,3000)){report.status='failed';report.cleanupError='Owned browser did not exit';}
  }
  try{rmSync(temp,{recursive:true,force:true,maxRetries:3,retryDelay:100});}
  catch(e){report.status='failed';report.cleanupError=String(e);report.retainedTemp=temp;}
  report.completedUtc=new Date().toISOString();
  writeFileSync(join(out,'chrome.log'),log);
  writeFileSync(join(out,'report.json'),JSON.stringify(report,null,2)+'\n');
  console.log(report.status+': '+join(out,'report.json'));
  if(report.status!=='completed')process.exitCode=1;
}
