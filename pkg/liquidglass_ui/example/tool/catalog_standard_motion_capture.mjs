// Separate diagnostic-build capture. Attach only to an explicitly named
// dedicated loopback tab. Never enable AX, change media preferences, inject
// actions or clocks, launch/kill Chrome, or infer optical phase from pixels.
import {createHash} from 'node:crypto';
import {mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {resolve,join} from 'node:path';
import {pathToFileURL} from 'node:url';

const sha=bytes=>createHash('sha256').update(bytes).digest('hex');
const pause=ms=>new Promise(r=>setTimeout(r,ms));
const finiteRect=r=>r&&['x','y','w','h'].every(k=>Number.isFinite(r[k]))&&r.w>0&&r.h>0;
export function standardSample(s,asset){
  const f=s?.flutter,v=f?.viewport,b=s?.browser;
  return f?.asset===asset&&f.stageCount===1&&f.semanticsEnabled===false&&
    f.platformAccessibleNavigation===false&&f.platformDisableAnimations===false&&
    f.mediaAccessibleNavigation===false&&f.mediaDisableAnimations===false&&
    b?.prefersReducedMotion===false&&['light','dark'].includes(f.theme)&&
    finiteRect(f.rect)&&finiteRect(f.clip)&&f.visibleFraction>0&&f.visibleFraction<=1&&
    Number.isFinite(s.start)&&Number.isFinite(s.end)&&s.start<=s.end&&
    Number.isFinite(s.timeOrigin)&&v?.w===b.w&&v?.h===b.h&&v?.dpr===b.dpr&&
    Number.isFinite(v.dpr)&&v.dpr>0;
}
const equal=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
export function bracketFrame(frame,samples,asset){
  const epoch=frame.metadata?.timestamp*1000;
  if(!Number.isFinite(epoch)||!samples.length||samples.some((s,i)=>
    !Number.isFinite(s.start)||!Number.isFinite(s.end)||s.start>s.end||
    !Number.isFinite(s.timeOrigin)||s.timeOrigin!==samples[0].timeOrigin||
    (i>0&&samples[i-1].end>=s.start)))return null;
  const t=epoch-samples[0].timeOrigin;
  const i=samples.findIndex(s=>s.end>t);
  if(i<=0)return null;
  const before=samples[i-1],after=samples[i];
  if(before.end>t||t>=after.start||after.end-before.start>250||
    !standardSample(before,asset)||!standardSample(after,asset)||
    before.browser.url!==after.browser.url||before.flutter.theme!==after.flutter.theme||
    !equal(before.flutter.viewport,after.flutter.viewport)||
    !equal(before.flutter.rect,after.flutter.rect)||!equal(before.flutter.clip,after.flutter.clip)||
    before.flutter.visibleFraction!==after.flutter.visibleFraction||
    frame.width!==before.browser.w*before.browser.dpr||frame.height!==before.browser.h*before.browser.dpr)return null;
  return {beforeIndex:i-1,afterIndex:i,pageTime:t,spanMs:after.end-before.start};
}
export function pngDimensions(bytes){
  if(bytes.length<33||bytes.subarray(0,8).toString('hex')!=='89504e470d0a1a0a'||
    bytes.readUInt32BE(8)!==13||bytes.subarray(12,16).toString()!=='IHDR')throw Error('Invalid PNG header');
  const width=bytes.readUInt32BE(16),height=bytes.readUInt32BE(20);
  if(!width||!height)throw Error('Invalid PNG dimensions');
  return {width,height};
}
function loopback(value,protocol){
  const u=new URL(value);
  if(u.protocol!==protocol||u.hostname!=='127.0.0.1'||u.username||u.password)throw Error('Explicit 127.0.0.1 URL required');
  return u;
}
class Cdp {
  constructor(url,event){
    this.ws=new WebSocket(url);this.pending=new Map();this.id=0;
    this.ready=new Promise((ok,fail)=>{
      const timer=setTimeout(()=>fail(Error('CDP connection timeout')),5000);
      this.ws.addEventListener('open',()=>{clearTimeout(timer);ok();},{once:true});
      this.ws.addEventListener('error',()=>{clearTimeout(timer);fail(Error('CDP connection failed'));},{once:true});
    });
    this.ws.addEventListener('message',e=>{
      const m=JSON.parse(String(e.data));
      if(m.id){const p=this.pending.get(m.id);if(!p)return;this.pending.delete(m.id);clearTimeout(p.timer);m.error?p.reject(Error(JSON.stringify(m.error))):p.resolve(m.result);}
      else event(m);
    });
    this.ws.addEventListener('close',()=>{for(const p of this.pending.values()){clearTimeout(p.timer);p.reject(Error('CDP disconnected'));}this.pending.clear();});
  }
  async send(method,params={}){
    await this.ready;
    return new Promise((resolve,reject)=>{
      const id=++this.id,timer=setTimeout(()=>{this.pending.delete(id);reject(Error('CDP timeout '+method));},5000);
      this.pending.set(id,{resolve,reject,timer});
      try{this.ws.send(JSON.stringify({id,method,params}));}catch(e){clearTimeout(timer);this.pending.delete(id);reject(e);}
    });
  }
}
async function main(){
  const argv=process.argv.slice(2);
  const keys=['--debug','--url','--asset','--source-root','--out','--seconds','--point'];
  const arg=k=>argv[argv.indexOf(k)+1];
  if(argv.length!==14||!keys.every(k=>argv.filter((v,i)=>i%2===0&&v===k).length===1))throw Error('Required: --debug http://127.0.0.1:9222 --url http://127.0.0.1:PORT/ --asset lib/catalog_.../demo.dart --source-root <diagnostic build source root> --out <new directory> --seconds 1..8 --point X,Y');
  const debug=loopback(arg('--debug'),'http:'),url=loopback(arg('--url'),'http:');
  const asset=arg('--asset'),seconds=Number(arg('--seconds')),point=arg('--point').split(',').map(Number);
  if(!/^lib\/catalog_(?:demos|variants|remaining_variants)\/[a-z0-9_]+\.dart$/.test(asset)||!Number.isInteger(seconds)||seconds<1||seconds>8||point.length!==2||!point.every(Number.isFinite))throw Error('Invalid asset, duration or pointer point');
  const sourceRoot=resolve(arg('--source-root')),out=resolve(arg('--out'));
  const report={status:'partial',asset,sourceRoot,assetSha256:sha(readFileSync(join(sourceRoot,asset))),
    observerSha256:sha(readFileSync(join(sourceRoot,'lib/docs_motion_observation_main.dart'))),
    runnerSha256:sha(readFileSync(new URL(import.meta.url))),url:url.href,seconds,point,
    captureKind:'CDP screencast observation only',renderer:null,rendererReady:null,sourceFrameSha256:null,
    phase:null,limitations:['Separate instrumented docs build, operator-selected public UI coordinates; not stock release custody or exact optical phase.',
      'No source raster, shared phase contract, shader execution or nonfallback renderer identity. Frames may be dropped. Flutter geometry is approximate paint clipping, not occlusion.'],samples:[],frames:[],errors:[],inputs:[],dropped:0};
  mkdirSync(out); // Never overwrite earlier evidence.
  const targets=await fetch(new URL('/json/list',debug),{signal:AbortSignal.timeout(5000)}).then(r=>r.json());
  const tabs=targets.filter(t=>t.type==='page'&&t.url===url.href);
  if(tabs.length!==1)throw Error('Expected one matching dedicated public docs tab');
  const ws=loopback(tabs[0].webSocketDebuggerUrl,'ws:');
  if(ws.port!==debug.port)throw Error('CDP target port mismatch');
  let active=false,held=false,bytesRetained=0,castStarted=false;
  const pendingAcks=new Set();
  const cdp=new Cdp(ws.href,m=>{
    if(m.method==='Runtime.exceptionThrown')report.errors.push('Runtime exception: '+JSON.stringify(m.params));
    if(m.method!=='Page.screencastFrame')return;
    const p=m.params,ack=cdp.send('Page.screencastFrameAck',{sessionId:p.sessionId}).catch(e=>report.errors.push(String(e)));
    pendingAcks.add(ack);void ack.finally(()=>pendingAcks.delete(ack));
    if(!active)return;
    try{
      const data=Buffer.from(p.data,'base64'),size=pngDimensions(data);
      if(report.frames.length>=160||bytesRetained+data.length>128*1024*1024){report.dropped++;return;}
      const file='frame-'+String(report.frames.length).padStart(3,'0')+'.png';
      writeFileSync(join(out,file),data,{flag:'wx'});bytesRetained+=data.length;
      report.frames.push({file,sha256:sha(data),...size,metadata:p.metadata,sessionId:p.sessionId});
    }catch(e){report.errors.push(String(e));}
  });
  const sample=async()=>{
    const expression=`(()=>{const start=performance.now();const flutter=JSON.parse(window.liquidCatalogMotionObserve(${JSON.stringify(asset)}));const browser={url:location.href,w:innerWidth,h:innerHeight,dpr:devicePixelRatio,prefersReducedMotion:matchMedia('(prefers-reduced-motion: reduce)').matches};return {start,end:performance.now(),timeOrigin:performance.timeOrigin,flutter,browser}})()`;
    const r=await cdp.send('Runtime.evaluate',{expression,returnByValue:true});
    if(r.exceptionDetails)throw Error('Observation probe unavailable: '+JSON.stringify(r.exceptionDetails));
    const s=r.result.value;report.samples.push(s);
    if(!standardSample(s,asset)||s.browser.url!==url.href)throw Error('Actual standard-motion stage/policy not witnessed; no override attempted');
    return s;
  };
  const input=async(type)=>{
    const [x,y]=point;
    const at=performance.now();
    await cdp.send('Input.dispatchMouseEvent',{type,x,y,button:type==='mouseMoved'?'none':'left',buttons:type==='mousePressed'?1:0,clickCount:type==='mouseMoved'?0:1});
    report.inputs.push({type,x,y,hostStart:at,hostEnd:performance.now()});
  };
  try{
    await cdp.send('Runtime.enable');await cdp.send('Page.enable');
    const first=await sample(),{rect,clip}=first.flutter,[x,y]=point;
    if(![rect,clip].every(r=>x>r.x&&x<r.x+r.w&&y>r.y&&y<r.y+r.h))throw Error('Pointer outside actual stage/clip');
    const before=await cdp.send('Page.captureScreenshot',{format:'png',fromSurface:true,captureBeyondViewport:false});
    const data=Buffer.from(before.data,'base64'),size=pngDimensions(data);
    writeFileSync(join(out,'before.png'),data,{flag:'wx'});report.before={file:'before.png',sha256:sha(data),...size};
    if(size.width!==first.browser.w*first.browser.dpr||size.height!==first.browser.h*first.browser.dpr)throw Error('Baseline PNG differs from physical viewport');
    await sample();
    active=true;await cdp.send('Page.startScreencast',{format:'png',everyNthFrame:1,maxWidth:first.browser.w*first.browser.dpr,maxHeight:first.browser.h*first.browser.dpr});castStarted=true;
    const inputBefore=await sample();
    report.inputWindow={before:inputBefore.end,after:null,clock:'page-performance-now-ms'};
    await input('mouseMoved');await input('mousePressed');held=true;await pause(32);await input('mouseReleased');held=false;
    report.inputWindow.after=(await sample()).start;
    const end=performance.now()+seconds*1000;
    while(performance.now()<end&&!report.errors.length){await sample();await pause(50);}
    await sample();
  }catch(e){report.errors.push(String(e));}
  finally{
    if(held)try{await input('mouseReleased');}catch(e){report.errors.push(String(e));}
    active=false;
    if(castStarted)try{await cdp.send('Page.stopScreencast');}catch(e){report.errors.push(String(e));}
    await Promise.allSettled([...pendingAcks]);cdp.ws.close();
    for(const frame of report.frames)frame.bracket=bracketFrame(frame,report.samples,asset);
    const eligible=report.frames.filter(f=>f.bracket);
    report.bracketedFrames=eligible.length;
    const postInput=eligible.filter(f=>Number.isFinite(report.inputWindow?.after)&&f.bracket.pageTime>=report.inputWindow.after);
    report.postInputBracketedFrames=postInput.length;
    report.status=!report.errors.length&&!report.dropped&&postInput.length>1&&new Set(postInput.map(f=>f.sha256)).size>1?'standard-motion-samples-retained':'partial';
    writeFileSync(join(out,'report.json'),JSON.stringify(report,null,2)+'\n',{flag:'wx'});
    if(report.status==='partial')process.exitCode=1;
  }
}
if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url)await main();
