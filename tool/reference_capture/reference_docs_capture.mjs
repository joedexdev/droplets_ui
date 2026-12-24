// Reference-site CDP capture, not a renderer benchmark or parity result.
// Node 22.23+; no npm packages, builds, installs, or source changes.
import { execFileSync, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createServer } from 'node:http';
import {
  existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync,
  readdirSync, statSync, realpathSync, createReadStream, rmSync, statfsSync,
} from 'node:fs';
import { dirname, join, relative, resolve, extname, isAbsolute } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import {hiddenRecipePin, hiddenDemoRecipes, hiddenDemoAudit, publicBadgeRecipes,
  publicBadgeAudit, badgeDesktopHoverRecipes} from './hidden_demo_recipes.mjs';
import {TransientFrames, selectTransientFrame} from './transient_frames.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const upstream = join(root, '.research/original');
const pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
if(hiddenRecipePin!==pin)throw Error('Hidden recipe pin mismatch');
const args = process.argv.slice(2);
const options = new Map();
const switches = new Set(['--plan', '--expanded', '--static-only', '--transient-cast', '--hardware', '--help']);
const values = new Set(['--site', '--origin', '--out', '--chrome', '--page', '--demo',
  '--viewport', '--theme', '--assets', '--timeout-seconds', '--max-mib']);
for (let i = 0; i < args.length; i++) {
  const key = args[i];
  if (options.has(key) || (!switches.has(key) && !values.has(key))) throw Error('Unknown/duplicate option: ' + key);
  if (switches.has(key)) options.set(key, true);
  else {
    const val = args[++i];
    if (!val || val.startsWith('--')) throw Error('Missing value: ' + key);
    options.set(key, val);
  }
}
const arg = (key, fallback) => options.get(key) ?? fallback;
if (arg('--help')) {
  console.log('node --experimental-strip-types tool/reference_capture/reference_docs_capture.mjs --plan\n' +
    '  --site <already-built .output/public> | --origin <loopback HTTP dev server>\n' +
    '  --out <new directory> [--expanded] [--page slug] [--demo id]\n' +
    '  [--viewport desktop|mobile|all] [--theme light|dark|all]\n' +
    '  [--assets offline|fonts] [--static-only] [--transient-cast] [--hardware] [--chrome path]\n' +
    '  [--timeout-seconds 1800] [--max-mib 512]\n' +
    'Expanded mode is NONCANONICAL: use a separate build with only EXAMPLES_HIDDEN=false.');
  process.exit(0);
}
const sha = data => createHash('sha256').update(data).digest('hex');
const git = (...a) => execFileSync('git', ['-C', upstream, ...a], {encoding:'utf8', maxBuffer: 4*1024*1024, windowsHide:true});
const committed = path => git('show', pin + ':' + path);
const normalized = s => s.replace(/\r\n/g, '\n').trimEnd();
if (git('rev-parse','HEAD').trim() !== pin || git('status','--porcelain','--untracked-files=no').trim())
  throw Error('Expected clean tracked pinned upstream checkout ' + pin);
const contentFile = 'src/docs/content.ts';
const docFile = 'src/site/doc-page.tsx';
const docSource = committed(docFile);
if (!docSource.includes('const EXAMPLES_HIDDEN = true') ||
    !docSource.includes("'slide-to-confirm': 'all'") ||
    !docSource.includes("button: ['glass-button-props']"))
  throw Error('Pinned visibility rule changed; audit it before capturing.');
const {PAGES} = await import(pathToFileURL(join(upstream,contentFile)).href);
const demos = new Map();
function visibleBlocks(page) {
  // Verbatim pinned withoutExamples specialization, audited above.
  if (page.slug === 'slide-to-confirm') return page.blocks;
  const shown = page.slug === 'button' ? ['glass-button-props'] : undefined;
  let inExamples = false, keep = true;
  return page.blocks.filter(b => {
    if (b.type === 'h' || b.type === 'install') {
      inExamples = b.type === 'h' && b.text.en === 'Examples';
      keep = !inExamples || !!shown;
    } else if (inExamples && b.type === 'demo') keep = !!shown && shown.includes(b.id);
    return keep;
  });
}
const getIds = (page, blocks) => [page.hero, ...blocks.filter(b=>b.type==='demo').map(b=>b.id)].filter(Boolean);
const inventory = PAGES.map(page => {
  const visible = getIds(page,visibleBlocks(page));
  const variants = getIds(page,page.blocks).map((id,index)=>{
    if (!demos.has(id)) {
      const path = 'src/docs/demos/' + id + '.tsx';
      const source = normalized(committed(path));
      demos.set(id,{path, source, sha256:sha(source)});
    }
    return {id,index,kind: index===0 && page.hero===id ? 'hero':'example',
      publicVisible:visible.includes(id), sourceSha256:demos.get(id).sha256};
  });
  return {slug:page.slug,title:page.title.en,group:page.group,
    route:page.slug==='introduction'?'/docs':'/docs/'+page.slug,variants};
});
const instances = inventory.flatMap(p=>p.variants);
const publicInstances = instances.filter(v=>v.publicVisible);
if (inventory.length!==25 || inventory.filter(p=>p.group==='components').length!==21 ||
    instances.length!==55 || demos.size!==54) throw Error('Pinned inventory mismatch');
const diskSources = readdirSync(join(upstream,'src/docs/demos')).filter(n=>n.endsWith('.tsx')).map(n=>n.slice(0,-4));
if (diskSources.length!==54 || diskSources.some(id=>!demos.has(id))) throw Error('Demo files differ from pinned docs inventory');

const expanded = !!arg('--expanded');
const viewports = [
  {name:'desktop',width:1200,height:900,dpr:1,mobile:false},
  {name:'mobile',width:393,height:852,dpr:2,mobile:true},
].filter(v=>arg('--viewport','all')==='all'||v.name===arg('--viewport'));
const themes = ['light','dark'].filter(t=>arg('--theme','light')==='all'||t===arg('--theme','light'));
const assetMode = arg('--assets','offline');
const seconds = Number(arg('--timeout-seconds',1800));
const maxMiB = Number(arg('--max-mib',512));
if (!viewports.length || !themes.length || !['offline','fonts'].includes(assetMode) ||
  !Number.isInteger(seconds)||seconds<15||seconds>7200 ||
  !Number.isInteger(maxMiB)||maxMiB<16||maxMiB>2048) throw Error('Invalid capture options.');
const selected = inventory.filter(p=>(!arg('--page')||p.slug===arg('--page')) &&
  (!arg('--demo')||p.variants.some(v=>v.id===arg('--demo'))));
if (!selected.length) throw Error('No matching pinned page/demo');
const wanted = p=>p.variants.filter(v=>(expanded||v.publicVisible)&&(!arg('--demo')||v.id===arg('--demo')));

