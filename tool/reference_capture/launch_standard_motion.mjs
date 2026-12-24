// Isolated diagnostic docs launcher. Public UI navigation only; no AX, media,
// clock or application-state overrides. The operator is the calling agent.
import {createHash} from 'node:crypto';
import {spawn,spawnSync} from 'node:child_process';
import {createServer} from 'node:http';
import {appendFileSync,closeSync,existsSync,lstatSync,mkdirSync,openSync,readFileSync,realpathSync,writeFileSync} from 'node:fs';
import {dirname,extname,join,relative,resolve,sep} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createInterface} from 'node:readline';

const here=dirname(fileURLToPath(import.meta.url));
const sha=b=>createHash('sha256').update(b).digest('hex');
const fileSha=p=>sha(readFileSync(p));
const json=p=>JSON.parse(readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const utc=()=>new Date().toISOString();
const pause=ms=>new Promise(r=>setTimeout(r,ms));
const must=(condition,message)=>{if(!condition)throw Error(message);};
const samePath=(a,b)=>process.platform==='win32'?a.toLowerCase()===b.toLowerCase():a===b;
const noLink=p=>{const a=resolve(p);must(samePath(a,realpathSync(a))&&!lstatSync(a).isSymbolicLink(),'Reparse path: '+a);return a;};
const safeName=s=>typeof s==='string'&&s.length>0&&!/[\\:\0]/.test(s)&&s.split('/').every(p=>p!==''&&p!=='.'&&p!=='..');
const inside=(parent,child)=>{const r=relative(parent,child);return r===''||(!r.startsWith('..'+sep)&&r!=='..'&&!r.includes(':'));};
const mime={'.html':'text/html; charset=utf-8','.js':'application/javascript','.mjs':'application/javascript',
  '.wasm':'application/wasm','.json':'application/json','.png':'image/png','.jpeg':'image/jpeg','.jpg':'image/jpeg',
  '.svg':'image/svg+xml','.webp':'image/webp','.css':'text/css','.woff':'font/woff','.woff2':'font/woff2',
  '.ttf':'font/ttf','.otf':'font/otf','.txt':'text/plain; charset=utf-8','.ico':'image/x-icon'};
const csp="default-src 'self' data: blob:; connect-src 'self' data: blob:; script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; object-src 'none'; frame-src 'none'; base-uri 'self'";
const assetPattern=/^lib\/catalog_(?:demos|variants|remaining_variants)\/[a-z0-9_]+\.dart$/;

export function parseArgs(argv){
  const allowed=new Set(['preparation','browser','out','python','width','height','timeout']);
  const o={};
  must(argv.length%2===0,'Expected key/value arguments');
  for(let i=0;i<argv.length;i+=2){const k=argv[i].slice(2);must(argv[i].startsWith('--')&&allowed.has(k)&&!Object.hasOwn(o,k)&&argv[i+1]&&!argv[i+1].startsWith('--'),'Unknown/duplicate/missing option: '+argv[i]);o[k]=argv[i+1];}
  for(const k of ['preparation','browser','out'])must(o[k],'Missing --'+k);
  for(const [k,def,min,max] of [['width',1280,900,1920],['height',900,600,1200],['timeout',900,60,1800]]){
    o[k]=Number(o[k]??def);must(Number.isInteger(o[k])&&o[k]>=min&&o[k]<=max,'Invalid '+k);
  }
  o.python=o.python??'python';return o;
}

export function requestMember(method,host,target,origin,files){
  // Never act as an outbound HTTP proxy or accept another Host header.
  if(!['GET','HEAD'].includes(method)||host!==new URL(origin).host||typeof target!=='string'||!target.startsWith('/')||target.startsWith('//'))return null;
  let name;
  try {name=decodeURIComponent(target.split('?')[0].slice(1))||'index.html';}catch{return null;}
  if(!safeName(name)||!Object.hasOwn(files,name))return null;
  return name;
}

export function pngSize(data){
  must(data.length>=33&&data.subarray(0,8).toString('hex')==='89504e470d0a1a0a'&&data.readUInt32BE(8)===13&&data.subarray(12,16).toString()==='IHDR','Invalid screenshot PNG');
  return {width:data.readUInt32BE(16),height:data.readUInt32BE(20)};
}

export function validatePoint(shot,id,x,y,viewport,now=Date.now()){
  must(shot&&!shot.used&&shot.id===id,'Take and inspect a new screenshot first');
  must(Number.isFinite(shot.timestamp)&&now>=shot.timestamp&&now-shot.timestamp<=180000,'Screenshot expired; inspect a new one');
  must(JSON.stringify(shot.viewport)===JSON.stringify(viewport),'Actual viewport or URL changed; take a new screenshot');
  const p=[Number(x),Number(y)];
  must(x!==''&&y!==''&&p.every(Number.isFinite)&&p[0]>0&&p[1]>0&&p[0]<viewport.w&&p[1]<viewport.h,'Point outside actual CSS viewport');
  return p;
}

export function verifyCapture(report,expected){
  must(report?.status==='standard-motion-samples-retained'&&report.asset===expected.asset&&
    report.assetSha256===expected.assetSha256&&report.observerSha256===expected.observerSha256&&
    report.runnerSha256===expected.runnerSha256&&report.url===expected.url&&
    samePath(resolve(report.sourceRoot),expected.sourceRoot)&&report.seconds===expected.seconds&&
    JSON.stringify(report.point)===JSON.stringify(expected.point)&&report.postInputBracketedFrames>1&&
    report.errors?.length===0&&report.dropped===0&&report.phase===null&&report.renderer===null&&
    report.sourceFrameSha256===null,'Recorder did not retain matching standard-motion observation');
  must(report.samples?.length>=2&&report.samples.every(s=>s.browser?.url===expected.url&&
    ['w','h','dpr','prefersReducedMotion'].every(k=>s.browser[k]===expected.viewport[k])&&
    s.flutter?.asset===expected.asset&&s.flutter.stageCount===1&&
    ['semanticsEnabled','platformAccessibleNavigation','platformDisableAnimations',
      'mediaAccessibleNavigation','mediaDisableAnimations'].every(k=>s.flutter[k]===false))&&
    expected.viewport.prefersReducedMotion===false,'Actual standard policy/viewport not witnessed throughout capture');
}

class Cdp {
  constructor(url,event=()=>{}){
    this.ws=new WebSocket(url);this.id=0;this.pending=new Map();
    this.ready=new Promise((ok,fail)=>{const timer=setTimeout(()=>fail(Error('CDP connection timeout')),5000);
      this.ws.addEventListener('open',()=>{clearTimeout(timer);ok();},{once:true});
      this.ws.addEventListener('error',()=>{clearTimeout(timer);fail(Error('CDP connection failed'));},{once:true});});
    this.ws.addEventListener('message',e=>{const m=JSON.parse(String(e.data));if(!m.id){event(m);return;}
      const p=this.pending.get(m.id);if(!p)return;this.pending.delete(m.id);clearTimeout(p.timer);
      m.error?p.reject(Error(JSON.stringify(m.error))):p.resolve(m.result);});
    this.ws.addEventListener('close',()=>{for(const p of this.pending.values()){clearTimeout(p.timer);p.reject(Error('CDP closed'));}this.pending.clear();});
  }
  async call(method,params={}){
    await this.ready;return new Promise((ok,fail)=>{const id=++this.id,timer=setTimeout(()=>{this.pending.delete(id);fail(Error('CDP timeout '+method));},5000);
      this.pending.set(id,{resolve:ok,reject:fail,timer});try{this.ws.send(JSON.stringify({id,method,params}));}catch(e){clearTimeout(timer);this.pending.delete(id);fail(e);}});
  }
  close(){this.ws.close();}
}

function exited(child){return child.exitCode!==null||child.signalCode!==null;}
async function waitExit(child,ms){
  if(exited(child)||!child.pid)return true;
  return new Promise(ok=>{const finish=()=>{clearTimeout(timer);child.off('exit',finish);ok(true);};
    const timer=setTimeout(()=>{child.off('exit',finish);ok(exited(child));},ms);child.once('exit',finish);});
}
async function stopOwned(child){
  if(!child?.pid||exited(child))return {rootExited:!child?.pid||exited(child),descendantsVerified:false};
  let tree=null;
  if(process.platform==='win32'){
    const r=spawnSync('taskkill.exe',['/PID',String(child.pid),'/T','/F'],{windowsHide:true,timeout:5000,encoding:'utf8'});
    tree={status:r.status,stdout:r.stdout,stderr:r.stderr,error:r.error?String(r.error):null};
  }else child.kill('SIGKILL');
  if(!await waitExit(child,3000)){child.kill('SIGKILL');await waitExit(child,2000);}
  return {rootExited:exited(child),tree,descendantsVerified:false};
}

async function main(){
  const opts=parseArgs(process.argv.slice(2));
  const prep=noLink(opts.preparation),chrome=noLink(opts.browser),out=resolve(opts.out);
  must(process.platform==='win32'&&/^D:\\/i.test(out),'Use isolated D: evidence on Windows');
  must(samePath(dirname(out),noLink(dirname(out)))&&!existsSync(out),'Use new output with existing real parent');
  const prepHash=fileSha(prep),preparation=json(prep),identityPath=noLink(preparation.sourceIdentity),identity=json(identityPath);
  const example=noLink(join(identity.staged,'example')),buildTreePath=noLink(join(dirname(prep),'build-tree.json'));
  const buildTree=json(buildTreePath),build=noLink(buildTree.build),recorder=noLink(join(example,'tool/catalog_standard_motion_capture.mjs'));
  must(!inside(dirname(identityPath),out)&&!inside(dirname(prep),out),'Keep launcher evidence outside build stage and preparation evidence');
  const report={status:'partial',startedUtc:utc(),preparation:{path:prep,sha256:prepHash},
    sourceIdentity:{path:identityPath,sha256:fileSha(identityPath),sourceDigest:identity.sourceDigest},
    buildTree:{path:buildTreePath,sha256:fileSha(buildTreePath)},
    launcherSha256:fileSha(fileURLToPath(import.meta.url)),recorderSha256:fileSha(recorder),
    verifierSha256:fileSha(join(here,'prepare_standard_motion_build.py')),
    chrome:{path:chrome,sha256:fileSha(chrome)},commands:[],screenshots:[],captures:[],errors:[],
    deniedRequests:[],externalPageRequests:[],pageResourceFailures:[],served:{},verification:[],limitations:[
      'Separate desktop diagnostic build; no stock release or touch equivalence claim.',
      'Proxy, resolver and CSP restrict browser traffic; not an OS-level network sandbox.',
      'Screenshot token binds input to a recent viewport; operator must inspect the actual target and record coordinates.',
      'No optical phase, source raster, renderer readiness or strict optical evidence claimed.',
      'Owned Chrome root cleanup; descendant absence is not independently certified. Profile retained.']};
  mkdirSync(out);const checkpoint=()=>writeFileSync(join(out,'launcher-report.json'),JSON.stringify(report,null,2)+'\n');checkpoint();
  let server,child,browser,page,rl,activeChild,activeStop,origin,shot,finished=false,interrupted=false,shotBytes=0;
  const interrupt=()=>{interrupted=true;rl?.close();if(activeChild?.pid&&!exited(activeChild)&&!activeStop)activeStop=stopOwned(activeChild);};
  process.on('SIGINT',interrupt);process.on('SIGTERM',interrupt);
  const deadline=Date.now()+opts.timeout*1000;
  const timer=setTimeout(interrupt,opts.timeout*1000);
  const remaining=()=>Math.max(0,deadline-Date.now());
  const ensure=()=>must(!interrupted&&remaining()>0,'Launcher deadline or interrupt');
  async function command(argv,log,limit){
    ensure();const started=utc();
    const fd=openSync(log,'wx');let p;
    try{p=spawn(argv[0],argv.slice(1),{windowsHide:true,stdio:['ignore',fd,fd]});}finally{closeSync(fd);}
    activeChild=p;
    let error=null;p.on('error',e=>{error=String(e);});
    if(!p.pid)await new Promise(ok=>p.once('close',ok));
    const done=await waitExit(p,Math.min(limit,remaining()));
    const cleanup=activeStop?await activeStop:done?null:await stopOwned(p);activeChild=null;activeStop=null;
    return {startedUtc:started,finishedUtc:utc(),exitCode:p.exitCode,signal:p.signalCode,error,cleanup,log:resolve(log),sha256:fileSha(log)};
  }
  async function verify(label){
    must(fileSha(prep)===prepHash&&fileSha(identityPath)===report.sourceIdentity.sha256&&fileSha(buildTreePath)===report.buildTree.sha256&&
      fileSha(recorder)===report.recorderSha256&&fileSha(chrome)===report.chrome.sha256&&
      fileSha(join(here,'prepare_standard_motion_build.py'))===report.verifierSha256,'Input custody changed');
    const v=await command([opts.python,'-B',join(here,'prepare_standard_motion_build.py'),'verify','--preparation',prep],join(out,'verify-'+label+'.log'),300000);
    report.verification.push({label,...v});checkpoint();must(v.exitCode===0&&!v.error&&!v.cleanup&&
      readFileSync(v.log,'utf8').trim().endsWith('STANDARD_MOTION_BUILD_CUSTODY_OK'),'Preparation verification failed: '+label);
    must(fileSha(prep)===prepHash&&fileSha(identityPath)===report.sourceIdentity.sha256&&fileSha(buildTreePath)===report.buildTree.sha256,'Input custody changed during verification');
  }
  async function until(label,fn){for(let end=Math.min(deadline,Date.now()+30000);Date.now()<end;){ensure();const value=await fn();if(value)return value;await pause(150);}throw Error('Timeout: '+label);}
  async function viewport(){
    const r=await page.call('Runtime.evaluate',{expression:"({url:location.href,w:innerWidth,h:innerHeight,dpr:devicePixelRatio,prefersReducedMotion:matchMedia('(prefers-reduced-motion: reduce)').matches})",returnByValue:true});
    const v=r.result?.value;must(!r.exceptionDetails&&v?.url===origin+'/'&&[v.w,v.h,v.dpr].every(n=>Number.isFinite(n)&&n>0),'Unexpected actual viewport/URL');return v;
  }
  async function mouse(type,x,y){await page.call('Input.dispatchMouseEvent',{type,x,y,button:type==='mouseMoved'?'none':'left',buttons:type==='mousePressed'?1:0,clickCount:type==='mouseMoved'?0:1});}
  async function observedPoint(id,x,y){
    const p=validatePoint(shot,id,x,y,await viewport());
    must(fileSha(shot.file)===shot.sha256,'Navigation screenshot bytes changed');return p;
  }
  try{
    await verify('before');
    const profile=join(out,'chrome-profile');mkdirSync(profile);report.profile=profile;
    server=createServer((req,res)=>{
      const name=requestMember(req.method,req.headers.host,req.url,origin,buildTree.files);
      if(!name){report.deniedRequests.push({method:req.method,host:req.headers.host,url:req.url});res.writeHead(403);res.end();return;}
      try{
        const bytes=readFileSync(noLink(join(build,name))),expected=buildTree.files[name];
        must(bytes.length===expected.bytes&&sha(bytes)===expected.sha256,'Served build member changed: '+name);
        report.served[name]=expected;
        res.writeHead(200,{'Content-Type':mime[extname(name)]??'application/octet-stream','Content-Length':bytes.length,
          'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Cross-Origin-Resource-Policy':'same-origin','Content-Security-Policy':csp});
        res.end(req.method==='HEAD'?undefined:bytes);
      }catch(e){report.errors.push(String(e));res.writeHead(500);res.end();}
    });
    server.on('connect',(req,socket)=>{report.deniedRequests.push({method:'CONNECT',url:req.url});socket.end('HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n');});
    server.requestTimeout=30000;server.headersTimeout=10000;
    await new Promise((ok,fail)=>{server.once('error',fail);server.listen(0,'127.0.0.1',ok);});
    origin='http://127.0.0.1:'+server.address().port;report.origin=origin;
    const flags=['--headless','--no-first-run','--no-default-browser-check','--disable-background-networking','--disable-component-update','--disable-sync','--metrics-recording-only',
      '--disable-quic','--force-webrtc-ip-handling-policy=disable_non_proxied_udp','--remote-debugging-address=127.0.0.1','--remote-debugging-port=0',
      '--window-size='+opts.width+','+opts.height,'--user-data-dir='+profile,'--proxy-server='+origin,
      '--proxy-bypass-list=<-loopback>;127.0.0.1:'+server.address().port,
      '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1'];
    report.chrome.flags=flags;child=spawn(chrome,[...flags,'about:blank'],{windowsHide:true,stdio:['ignore','pipe','pipe']});
    child.on('error',e=>report.errors.push(String(e)));report.chrome.pid=child.pid;
    for(const [name,s] of [['stdout',child.stdout],['stderr',child.stderr]])s.on('data',b=>appendFileSync(join(out,'chrome-'+name+'.log'),b));
    checkpoint();
    const port=await until('owned debugging port',()=>{must(!exited(child),'Chrome exited');const p=join(profile,'DevToolsActivePort');if(!existsSync(p))return null;
      const n=Number(readFileSync(p,'utf8').split(/\r?\n/)[0]);return Number.isInteger(n)&&n>0&&n<=65535?n:null;});
    const debug='http://127.0.0.1:'+port;report.debug=debug;
    const local=async path=>{const r=await fetch(debug+path,{signal:AbortSignal.timeout(2000),redirect:'error'});must(r.ok,'DevTools HTTP error');return r.json();};
    const socket=value=>{const u=new URL(value);must(u.protocol==='ws:'&&u.hostname==='127.0.0.1'&&Number(u.port)===port&&!u.username&&!u.password,'Unexpected CDP endpoint');return u.href;};
    const version=await until('DevTools version',async()=>{try{return await local('/json/version');}catch{return null;}});
    browser=new Cdp(socket(version.webSocketDebuggerUrl));report.chrome.version=await browser.call('Browser.getVersion');
    const target=await until('unique blank page',async()=>{const pages=(await local('/json/list')).filter(t=>t.type==='page');return pages.length===1&&pages[0].url==='about:blank'?pages[0]:null;});
    report.targetId=target.id;
    page=new Cdp(socket(target.webSocketDebuggerUrl),m=>{
      if(m.method==='Runtime.exceptionThrown')report.errors.push('Runtime exception: '+JSON.stringify(m.params));
      if(m.method==='Network.requestWillBeSent'){
        const u=m.params?.request?.url??'';
        if(!u.startsWith(origin+'/')&&!/^(data:|blob:|about:blank$)/.test(u))report.externalPageRequests.push(u);
      }
      if(m.method==='Network.responseReceived'&&m.params?.response?.status>=400){
        report.pageResourceFailures.push({url:m.params.response.url,status:m.params.response.status});
      }
    });
    await page.call('Page.enable');await page.call('Runtime.enable');await page.call('Network.enable');
    const nav=await page.call('Page.navigate',{url:origin+'/'});must(!nav.errorText,'Navigation failed: '+nav.errorText);
    await until('actual diagnostic docs observer',async()=>{const r=await page.call('Runtime.evaluate',{expression:"typeof window.liquidCatalogMotionObserve === 'function'",returnByValue:true});return r.result?.value===true;});
    await viewport();checkpoint();
    console.log('READY '+origin+' | commands: shot; click ID X Y; scroll ID X Y DY; capture ID ASSET X Y SECONDS; done');
    rl=createInterface({input:process.stdin,terminal:false,crlfDelay:Infinity});
    for await(const line of rl){
      ensure();const a=line.trim().split(/\s+/),op=a.shift();if(!op)continue;
      must(report.commands.length<200,'Command budget exhausted');
      const row={op,args:a,startedUtc:utc()};report.commands.push(row);
      try{
        if(op==='shot'&&a.length===0){
          must(report.screenshots.length<100,'Screenshot count budget exhausted');
          const v=await viewport(),r=await page.call('Page.captureScreenshot',{format:'png',fromSurface:true,captureBeyondViewport:false});
          const data=Buffer.from(r.data,'base64'),size=pngSize(data);must(size.width===v.w*v.dpr&&size.height===v.h*v.dpr,'Screenshot physical size differs from actual viewport');
          must(shotBytes+data.length<=256*1024*1024,'Screenshot byte budget exhausted');
          must(JSON.stringify(await viewport())===JSON.stringify(v),'Viewport changed during screenshot');
          const id='s'+String(report.screenshots.length+1).padStart(3,'0'),file=join(out,id+'.png');writeFileSync(file,data,{flag:'wx'});
          shotBytes+=data.length;
          shot={id,file,sha256:sha(data),viewport:v,...size,utc:utc(),timestamp:Date.now(),used:false};report.screenshots.push(shot);console.log(JSON.stringify(shot));
        }else if(op==='click'&&a.length===3){
          const [x,y]=await observedPoint(...a);shot.used=true;row.screenshot=shot.id;
          await mouse('mouseMoved',x,y);try{await mouse('mousePressed',x,y);await pause(32);}finally{await mouse('mouseReleased',x,y);}
        }else if(op==='scroll'&&a.length===4){
          const [id,sx,sy,dy]=a,[x,y]=await observedPoint(id,sx,sy);const delta=Number(dy);
          must(Number.isFinite(delta)&&delta!==0&&Math.abs(delta)<=1200,'Scroll delta must be nonzero and within 1200 CSS pixels');shot.used=true;row.screenshot=shot.id;
          await page.call('Input.dispatchMouseEvent',{type:'mouseWheel',x,y,deltaX:0,deltaY:delta});
        }else if(op==='capture'&&a.length===5){
          must(report.captures.length<16,'Capture count budget exhausted');
          const [id,asset,sx,sy,duration]=a,point=await observedPoint(id,sx,sy),seconds=Number(duration);
          must(assetPattern.test(asset)&&Number.isInteger(seconds)&&seconds>=1&&seconds<=8,'Invalid asset/duration');
          const digest=identity.files['example/'+asset];must(digest&&fileSha(noLink(join(example,asset)))===digest,'Asset not in frozen source identity');
          shot.used=true;row.screenshot=shot.id;
          const dir=join(out,'capture-'+String(report.captures.length+1).padStart(3,'0'));
          const capture={dir,asset,point,seconds,screenshot:shot.id,status:'partial'};report.captures.push(capture);checkpoint();
          const result=await command([process.execPath,recorder,'--debug',debug,'--url',origin+'/','--asset',asset,'--source-root',example,'--out',dir,'--seconds',String(seconds),'--point',point.join(',')],dir+'.log',90000);
          Object.assign(capture,result);checkpoint();
          const path=join(dir,'report.json');if(existsSync(path)){capture.reportSha256=fileSha(path);capture.recorderStatus=json(path).status;}
          must(result.exitCode===0&&!result.error&&!result.cleanup&&existsSync(path),'Recorder partial or failed; see retained output');
          const observed=json(path);verifyCapture(observed,{asset,point,seconds,url:origin+'/',sourceRoot:example,assetSha256:digest,
            observerSha256:identity.files['example/lib/docs_motion_observation_main.dart'],runnerSha256:report.recorderSha256,viewport:shot.viewport});
          for(const image of [observed.before,...observed.frames])must(safeName(image.file)&&fileSha(noLink(join(dir,image.file)))===image.sha256,'Retained recorder frame changed');
          capture.status=observed.status;console.log(capture.status+' '+dir);
        }else if(op==='done'&&a.length===0){finished=true;row.status='ok';break;}
        else throw Error('Unknown command or invalid argument count');
        row.status='ok';console.log('OK '+op);
      }catch(e){row.status='failed';row.error=String(e);report.errors.push(String(e));console.log('ERROR '+String(e));}
      finally{row.finishedUtc=utc();checkpoint();}
    }
    must(finished&&!interrupted,'No explicit done command or deadline exceeded');
    must(report.captures.length>0&&report.captures.every(c=>c.status==='standard-motion-samples-retained'),'No complete capture or at least one partial capture');
    must(!report.errors.length&&!report.externalPageRequests.length&&!report.pageResourceFailures.length,'Runtime, command or page-request errors retained');
    await verify('after');report.status='standard-motion-observations-retained';
  }catch(e){report.errors.push(String(e));}
  finally{
    clearTimeout(timer);rl?.close();
    if(activeStop)report.activeChildCleanup=await activeStop;
    else if(activeChild?.pid&&!exited(activeChild))report.activeChildCleanup=await stopOwned(activeChild);
    if(browser)try{await browser.call('Browser.close');}catch(e){report.browserCloseNote=String(e);}
    page?.close();browser?.close();
    if(child?.pid){await waitExit(child,3000);report.cleanup=await stopOwned(child);
      if(!report.cleanup.rootExited||report.cleanup.tree&&(report.cleanup.tree.status!==0||report.cleanup.tree.error))report.errors.push('Owned Chrome cleanup incomplete');}
    if(server){server.closeAllConnections();await new Promise(ok=>server.close(ok));}
    process.off('SIGINT',interrupt);process.off('SIGTERM',interrupt);
    if(report.errors.length||report.externalPageRequests.length||report.pageResourceFailures.length||interrupted)report.status='partial';
    report.finishedUtc=utc();checkpoint();console.log(report.status+' '+join(out,'launcher-report.json'));
    if(report.status==='partial')process.exitCode=1;
  }
}

if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url)await main().catch(e=>{console.error(String(e));process.exitCode=1;});