// Recipes are audited against pinned demo TSX, not fuzzy "click the first button"
// automation. Exact names or a semantic/engine selector; unknown or ambiguous
// target is recorded as blocked, not replaced by a guessed target.
const click = (name, label, wait=450, expectText=null) => ({kind:'click',name,label,wait,expectText});
const selector = (css,label,wait=450) => ({kind:'click',css,label,wait});
const key = (key,label,wait=400) => ({kind:'key',key,label,wait});
const type = (text,label,wait=650,expectText=null)=>({kind:'type',text,label,wait,expectText});
const hold = (name,label,wait=180)=>({kind:'hold',name,label,wait});
const drag = (css,track,label)=>({kind:'drag',css,track,label,wait:180});
// The pinned action/morph controls contain two simultaneous label layers.
// The canonical capture recorded exact duplicated DOM names for these four
// triggers. Allow only the documented exact alternate, never substring hits.
const layeredLabel = step => ({...step,alternateName:step.name+' '+step.name});
const slideDrag = () => ({...drag('[data-glass-slide="thumb"]','[role="slider"]','drag-confirm'),slideTravel:true});
const slideSuccess = label => ({kind:'wait',label:'success',wait:0,timeout:6000,expectState:{css:'[role="slider"]',attributes:{'data-state':'success','aria-valuenow':'100','aria-valuetext':label}}});
const sweep = (name,settledText) => [
  click(name,'gather',180),
  {kind:'observe',selector:'html[data-sweep] canvas[data-sweep-band]',label:'wave-observed',timeout:5500},
  {kind:'wait',label:'wave-settled',wait:4300,expectText:settledText},
];
const popup = (name,text)=>[click(name,'open',180),{kind:'wait',label:'settled',wait:450,expectText:text},key('Escape','escape')];
const recipes = {
  'glass-button-clear':[hold('Play','press')],
  'glass-button-props':[hold('Clear','press')],
  'glass-button-pull':[hold('Add','press')],
  'glass-action-button-basic':sweep('Deploy to production','Deployed').map((s,i)=>i===0?layeredLabel(s):s),
  'glass-action-button-reset':[click('Add to cart','pending',180),{kind:'wait',label:'success',wait:1000,expectText:'Added'},{kind:'wait',label:'reset',wait:2600,expectText:'Add to cart'},click('Send (fails)','failure-pending',160),{kind:'wait',label:'failure',wait:1100,expectText:'Not sent, retry'}],
  'glass-tabs-basic':[click('Day','day-selected',500,'Distance this day'),click('Month','month-selected',500,'Distance this month')],
  'glass-tabs-icons':[click('List','list'),click('Rows','rows')],
  'glass-tabs-custom':[click('Monthly','monthly',500,'per month, cancel any time')],
  'glass-slide-to-confirm-mirror':[slideDrag(),slideSuccess('Stopped')],
  'glass-slide-to-confirm-compact':[slideDrag(),slideSuccess('Sent')],
  'glass-card-basic':[{kind:'wait',label:'moving-source-later',wait:1600}],
  'range-slider':[{...drag('[class~="cursor-grab"]','[class~="cursor-grab"]','drag-slider'),endFraction:.83}],
  'switch':[
    {...selector('[role="switch"]','toggle-off'),expectState:{css:'[role="switch"]',attribute:'aria-checked',value:'false'}},
    {...selector('[role="switch"]','toggle-on'),expectState:{css:'[role="switch"]',attribute:'aria-checked',value:'true'}}],
  'checkbox':[{...click('Remember this device','toggle'),css:'[role="checkbox"],input[type="checkbox"]',
    expectState:{css:'[role="checkbox"],input[type="checkbox"]',name:'Remember this device',attribute:'aria-checked',value:'false'}}],
  'glass-select-basic':popup('Choose a speed','Express'),
  'glass-button-group-basic':popup('More','Mark as read'),
  'glass-button-group-vertical':[click('Zoom in','zoom-in'),click('Zoom out','zoom-out')],
  'glass-dropdown-menu-basic':popup('Options','Rename').map((s,i)=>i===0?layeredLabel(s):s),
  'glass-dropdown-menu-stretch':popup('Actions','Rename'),
  'glass-dropdown-menu-group':popup('More','Mark as read'),
  'glass-popover-basic':popup('Remind me','We will send one notification').map((s,i)=>i===0?layeredLabel(s):s),
  'glass-menu-basic':popup('More','Save to library'),
  'glass-menu-options':popup('View','Sort by'),
  'glass-menu-sides':['Open above','Open to the left','Open to the right','Open below'].flatMap(n=>[
    click(n,n.toLowerCase().replaceAll(' ','-'),450,'Rename'),key('Escape','close-'+n.replaceAll(' ','-'))]),
  'glass-search-basic':[selector('input[placeholder="Search"]','focus',600),type('n','query',900),key('Escape','escape')],
  'glass-input-basic':[click('Subscribe','empty-error',350,'Enter your email address.'),selector('input[type="email"]','focus',100),type('not-email','invalid',100),click('Subscribe','invalid-error',350,'Enter a valid email address.')],
  'glass-dialog-basic':popup('Spring launch','Rename Board'),
  'glass-dialog-stack':popup('Close Draft','Save the changes'),
  'glass-dialog-alert':popup('Empty Trash','Empty the trash?'),
  'glass-dialog-inline':popup('Share album','Share This Album'),
  'glass-accordion-basic':[click('Salah','expanded',500,'Five prayers a day'),click('Next pillar','next',500)],
  'glass-accordion-tiles':[click('Who may leave the fast?','expanded',500,'The sick and the traveller')],
  'glass-toast-basic':[click('Notify','arrival',700,'Event created'),click('Notify','stack',700,'Message sent')],
  'glass-toast-types':[click('Promise','loading',550,'Uploading photos'),{kind:'wait',label:'result',wait:0,timeout:6000,expectText:'Photos uploaded'}],
  'glass-toast-custom':[click('New message','arrival',700,'Hollis Grant')],
  'glass-date-reel-basic':[click('Monday, 9:00','next-monday',900)],
  'glass-sweep-basic':sweep('Pay now','Back to the order').map((s,i)=>i===0?layeredLabel(s):s),
  'glass-sweep-options':[click('Left','direction-left',250),click('Green','palette-green',250),...sweep('Play','Page two')],
};
Object.assign(recipes,publicBadgeRecipes,expanded?hiddenDemoRecipes:{});
const recipeAudit={...publicBadgeAudit,...hiddenDemoAudit};
if(expanded)recipes['glass-button-link']=recipes['glass-button-link'].map(s=>({...s,expectLocation:{path:'/docs',heading:'Introduction'}}));
const plan = {
  pin, contentSha256:sha(committed(contentFile)), docPageSha256:sha(docSource),
  counts:{pages:25,components:21,guides:4,sourceInstances:55,sourceUnique:54,
    publicInstances:publicInstances.length,publicUnique:new Set(publicInstances.map(v=>v.id)).size,
    hiddenInstances:instances.length-publicInstances.length},
  visibility: expanded ? 'expanded isolated build (not shipped site)' : 'canonical public visibility',
  expanded, viewports, themes, assetMode,
  pages: inventory.map(p=>({...p,variants:p.variants.map(v=>({...v,
    interactionRecipe:recipes[v.id]?.map(s=>s.label)??[],
    desktopHoverRecipe:badgeDesktopHoverRecipes[v.id]?.map(s=>s.label)??[],
    recipeAudit:recipeAudit[v.id]??null,
  }))})),
};
if (arg('--plan')) {
  console.log(JSON.stringify(plan,null,2));
  process.exit(0);
}
if (!!arg('--site')===!!arg('--origin') || !arg('--out')) throw Error('Supply exactly one --site/--origin and a new --out directory.');
if (!selected.some(p=>wanted(p).length||!arg('--demo'))) throw Error('Requested demo is hidden; use an explicitly expanded isolated build.');
const out = resolve(arg('--out'));
const site = arg('--site') ? realpathSync(resolve(arg('--site'))) : null;
const chrome = arg('--chrome',process.env.CHROME_PATH) ?? [
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome','/usr/bin/chromium',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find(existsSync);
if (!chrome || !existsSync(chrome)) throw Error('Specify installed Chrome with --chrome.');
if (site && (!existsSync(join(site,'index.html')) || !existsSync(join(site,'docs.html'))))
  throw Error('Expected the already-built pinned .output/public (index.html and docs.html).');
function inside(parent,child) {
  const r=relative(parent,child);
  return r===''||(!r.startsWith('..')&&!isAbsolute(r));
}
if (inside(upstream,out) || (site&&inside(site,out))) throw Error('Output must not be inside upstream/build.');
mkdirSync(dirname(out),{recursive:true});
const fs = statfsSync(dirname(out));
const free = Number(fs.bavail)*Number(fs.bsize);
if (free < (maxMiB + 512)*1024*1024) throw Error('Insufficient free space for capture cap + 512 MiB browser scratch; choose another drive.');
mkdirSync(out); // fail if it already exists; never overwrite evidence.
const profile = mkdtempSync(join(out,'chrome-profile-'));
const report = {
  ...plan, status:'incomplete', startedUtc:new Date().toISOString(),
  captureScope:'Actual browser viewport PNGs and observed DOM/interaction evidence; never Flutter parity or performance.',
  provenance:site?'Caller-supplied static build; exact demo Code text checked against pin, build tree hashed; upstream source verification does not prove every built module matches.':
    'Caller-supplied loopback dev server; exact demo Code text checked against pin, server provenance caller-attested.',
  sourceCheckout:upstream, site, chrome, captures:[], routes:[], errors:[], external:{}, networkFailures:[],
  selected:selected.map(p=>p.slug), maxMiB, bytes:0,
};
let server, proc, cdp, origin, log='', context={}, transient=null;
const deadline = Date.now()+seconds*1000;
const pause = ms=>new Promise(r=>setTimeout(r,ms));
const remaining = ()=>Math.max(0,deadline-Date.now());
function checkpoint() {
  writeFileSync(join(out,'manifest.json'),JSON.stringify(report,null,2)+'\n');
  writeFileSync(join(out,'chrome.log'),log);
}
const note = (kind,error)=>{report.errors.push({...context,kind,message:String(error)}); checkpoint();};
async function until(label,fn,ms=8000) {
  const end=Math.min(deadline,Date.now()+ms);
  let last;
  while(Date.now()<end) {
    try {const r=await fn();if(r)return r;} catch(e){last=e;}
    await pause(100);
  }
  throw Error('Timeout '+label+(last?': '+last.message:''));
}
const mime={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8',
  '.mjs':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json',
  '.svg':'image/svg+xml','.png':'image/png','.jpg':'image/jpeg','.jpeg':'image/jpeg',
  '.webp':'image/webp','.woff2':'font/woff2','.woff':'font/woff','.ttf':'font/ttf',
  '.wasm':'application/wasm','.txt':'text/plain; charset=utf-8','.md':'text/markdown; charset=utf-8',
  '.ico':'image/x-icon','.avif':'image/avif'};
function buildDigest(dir) {
  const entries=[];
  function visit(folder) {
    for (const entry of readdirSync(folder,{withFileTypes:true}).sort((a,b)=>a.name.localeCompare(b.name))) {
      const p=join(folder,entry.name);
      if (entry.isSymbolicLink()) throw Error('Unexpected symlink in build: '+p);
      if (entry.isDirectory()) visit(p);
      else if(entry.isFile()) entries.push([relative(dir,p).replaceAll('\\','/'),statSync(p).size,sha(readFileSync(p))]);
    }
  }
  visit(dir);
  return {files:entries.length,bytes:entries.reduce((s,e)=>s+e[1],0),sha256:sha(JSON.stringify(entries))};
}
class CDP {
  constructor(url,onEvent) {
    this.ws=new WebSocket(url); this.pending=new Map();this.seq=0;
    this.ready=new Promise((ok,fail)=>{
      const timer=setTimeout(()=>fail(Error('CDP open timeout')),10000);
      this.ws.addEventListener('open',()=>{clearTimeout(timer);ok();},{once:true});
      this.ws.addEventListener('error',()=>{clearTimeout(timer);fail(Error('CDP connection failed'));},{once:true});
    });
    this.ws.addEventListener('message',event=>{
      try {
        const m=JSON.parse(String(event.data));
        if(m.id!==undefined) {
          const p=this.pending.get(m.id);if(!p)return;
          this.pending.delete(m.id);clearTimeout(p.timer);
          if(m.error)p.fail(Error(m.error.message));else p.ok(m.result);
        }else Promise.resolve(onEvent(m)).catch(e=>report.errors.push({...context,kind:'event',message:String(e)}));
      }catch(e){report.errors.push({...context,kind:'cdp-message',message:String(e)});}
    });
    this.ws.addEventListener('close',()=>{
      for(const p of this.pending.values()){clearTimeout(p.timer);p.fail(Error('CDP closed'));}
      this.pending.clear();
    });
  }
  async send(method,params={},limit=15000,cleanup=false) {
    await this.ready;
    // Release an owned pointer/browser even after the capture deadline.
    // No measurement, navigation or screenshot receives this allowance.
    const timeout=cleanup?limit:Math.min(limit,remaining());
    if(timeout<=0)throw Error('Capture deadline exceeded');
    return new Promise((ok,fail)=>{
      const id=++this.seq;
      const timer=setTimeout(()=>{this.pending.delete(id);fail(Error('CDP timeout: '+method));},timeout);
      this.pending.set(id,{ok,fail,timer});
      try{this.ws.send(JSON.stringify({id,method,params}));}catch(e){clearTimeout(timer);this.pending.delete(id);fail(e);}
    });
  }
  close(){this.ws.close();}
}
async function evaluate(fn,...args) {
  const r=await cdp.send('Runtime.evaluate',{expression:'('+fn.toString()+')('+args.map(a=>JSON.stringify(a)).join(',')+')',
    returnByValue:true,awaitPromise:true,userGesture:false});
  if(r.exceptionDetails)throw Error(r.exceptionDetails.exception?.description??r.exceptionDetails.text);
  return r.result.value;
}
// DOM inspection only. Actual input is dispatched through CDP, not element.click,
// React state injection, fake pixels, virtual timers or direct engine calls.
function previewInfo(id,action='inspect',query=null) {
  const visible=e=>{const r=e.getBoundingClientRect(),s=getComputedStyle(e);return r.width>0&&r.height>0&&s.visibility!=='hidden'&&s.display!=='none';};
  const rect=e=>{const r=e.getBoundingClientRect();return{x:r.x,y:r.y,w:r.width,h:r.height};};
  const inViewport=e=>{const r=rect(e);return visible(e)&&r.x+r.w>0&&r.y+r.h>0&&r.x<innerWidth&&r.y<innerHeight;};
  const name=e=>(e.getAttribute('aria-label')||
    (e.getAttribute('aria-labelledby')||'').split(/\s+/).filter(Boolean).map(id=>document.getElementById(id)?.innerText||'').join(' ')||
    [...(e.labels??[])].map(l=>l.innerText).join(' ')||
    (e.id?[...document.querySelectorAll('label')].filter(l=>l.htmlFor===e.id).map(l=>l.innerText).join(' '):'')||
    e.innerText||e.getAttribute('placeholder')||e.textContent||'').replace(/\s+/g,' ').trim();
  const root=[...document.querySelectorAll('main [data-slot="tabs"]')].filter(e=>
    e.querySelector(':scope > div:first-child > span')?.textContent.trim()===id+'.tsx');
  if(root.length!==1)return {count:root.length};
  const r=root[0],stage=r.querySelector(':scope > [data-slot="tabs-content"] > .bg-stage');
  if(!stage)return{count:1,stage:false};
  if(action==='scroll') {r.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'});return true;}
  if(action==='scroll-stage') {window.scrollTo({top:stage.getBoundingClientRect().top+scrollY+query-76,behavior:'instant'});return true;}
  if(action==='code')return r.querySelector(':scope > [data-slot="tabs-content"][data-state="active"] pre code')?.textContent??null;
  if(action==='witness'){
    // Scope to the actual preview and live overlay roots, not unrelated
    // docs prose or the hidden Code panel. This is DOM evidence, not OCR.
    const regions=[stage,...document.querySelectorAll('[role="dialog"],[role="alertdialog"],dialog[open],[role="menu"],[role="listbox"],[data-glass-toast]')];
    return regions.filter(inViewport).some(e=>e.innerText?.replace(/\s+/g,' ').includes(query));
  }
  if(action==='state'){
    const matches=[...stage.querySelectorAll(query.css)].filter(e=>visible(e)&&(!query.name||name(e)===query.name));
    if(matches.length!==1)return false;
    const e=matches[0];
    if(query.nativeRangeValue!==undefined&&(!(e instanceof HTMLInputElement)||e.type!=='range'||e.value!==query.nativeRangeValue))return false;
    if(query.attributes)return Object.entries(query.attributes).every(([k,v])=>e.getAttribute(k)===v);
    const actual=e.getAttribute(query.attribute)??(query.attribute==='aria-checked'&&typeof e.checked==='boolean'?String(e.checked):null);
    return actual===query.value;
  }
  if(action==='target'){
    const scope=query.chrome?r:stage;
    const candidates=[...scope.querySelectorAll(query.css??'button,[role="button"],[role="radio"],[role="tab"],[role="option"],[role="combobox"],[role="menuitem"],a[href]')]
      .filter(e=>!query.name||[query.name,query.alternateName].filter(Boolean).some(n=>name(e)===n||e.innerText?.replace(/\s+/g,' ').trim()===n));
    const usable=candidates.filter(e=>visible(e)&&!e.matches(':disabled,[aria-disabled="true"]'));
    if(usable.length!==1)return{count:usable.length,candidates:candidates.map(e=>e.getAttribute('aria-label')||e.textContent?.trim()).slice(0,10)};
    const e=usable[0];
    let b=e.getBoundingClientRect();
    if(query.chrome||b.y+b.height/2<76||b.y+b.height/2>innerHeight-8){
      e.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'});
      b=e.getBoundingClientRect();
    }
    const x=b.x+b.width/2,y=b.y+b.height/2,hit=document.elementFromPoint(x,y);
    if(!hit||!(hit===e||e.contains(hit)))return{count:1,blocked:true,hit:hit?.outerHTML.slice(0,200)};
    return{count:1,x,y,rect:rect(e),label:name(e),tag:e.tagName,
      track:query.track?rect(stage.querySelector(query.track)):null};
  }
  const hosts=[...stage.querySelectorAll('[data-glass-host]')].filter(inViewport);
  const canvases=[...stage.querySelectorAll('canvas')].filter(inViewport);
  const b=rect(stage);
  // Real layout observation: intersect the stage with the viewport, its
  // overflow-clipping ancestors, and the actual fixed/sticky header.
  let clip={left:0,top:0,right:innerWidth,bottom:innerHeight};
  for(let e=stage.parentElement;e;e=e.parentElement){
    const style=getComputedStyle(e),r=e.getBoundingClientRect();
    if(/^(hidden|clip|auto|scroll)$/.test(style.overflowX)){
      clip.left=Math.max(clip.left,r.left);clip.right=Math.min(clip.right,r.right);
    }
    if(/^(hidden|clip|auto|scroll)$/.test(style.overflowY)){
      clip.top=Math.max(clip.top,r.top);clip.bottom=Math.min(clip.bottom,r.bottom);
    }
  }
  for(const h of document.querySelectorAll('header')){
    const r=h.getBoundingClientRect(),s=getComputedStyle(h);
    if((s.position==='fixed'||s.position==='sticky')&&r.top<=1&&r.bottom>0&&r.left<=b.x&&r.right>=b.x+b.w)
      clip.top=Math.max(clip.top,r.bottom);
  }
  const fraction=Math.max(0,Math.min(b.x+b.w,clip.right)-Math.max(b.x,clip.left))*
    Math.max(0,Math.min(b.y+b.h,clip.bottom)-Math.max(b.y,clip.top))/(b.w*b.h);
  const controls=[...stage.querySelectorAll('button,input,[role="button"],[role="slider"],[role="checkbox"],[role="switch"],[role="radio"],[role="combobox"]')].filter(visible).slice(0,80).map(e=>({
    name:name(e).slice(0,160),
    role:e.getAttribute('role')||e.tagName,tag:e.tagName,inputType:e instanceof HTMLInputElement?e.type:null,
    ariaValueNow:e.getAttribute('aria-valuenow'),checked:e.getAttribute('aria-checked'), expanded:e.getAttribute('aria-expanded'),
    state:e.getAttribute('data-state'), value:e.value??e.getAttribute('aria-valuenow'), valueText:e.getAttribute('aria-valuetext'), rect:rect(e),
  }));
  return {count:1,stage:true,rect:b,root:rect(r),scrollY,viewport:{width:innerWidth,height:innerHeight},
    t:performance.now(),theme:document.documentElement.dataset.theme,clip,visibleFraction:fraction,
    hosts:hosts.length,ready:hosts.filter(e=>e.hasAttribute('data-glass-ready')).length,
    canvases:canvases.map(c=>({width:c.width,height:c.height,rect:rect(c)})),controls,
    previewActive:stage.closest('[data-slot="tabs-content"]')?.getAttribute('data-state')==='active',
    active:r.querySelector(':scope > [data-slot="tabs-content"][data-state="active"]')?.getAttribute('id'),
    text:stage.innerText.slice(0,3000),font:getComputedStyle(stage).fontFamily,
    animations:stage.getAnimations({subtree:true}).map(a=>({time:a.currentTime,state:a.playState})).slice(0,30),
    overlay:{sweep:!!document.querySelector('html[data-sweep]'),band:!!document.querySelector('canvas[data-sweep-band]'),
      gather:!!document.querySelector('[data-glass-gather]'),
      dialogs:[...document.querySelectorAll('[role="dialog"],[role="alertdialog"],dialog[open],[role="menu"],[role="listbox"],[role="status"],[role="alert"]')].filter(visible).map(e=>({role:e.getAttribute('role')||e.tagName,text:e.innerText.slice(0,500),rect:rect(e)})).slice(0,30)}};
}
async function snapshot(name,meta={}) {
  // Idle observations are inexpensive and independent of the transient
  // interaction path. They bracket actual layout, not matched source pixels.
  const idle=meta.phase==='idle'&&context.demo;
  const stageBefore=idle?await evaluate(previewInfo,context.demo):null;
  const before=await evaluate(()=>({url:location.href,scrollY,theme:document.documentElement.dataset.theme,
    viewport:{w:innerWidth,h:innerHeight,dpr:devicePixelRatio},t:performance.now(),
    fonts:[...document.fonts].map(f=>({family:f.family,status:f.status})),
    focus:document.activeElement?.getAttribute('aria-label')||document.activeElement?.textContent?.trim().slice(0,120)}));
  // Use Chrome's lossless PNG speed option. The default encoder can consume
  // much of a transient success/wave window on this software-rendered host.
  // Keep physical viewport dimensions, DPR and the before/after witness.
  const capture=await cdp.send('Page.captureScreenshot',{format:'png',fromSurface:true,captureBeyondViewport:false,optimizeForSpeed:true},45000);
  const bytes=Buffer.from(capture.data,'base64');
  if(bytes.subarray(0,8).toString('hex')!=='89504e470d0a1a0a')throw Error('Invalid PNG');
  if(report.bytes+bytes.length>maxMiB*1024*1024)throw Error('Screenshot byte cap exceeded');
  const file=name+'.png';
  writeFileSync(join(out,file),bytes,{flag:'wx'});
  report.bytes+=bytes.length;
  const after=await evaluate(()=>({t:performance.now(),url:location.href,scrollY}));
  const shot={...context,...meta,file,sha256:sha(bytes),bytes:bytes.length,
    pixelWidth:bytes.readUInt32BE(16),pixelHeight:bytes.readUInt32BE(20),before,after};
  if(idle){
    const stageAfter=await evaluate(previewInfo,context.demo);
    const observation=s=>s.stage&&s.previewActive?{
      t:s.t,rect:s.rect,theme:s.theme,visibleFraction:s.visibleFraction,clipped:s.visibleFraction!==1,
      clip:s.clip,phase:'idle',engineMarker:{hosts:s.hosts,ready:s.ready,canvases:s.canvases.length},
      rendererReady:null,sourceFrameSha256:null,renderer:null,
      witness:{controls:s.controls,text:s.text}
    }:{};
    shot.stageEvidence={scope:'demo-stage',page:context.page,demo:context.demo,
      asset:demos.get(context.demo).path,assetSha256:demos.get(context.demo).sha256,
      before:observation(stageBefore),after:observation(stageAfter),
      limitation:'Observed DOM stage bounds and controls only; no equivalent source, renderer, or phase asserted.'};
  }
  report.captures.push(shot);checkpoint();return shot;
}
async function armTransient(id, queries) {
  if(transient)throw Error('Previous transient recorder still active');
  transient=new TransientFrames(cdp,evaluate,previewInfo,id,queries);
  await transient.start();
}
async function finishTransient(ms) {
  const recorder=transient;
  if(!recorder)throw Error('Missing transient recorder');
  try {
    // Normal wall time, no animation/timer overrides. Retain frames while
    // the page progresses; never wait for a gather PNG before watching wave.
    await pause(Math.min(ms,remaining()));
    await recorder.stop();
    const file=context.viewport+'-'+context.theme+'-'+context.page+'-'+context.demo+'-transient-trace.json';
    const data=Buffer.from(JSON.stringify({queries:recorder.queries,trace:recorder.trace,
      frames:recorder.frames.map(f=>({metadata:f.metadata,sessionId:f.sessionId,
        width:f.width,height:f.height,sha256:sha(f.bytes)})),droppedFrames:recorder.dropped},null,2)+'\n');
    writeFileSync(join(out,file),data,{flag:'wx'});
    recorder.traceFile={file,sha256:sha(data)};
    (report.transientTraces??=[]).push({...context,...recorder.traceFile});
    checkpoint();
    return recorder;
  }finally{transient=null;}
}
function transientSnapshot(recorder,name,label,step) {
  const v=viewports.find(x=>x.name===context.viewport);
  const samples=recorder.trace.samples;
  const selection=selectTransientFrame(recorder.frames,samples,label,v.width*v.dpr,v.height*v.dpr);
  if(!selection||recorder.trace.overflow)throw Error('No full-DPR timestamp-bracketed transient frame: '+JSON.stringify({
    label,frames:recorder.frames.length,dropped:recorder.dropped,dimensions:[...new Set(recorder.frames.map(f=>f.width+'x'+f.height))],
    stateSamples:samples.filter(s=>s.states[label]).length,overflow:recorder.trace.overflow,
    firstFrame:recorder.frames[0]?.metadata.timestamp,firstSample:samples[0]?.epoch}));
  const {frame,before,after,epoch}=selection;
  // Find the actual DOM observation at the start of this contiguous state
  // interval, never construct a success object from the expected values.
  let n=samples.indexOf(before);
  while(n>0&&samples[n-1].states[label])n--;
  const dom=samples[n].dom;
  if(!dom?.stage)throw Error('Missing actual transient DOM observation '+label);
  const bytes=frame.bytes,file=name+'.png';
  if(report.bytes+bytes.length>maxMiB*1024*1024)throw Error('Screenshot byte cap exceeded');
  writeFileSync(join(out,file),bytes,{flag:'wx'});
  report.bytes+=bytes.length;
  const shot={...context,phase:label,dom,step,file,sha256:sha(bytes),bytes:bytes.length,
    pixelWidth:frame.width,pixelHeight:frame.height,before,after,
    screencast:{epoch,metadata:frame.metadata,sessionId:frame.sessionId,label,
      retainedFrames:recorder.frames.length,droppedFrames:recorder.dropped,
      trace:recorder.traceFile,
      stateStart:samples[n],query:recorder.queries[label],
      scope:'Actual CDP compositor PNG with bracketing DOM observations; not a shader/nonfallback or exact phase oracle.'}};
  report.captures.push(shot);checkpoint();return shot;
}
let mobile=false;
async function pointer(kind,p,cleanup=false) {
  if(mobile) {
    const map={down:'touchStart',move:'touchMove',up:'touchEnd'};
    await cdp.send('Input.dispatchTouchEvent',{type:map[kind],touchPoints:kind==='up'?[]:[{x:p.x,y:p.y,id:1}]},kind==='up'?30000:15000,cleanup);
  } else {
    const map={down:'mousePressed',move:'mouseMoved',up:'mouseReleased'};
    await cdp.send('Input.dispatchMouseEvent',{type:map[kind],x:p.x,y:p.y,
      button:kind==='move'?'none':'left',buttons:kind==='up'?0:kind==='down'?1:p.held?1:0,
      clickCount:kind==='move'?0:1},kind==='up'?30000:15000,cleanup);
  }
}
async function tap(p) {
  if(!mobile)await pointer('move',p);
  await pointer('down',p);
  try{await pause(30);}finally{await pointer('up',p,true);}
}
async function target(id,query) {
  const p=await evaluate(previewInfo,id,'target',query);
  if(p.count!==1||p.blocked)throw Error('Target missing, ambiguous, or occluded: '+JSON.stringify({query,p}));
  return p;
}
async function pressKey(key) {
  const code={Escape:27,ArrowRight:39,ArrowLeft:37,ArrowDown:40,ArrowUp:38,Enter:13,Tab:9}[key];
  if(!code)throw Error('Unplanned key '+key);
  await cdp.send('Input.dispatchKeyEvent',{type:'rawKeyDown',key,code:key,windowsVirtualKeyCode:code,nativeVirtualKeyCode:code});
  await cdp.send('Input.dispatchKeyEvent',{type:'keyUp',key,code:key,windowsVirtualKeyCode:code,nativeVirtualKeyCode:code});
}
async function verifyDemo(id) {
  // Exact source check also proves hydrated Code/Preview tab interaction.
  await evaluate(previewInfo,id,'scroll');
  await tap(await target(id,{css:':scope > div:first-child [data-slot="tabs-trigger"][data-state="inactive"]',chrome:true}));
  const actual=await until('Code text '+id,()=>evaluate(previewInfo,id,'code'));
  if(normalized(actual)!==demos.get(id).source)throw Error('Code text differs from pinned demo '+id);
  await tap(await target(id,{css:':scope > div:first-child [data-slot="tabs-trigger"][data-state="inactive"]',chrome:true}));
  await until('Preview active '+id,async()=>{const r=await evaluate(previewInfo,id);return r.stage&&r.previewActive;});
  return sha(normalized(actual));
}
function visibleFraction(info) {
  const r=info.rect,v=info.viewport;
  return Math.max(0,Math.min(r.x+r.w,v.width)-Math.max(0,r.x))*Math.max(0,Math.min(r.y+r.h,v.height)-Math.max(76,r.y))/(r.w*r.h);
}
async function baseline(id,prefix) {
  await evaluate(previewInfo,id,'scroll');
  await pause(650);
  let info=await evaluate(previewInfo,id);
  if(!info.stage)throw Error('No active stage');
  // Bounded wait for the engine's actual first-frame marker when the
  // visible preview uses it. Do not hide fallback or invent a ready flag.
  if(info.hosts && info.ready!==info.hosts){
    try{
      info=await until('visible glass hosts ready '+id,async()=>{
        const current=await evaluate(previewInfo,id);
        return current.hosts&&current.ready===current.hosts?current:null;
      },2500);
    }catch{
      info=await evaluate(previewInfo,id);
    }
  }
  // Data-glass-ready is evidence of shared engine output, not a universal
  // marker for Date Reel or the independent Slider/Switch/Checkbox renderer.
  const status=info.hosts?info.ready===info.hosts?'all visible hosts ready':'some visible hosts not ready':
    info.canvases.length?'canvas present; independent renderer unverified':'no engine marker (may be intentional)';
  await snapshot(prefix+'-idle',{phase:'idle',dom:info,engineObservation:status,stageVisibleFraction:visibleFraction(info)});
  if(visibleFraction(info)<.95&&info.rect.h>info.viewport.height-100){
    const stride=info.viewport.height-120;
    const n=Math.min(8,Math.ceil(info.rect.h/stride));
    for(let i=0;i<n;i++){
      await evaluate(previewInfo,id,'scroll-stage',Math.min(i*stride,Math.max(0,info.rect.h-stride)));
      await pause(300);info=await evaluate(previewInfo,id);
      await snapshot(prefix+'-tile-'+i,{phase:'idle-tile',dom:info,stageVisibleFraction:visibleFraction(info)});
    }
    await evaluate(previewInfo,id,'scroll');await pause(300);
  }
}
async function interact(id,prefix) {
  if(arg('--static-only')||!recipes[id])return {status:'not-attempted',classification:!arg('--static-only')&&recipeAudit[id]?.classification==='passive'?'static':'unverified',reason:arg('--static-only')?'static-only':recipeAudit[id]?.note??'no audited interaction recipe'};
  const results=[];
  const steps=[...recipes[id],...(!mobile?(badgeDesktopHoverRecipes[id]??[]):[])];
  const cast=!!arg('--transient-cast');
  // These short-lived sequences must be observed concurrently with frame
  // delivery, not by waiting for synchronous PNG encodes between actions.
  if(cast&&['glass-sweep-basic','glass-toast-types'].includes(id)){
    const queries=id==='glass-sweep-basic'?{
      gather:{selector:'canvas[data-glass-gather]'},
      'wave-observed':{selector:'html[data-sweep] canvas[data-sweep-band]'},
      'wave-settled':{text:steps[2].expectText},
    }:{loading:{text:steps[0].expectText},result:{text:steps[1].expectText}};
    try{
      const p=await target(id,steps[0]);
      await armTransient(id,queries);
      const initial=await transient.samples();
      if(Object.values(initial[0]?.states??{}).some(Boolean))throw Error('Transient state already present before input');
      await tap(p);
      const recorder=await finishTransient(id==='glass-sweep-basic'?9500:5000);
      for(let i=0;i<steps.length;i++){
        const s=steps[i],step={label:s.label,kind:s.kind,target:i===0?p:undefined,expectText:s.expectText};
        try{
          step.capture=transientSnapshot(recorder,prefix+'-interaction-'+i,s.label,step).file;
          step.witness=true;step.stateBefore=true;step.stateAfter=true;step.status='witness-observed';
        }catch(e){step.status='blocked';step.error=String(e);}
        results.push(step);
      }
      return{status:results.every(s=>s.status==='witness-observed')?'recorded':'partial',steps:results};
    }catch(e){return{status:'partial',steps:[{label:'transient-sequence',status:'blocked',error:String(e)}]};}
    finally{if(transient){try{await transient.stop();}finally{transient=null;}}}
  }
  for(let i=0;i<steps.length;i++){
    const s=steps[i],t=performance.now(),step={label:s.label,kind:s.kind};
    let pressed=null;
    try{
      if(s.kind==='click') {
        step.target=await target(id,s);await tap(step.target);await pause(s.wait);
      }else if(s.kind==='hover'){
        if(mobile)throw Error('Mouse hover is desktop-only');
        step.target=await target(id,s);await pointer('move',step.target);await pause(s.wait);
      }else if(s.kind==='hold'){
        step.target=await target(id,s);if(!mobile)await pointer('move',step.target);
        await pointer('down',step.target);pressed=step.target;await pause(s.wait);
      }else if(s.kind==='key'){await pressKey(s.key);await pause(s.wait);}
      else if(s.kind==='type'){await cdp.send('Input.insertText',{text:s.text});await pause(s.wait);}
      else if(s.kind==='wait')await pause(s.wait);
      else if(s.kind==='observe'){
        await until(s.selector,()=>evaluate(css=>[...document.querySelectorAll(css)].some(e=>{
          const r=e.getBoundingClientRect();return r.width>0&&r.height>0&&getComputedStyle(e).visibility!=='hidden';
        }),s.selector),s.timeout);
        await pause(110);
      }else if(s.kind==='drag'){
        const p=step.target=await target(id,s);
        if(!p.track)throw Error('Missing track');
        // Pinned Slide uses travel=W-h, not the animated thumb's rendered
        // width. The initial mobile compact capture stopped at 86%, below
        // the actual .9 release threshold. Cross the true endpoint while
        // retaining a separate in-flight held observation before commit.
        const end={x:s.slideTravel?Math.min(p.track.x+p.track.w-1,p.x+p.track.w-p.track.h+2):s.endFraction!=null?p.track.x+p.track.w*s.endFraction:p.track.x+p.track.w-p.rect.w/2-4,y:p.y};
        await pointer('down',p);pressed=p;
        for(let j=1;j<=12;j++){
          const q={x:p.x+(end.x-p.x)*j/12,y:p.y,held:true};
          await pointer('move',q);pressed=q;await pause(24);
          if(s.slideTravel&&j===8){
            const held=await evaluate(previewInfo,id);
            const sliders=held.controls?.filter(c=>c.role==='slider')??[];
            const value=Number(sliders[0]?.value);
            if(sliders.length!==1||sliders[0].state!=='idle'||!(value>0&&value<90))throw Error('Missing actual in-flight slide displacement');
            step.heldCapture=(await snapshot(prefix+'-interaction-'+i+'-held',{phase:s.label+'-held',dom:held})).file;
          }
        }
        if(!s.slideTravel)await snapshot(prefix+'-interaction-'+i+'-held',{phase:s.label+'-held',dom:await evaluate(previewInfo,id)});
        if(cast&&s.slideTravel){
          await armTransient(id,{success:{state:steps[i+1].expectState}});
          const initial=await transient.samples();
          if(initial[0]?.states.success!==false)throw Error('Slide success was not absent before release');
        }
        await pointer('up',pressed);pressed=null;
        // Keep the live release observation for stateful drags, including
        // failures in the later stable-state predicate. This is diagnostic
        // DOM evidence only, not a substitute for the before/after PNG gate.
        if(s.expectState)step.releaseObservation=await evaluate(previewInfo,id);
        if(s.slideTravel){
          // Preserve the actual held frame and completed trusted release.
          // Do not spend a second full PNG capture after release before
          // sampling success: the pinned demo resets after 2600ms. The
          // following success step still requires the exact live state,
          // value 100 and correct value text before AND after its PNG.
          if(!step.heldCapture)throw Error('Missing held slide frame');
          step.capture=step.heldCapture;step.releaseObserved=true;
          step.elapsedMs=performance.now()-t;step.status='input-and-frame-recorded';
          results.push(step);continue;
        }
        await pause(s.wait);
      }else throw Error('Unknown trusted action kind '+s.kind);
      if(cast&&transient&&s.label==='success'&&s.expectState){
        const recorder=await finishTransient(6500);
        step.expectState=s.expectState;
        step.capture=transientSnapshot(recorder,prefix+'-interaction-'+i,s.label,step).file;
        step.stateBefore=true;step.stateAfter=true;step.witness=true;
        step.elapsedMs=performance.now()-t;step.status='witness-observed';
        results.push(step);continue;
      }
      if(s.expectState)step.expectState=s.expectState;
      if(s.expectState&&s.timeout)await until('actual stable state '+s.label,async()=>{
        if(!await evaluate(previewInfo,id,'state',s.expectState))return false;
        await pause(100);
        return await evaluate(previewInfo,id,'state',s.expectState);
      },s.timeout);
      if(s.expectText&&s.timeout)await until('actual text '+s.label,()=>evaluate(previewInfo,id,'witness',s.expectText),s.timeout);
      if(s.expectLocation)await until('actual local destination',()=>evaluate((origin,query)=>location.origin===origin&&location.pathname.replace(/\/$/,'')===query.path&&document.readyState==='complete'&&[...document.querySelectorAll('main h1')].some(e=>e.innerText.trim()===query.heading),origin,s.expectLocation),15000);
      const dom=await evaluate(previewInfo,id);
      step.elapsedMs=performance.now()-t;
      step.expectText=s.expectText;
      // Scoped DOM witnesses, not unrelated docs prose or hidden source.
      if(s.expectText){
        step.witness=await evaluate(previewInfo,id,'witness',s.expectText);
      }
      if(s.expectState){step.expectState=s.expectState;step.stateBefore=await evaluate(previewInfo,id,'state',s.expectState);step.witness=step.stateBefore;}
      if(s.expectLocation)step.witness=true;
      if(s.kind==='observe')step.witness=!!dom.overlay?.band;
      step.capture=(await snapshot(prefix+'-interaction-'+i,{phase:s.label,dom,step})).file;
      if(s.expectState){step.stateAfter=await evaluate(previewInfo,id,'state',s.expectState);step.witness=step.stateBefore&&step.stateAfter;}
      if(step.witness===false)throw Error('Missing scoped interaction witness: '+(s.expectText??JSON.stringify(s.expectState)));
      step.status=step.witness===true?'witness-observed':'input-and-frame-recorded';
      results.push(step);
    }catch(e){
      if(s.expectState&&remaining()>1000){
        try{step.failureObservation=await evaluate(previewInfo,id);}catch(observationError){step.observationError=String(observationError);}
      }
      step.status='blocked';step.error=String(e);results.push(step);
      if(transient){try{await transient.stop();}catch(e){note('transient-cleanup',e);}finally{transient=null;}}
      return{status:'partial',steps:results};
    }finally{
      if(pressed)try{await pointer('up',pressed,true);}catch(e){note('pointer-release',e);}
    }
  }
  return{status:'recorded',steps:results};
}
async function nav(page,theme) {
  const url=origin+page.route;
  const result=await cdp.send('Page.navigate',{url});
  if(result.errorText)throw Error(result.errorText);
  await until('route '+page.slug,()=>evaluate((path,title,theme)=>{
    return location.pathname.replace(/\/$/,'')===path&&document.readyState==='complete'&&
      [...document.querySelectorAll('main h1')].some(h=>h.innerText.trim().startsWith(title))&&document.documentElement.dataset.theme===theme;
  },page.route,page.title,theme),20000);
  await evaluate(()=>document.fonts.ready.then(()=>true));
  await pause(500);
  const seen=await evaluate(()=>[...document.querySelectorAll('main [data-slot="tabs"] > div:first-child > span')]
    .map(e=>e.textContent.trim()).filter(s=>s.endsWith('.tsx')).map(s=>s.slice(0,-4)));
  const expected=page.variants.filter(v=>expanded||v.publicVisible).map(v=>v.id);
  if(JSON.stringify(seen)!==JSON.stringify(expected))throw Error('Live preview inventory differs: '+JSON.stringify({expected,seen}));
  return seen;
}
async function guideSections(prefix,rec) {
  const headings=await evaluate(()=>[...document.querySelectorAll('main article h2')]
    .map((h,index)=>({index,id:h.id,title:h.innerText.trim()})));
  // Keep this bounded. The guide's live tile grid remains part of the real
  // page, not isolated fake markup or a tall synthetic screenshot.
  rec.guideHeadingCount=headings.length;
  rec.guideSections=[];
  for(const heading of headings.slice(0,16)){
    await evaluate(index=>{
      const h=document.querySelectorAll('main article h2')[index];
      if(!h)throw Error('Guide heading disappeared');
      h.scrollIntoView({block:'start',inline:'nearest',behavior:'instant'});
      window.scrollBy({top:-86,behavior:'instant'});
    },heading.index);
    await pause(450);
    const shot=await snapshot(prefix+'-section-'+heading.index,{phase:'guide-section',heading});
    rec.guideSections.push({heading,file:shot.file});
  }
}
try {
  if(site){
    report.build=buildDigest(site);
    server=createServer((req,res)=>{
      try{
        if(!['GET','HEAD'].includes(req.method)){res.writeHead(405).end();return;}
        const path=decodeURIComponent(new URL(req.url,'http://127.0.0.1').pathname);
        const candidate=resolve(site,'.'+path);
        if(!inside(site,candidate)){res.writeHead(403).end();return;}
        const choices=path.endsWith('/')?[join(candidate,'index.html'),...(path==='/'?[]:[candidate+'.html'])]:
          [candidate,candidate+'.html',join(candidate,'index.html')];
        const file=choices.find(p=>existsSync(p)&&statSync(p).isFile());
        if(!file||!inside(site,realpathSync(file))){res.writeHead(404).end('Not found');return;}
        res.writeHead(200,{'Content-Type':mime[extname(file)]??'application/octet-stream','Cache-Control':'no-store'});
        if(req.method==='HEAD')res.end();else createReadStream(file).pipe(res);
      }catch(e){res.writeHead(400).end('Bad request');}
    });
    await new Promise((ok,fail)=>{server.once('error',fail);server.listen(0,'127.0.0.1',ok);});
    origin='http://127.0.0.1:'+server.address().port;
  }else{
    const u=new URL(arg('--origin'));
    if(u.protocol!=='http:'||!['127.0.0.1','localhost','[::1]'].includes(u.hostname)||
      u.username||u.password||u.pathname!=='/'||u.search||u.hash)throw Error('Use an explicit loopback HTTP origin.');
    origin=u.origin;
  }
  report.origin=origin;
  const hardware=!!arg('--hardware');
  const chromeArgs=['--headless','--remote-debugging-port=0','--remote-debugging-address=127.0.0.1',
    ...(!hardware?['--use-angle=swiftshader','--enable-unsafe-swiftshader']:[]),'--no-first-run','--no-default-browser-check',
    '--disable-background-networking','--disable-sync','--disable-extensions','--mute-audio','--lang=en-US',
    '--user-data-dir='+profile,'--disk-cache-dir='+join(profile,'cache'),'--disk-cache-size=16777216','about:blank'];
  report.browserMode=hardware?'isolated headless Chromium, default hardware requested; no hardware performance claim':
    'isolated headless Chromium, software ANGLE requested; no hardware performance claim';
  proc=spawn(chrome,chromeArgs,{stdio:['ignore','pipe','pipe'],windowsHide:true});
  report.ownedChromePid=proc.pid;
  report.ownedProfile=profile;
  proc.stdout.on('data',c=>{log=(log+c.toString()).slice(-100000);});
  proc.stderr.on('data',c=>{log=(log+c.toString()).slice(-100000);});
  proc.on('error',e=>{log+=String(e);});
  const port=await until('DevToolsActivePort',()=>{
    const file=join(profile,'DevToolsActivePort');
    if(proc.exitCode!==null)throw Error('Chrome exited '+proc.exitCode);
    if(!existsSync(file))return null;
    const p=Number(readFileSync(file,'utf8').split(/\r?\n/)[0]);return p>0?p:null;
  },15000);
  const dev='http://127.0.0.1:'+port;
  report.browser=await (await fetch(dev+'/json/version',{signal:AbortSignal.timeout(5000)})).json();
  if(hardware){
    const browser=new CDP(report.browser.webSocketDebuggerUrl,()=>{});
    try{
      const info=await browser.send('SystemInfo.getInfo');
      report.gpu=info.gpu;
      const renderer=info.gpu?.auxAttributes?.glRenderer;
      if(!renderer||/swiftshader|software|llvmpipe|warp|basic render/i.test(renderer))
        throw Error('Hardware reference requested but browser GPU renderer is not verified: '+renderer);
    }finally{browser.close();}
  }
  const targetList=await (await fetch(dev+'/json/list',{signal:AbortSignal.timeout(5000)})).json();
  const pageTarget=targetList.find(t=>t.type==='page'&&t.url==='about:blank');
  if(!pageTarget)throw Error('Missing isolated page target');
  const requests=new Map();
  async function event({method,params:p}){
    if(method==='Page.screencastFrame'){
      if(transient)await transient.event(p);
      else await cdp.send('Page.screencastFrameAck',{sessionId:p.sessionId},5000,true);
    }else if(method==='Fetch.requestPaused'){
      const url=new URL(p.request.url);
      const allow=url.origin===origin||['data:','blob:','about:'].includes(url.protocol)||
        (assetMode==='fonts'&&['fonts.googleapis.com','fonts.gstatic.com'].includes(url.hostname)&&url.protocol==='https:');
      if(url.origin!==origin&&!['data:','blob:','about:'].includes(url.protocol)){
        const k=(allow?'allowed:':'blocked:')+url.hostname;
        report.external[k]=(report.external[k]??0)+1;
      }
      await cdp.send(allow?'Fetch.continueRequest':'Fetch.failRequest',allow?{requestId:p.requestId}:{requestId:p.requestId,errorReason:'BlockedByClient'});
    }else if(method==='Network.requestWillBeSent')requests.set(p.requestId,p.request.url);
    else if(method==='Network.loadingFinished')requests.delete(p.requestId);
    else if(method==='Network.loadingFailed'){
      const url=requests.get(p.requestId);requests.delete(p.requestId);
      if(report.networkFailures.length<1000)report.networkFailures.push({...context,url,error:p.errorText,canceled:!!p.canceled,blocked:p.blockedReason});
      if(url?.startsWith(origin+'/')&&!p.canceled)report.errors.push({...context,kind:'local-network',url,message:p.errorText});
    }else if(method==='Network.responseReceived'&&p.response.url.startsWith(origin+'/')&&p.response.status>=400){
      report.errors.push({...context,kind:'local-http',url:p.response.url,message:String(p.response.status)});
    }else if(method==='Runtime.exceptionThrown'){
      report.errors.push({...context,kind:'page-exception',message:p.exceptionDetails.exception?.description??p.exceptionDetails.text});
    }else if(method==='Runtime.consoleAPICalled'&&['error','warning'].includes(p.type)){
      // Action reset intentionally logs its rejected simulated upload.
      if((report.console??=[]).length<300)report.console.push({...context,type:p.type,message:p.args.map(a=>a.value??a.description).join(' ')});
    }
  }
  cdp=new CDP(pageTarget.webSocketDebuggerUrl,event);
  for(const domain of ['Page','Runtime','Network'])await cdp.send(domain+'.enable');
  await cdp.send('Network.setCacheDisabled',{cacheDisabled:true});
  await cdp.send('Network.setBypassServiceWorker',{bypass:true});
  await cdp.send('Fetch.enable',{patterns:[{urlPattern:'*',requestStage:'Request'}]});
  await cdp.send('Emulation.setTimezoneOverride',{timezoneId:'UTC'});
  await cdp.send('Emulation.setLocaleOverride',{locale:'en-US'});
  for(const viewport of viewports){
    mobile=viewport.mobile;
    await cdp.send('Emulation.setDeviceMetricsOverride',{width:viewport.width,height:viewport.height,deviceScaleFactor:viewport.dpr,mobile,
      screenWidth:viewport.width,screenHeight:viewport.height});
    await cdp.send('Emulation.setTouchEmulationEnabled',mobile?{enabled:true,maxTouchPoints:1}:{enabled:false});
    for(const theme of themes){
      await cdp.send('Emulation.setEmulatedMedia',{features:[{name:'prefers-color-scheme',value:theme},{name:'prefers-reduced-motion',value:'no-preference'}]});
      const script=await cdp.send('Page.addScriptToEvaluateOnNewDocument',{source:'try { localStorage.setItem("liquid-glass-theme",'+JSON.stringify(theme)+'); } catch {}'});
      try{
        for(const page of selected){
          context={viewport:viewport.name,theme,page:page.slug};
          if(remaining()<=0)throw Error('Global deadline exceeded');
          const rec={...context,route:page.route,status:'running',variants:[]};report.routes.push(rec);checkpoint();
          try{
            rec.liveIds=await nav(page,theme);
            const prefix=viewport.name+'-'+theme+'-'+page.slug;
            await snapshot(prefix+'-page-top',{phase:'page-top',title:page.title});
            if(page.group==='start')await guideSections(prefix,rec);
            // Capture every actual preview instance, including the duplicate
            // group example on its second page; never invent a hidden DOM.
            for(const v of wanted(page)){
              context={viewport:viewport.name,theme,page:page.slug,demo:v.id};
              const entry={...v,status:'running'};rec.variants.push(entry);
              try{
                entry.observedCodeSha256=await verifyDemo(v.id);
                const base=prefix+'-'+v.id;
                await baseline(v.id,base);
                entry.status='captured';
                // Reload after each interaction so global toasts, overlays,
                // timers, source state cannot pollute the next demo.
                entry.interaction=await interact(v.id,base);
                if(entry.interaction.status!=='not-attempted')await nav(page,theme);
              }catch(e){entry.status='blocked';entry.error=String(e);note('preview',e);await nav(page,theme);}
              checkpoint();
            }
            rec.status=rec.variants.every(v=>v.status==='captured')?'captured':'partial';
          }catch(e){rec.status='blocked';rec.error=String(e);note('route',e);}
          checkpoint();
        }
      }finally{await cdp.send('Page.removeScriptToEvaluateOnNewDocument',{identifier:script.identifier});}
    }
  }
  const planned=selected.reduce((n,p)=>n+wanted(p).length,0)*viewports.length*themes.length;
  const captured=report.routes.flatMap(r=>r.variants).filter(v=>v.status==='captured');
  report.coverage={plannedInstances:planned,capturedInstances:captured.length,
    routesCaptured:report.routes.filter(r=>r.status==='captured').length,
    interactionsPartial:captured.filter(v=>v.interaction?.status==='partial').length,
    interactionsRecorded:captured.filter(v=>v.interaction?.status==='recorded').length,
    interactionsNotAttempted:captured.filter(v=>v.interaction?.status==='not-attempted').length};
  report.status=report.errors.length||captured.length!==planned||
    report.routes.some(r=>r.status!=='captured')||report.coverage.interactionsPartial?'partial':'capture-complete';
  if(report.status!=='capture-complete')process.exitCode=1;
}catch(e){note('fatal',e);report.status='failed';process.exitCode=1;}
finally{
  // Fatal/deadline runs must retain actual observed coverage too.
  const planned=selected.reduce((n,p)=>n+wanted(p).length,0)*viewports.length*themes.length;
  const captured=report.routes.flatMap(r=>r.variants).filter(v=>v.status==='captured');
  report.coverage={plannedInstances:planned,capturedInstances:captured.length,
    routesCaptured:report.routes.filter(r=>r.status==='captured').length,
    interactionsPartial:captured.filter(v=>v.interaction?.status==='partial').length,
    interactionsRecorded:captured.filter(v=>v.interaction?.status==='recorded').length,
    interactionsNotAttempted:captured.filter(v=>v.interaction?.status==='not-attempted').length};
  report.finishedUtc=new Date().toISOString();checkpoint();
  if(cdp){try{await cdp.send('Browser.close',{},5000,true);}catch{}cdp.close();}
  if(proc&&proc.exitCode===null){
    await Promise.race([new Promise(r=>proc.once('exit',r)),pause(2000)]);
    if(proc.exitCode===null){
      proc.kill();await Promise.race([new Promise(r=>proc.once('exit',r)),pause(2000)]);
    }
  }
  if(server){server.closeAllConnections();await new Promise(r=>server.close(r));}
  // Never delete any caller files: only this run's own profile. If Chrome
  // has not exited/Windows still locks it, preserve it and report.
  try{
    if(proc&&proc.exitCode===null&&proc.signalCode===null)throw Error('Owned Chrome exit unconfirmed; preserve profile.');
    rmSync(profile,{recursive:true,force:true,maxRetries:2,retryDelay:100});
  }
  catch(e){report.profileCleanup=String(e);report.status='failed';process.exitCode=1;checkpoint();}
  console.log(JSON.stringify({status:report.status,coverage:report.coverage,manifest:join(out,'manifest.json')}));
}
