import { spawn, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createServer } from 'node:http';
import {
  existsSync, readFileSync, statSync, mkdirSync, mkdtempSync, rmSync,
  writeFileSync, createReadStream, readdirSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, resolve, join, relative, extname, isAbsolute } from 'node:path';
import { fileURLToPath } from 'node:url';
import { inflateSync } from 'node:zlib';
import { catalogHeroAsset, assertCatalogInteractionCoverage, runCatalogInteraction, returnedTileContainsOriginalPoint } from './catalog_interactions.mjs';
import { createStableIndexTarget, catalogHeaderPresent } from './catalog_index_navigation.mjs';
import { assertHardwareRenderer, verifyFlutterRuntime } from './browser_runtime.mjs';
import { hashBuildArtifacts, RELEASE_BUILD_ARTIFACTS } from './build_artifacts.mjs';
import { validateCompiledShaderAsset } from './compiled_shader.mjs';
import { THEME_LABEL, THEME_LUMINANCE_DELTA, THEME_WITNESS_INTERVAL_MS, THEME_WITNESS_TIMEOUT_MS, THEME_WITNESS_VERSION, luminance, waitForThemeWitness } from './catalog_theme_witness.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const arg = name => {
  const i = args.indexOf(name);
  return i < 0 ? undefined : args[i + 1];
};
const build = resolve(arg('--build') ?? join(here, '../build/web'));
const sourceRoot = resolve(arg('--source-root') ?? join(here, '..'));
const sourceIdentityPath = arg('--source-identity');
const buildTreePath = arg('--build-tree');
const out = resolve(arg('--out') ?? `browser-release-smoke-${Date.now()}`);
const chrome = arg('--chrome') ?? process.env.CHROME_PATH ?? [
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome', '/usr/bin/chromium',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find(existsSync);
const seconds = Number(arg('--timeout-seconds') ?? 180);
const viewport = arg('--viewport') ?? 'all';
const scope = arg('--scope') ?? 'full';
const hardware = args.includes('--hardware');
const requireWasm = args.includes('--require-wasm');
const catalogTheme = arg('--catalog-theme') ?? 'light';
const catalogContinue = args.includes('--catalog-continue');
const catalogScrollDiagnostics = args.includes('--catalog-scroll-diagnostics');
if (!['light','dark'].includes(catalogTheme)) throw new Error('Use --catalog-theme light|dark');
const viewports = [
  { name: 'desktop', width: 1200, height: 900, dpr: 1, mobile: false },
  { name: 'mobile', width: 393, height: 852, dpr: 2, mobile: scope === 'catalog' },
].filter(v => viewport === 'all' || v.name === viewport);
if (!viewports.length || !['bootstrap', 'gallery', 'motion', 'components', 'full', 'docs', 'catalog'].includes(scope)) {
  throw new Error('Use --viewport all|desktop|mobile and --scope bootstrap|gallery|motion|components|full|docs|catalog');
}
if (!chrome || !existsSync(chrome)) throw new Error('Specify installed Chrome with --chrome or CHROME_PATH');
if (!existsSync(join(build, 'index.html')) || !existsSync(join(build, 'main.dart.js'))) {
  throw new Error('Build the JS Flutter release first (flutter build web --release --no-web-resources-cdn; add --target lib/docs_main.dart for docs)');
}
if (!Number.isInteger(seconds) || seconds < 5 || seconds > (scope === 'catalog' ? 3600 : 180)) {
  throw new Error('Timeout must be 5–180 seconds (catalog: 5–3600)');
}
mkdirSync(dirname(out), { recursive: true });
mkdirSync(out); // Unique output, never overwrite prior evidence.
const buildArtifacts = hashBuildArtifacts(build, {
  requireAll: !args.includes('--allow-missing-build-artifacts'),
});
const temp = mkdtempSync(join(tmpdir(), 'liquid-release-smoke-'));
const profile = join(temp, 'chrome-profile');
const harnessHelperFiles = ['browser_release_smoke.mjs', 'browser_runtime.mjs', 'catalog_interactions.mjs', 'catalog_index_navigation.mjs', 'build_artifacts.mjs', 'compiled_shader.mjs', 'catalog_theme_witness.mjs'];
const harnessHashes = Object.fromEntries(harnessHelperFiles.map(name => [name,
  createHash('sha256').update(readFileSync(join(here, name))).digest('hex')]));
const harnessClosureSha256 = createHash('sha256').update(JSON.stringify(
  Object.fromEntries(Object.entries(harnessHashes).sort(([a], [b]) => a.localeCompare(b)))
)).digest('hex');
const report = {
  status: 'failed', build, chrome, timeoutSeconds: seconds,
  startedUtc: new Date().toISOString(), errors: [], browserEvents: [],
  screenshots: {}, requests: [], blockedExternal: [],
  browserMode: hardware ? 'headless hardware requested; functional evidence only' : 'headless SwiftShader; functional evidence only',
  viewport, scope, viewports, steps: [], interactions: [], labels: {},
  buildMainSha256: createHash('sha256').update(readFileSync(join(build, 'main.dart.js'))).digest('hex'),
  buildArtifactSha256: buildArtifacts.hashes,
  buildArtifactsRequired: RELEASE_BUILD_ARTIFACTS,
  buildArtifactsMissing: buildArtifacts.missing,
  runnerSha256: harnessHashes['browser_release_smoke.mjs'],
  recipesSha256: harnessHashes['catalog_interactions.mjs'],
  sourceRoot,
  runnerPath: fileURLToPath(import.meta.url),
  harnessProvenance: {
    schema: 'catalog-harness-provenance/1',
    themeWitnessVersion: THEME_WITNESS_VERSION,
    runnerPath: fileURLToPath(import.meta.url),
    runnerSha256: harnessHashes['browser_release_smoke.mjs'],
    helpers: harnessHashes,
    closureSha256: harnessClosureSha256,
  },
};
if (sourceIdentityPath) {
  const bytes = readFileSync(resolve(sourceIdentityPath));
  const identity = JSON.parse(bytes.toString('utf8').replace(/^\uFEFF/, ''));
  if (identity.pin !== '54339a38f2c8df4fd52243ece1e813cc4eeeaa86' ||
      resolve(identity.staged, 'example') !== sourceRoot ||
      !build.startsWith(sourceRoot + '\\') && !build.startsWith(sourceRoot + '/')) {
    throw Error('Staged source identity/build scope mismatch');
  }
  for (const [name, hash] of Object.entries(identity.files)) {
    const path = resolve(sourceRoot, '..', name);
    if (createHash('sha256').update(readFileSync(path)).digest('hex') !== hash)
      throw Error('Staged source changed: ' + name);
  }
  report.sourceIdentity = {path:resolve(sourceIdentityPath),
    sha256:createHash('sha256').update(bytes).digest('hex'),sourceDigest:identity.sourceDigest};
}
function verifyBuildTree() {
  if (!buildTreePath) return;
  const bytes = readFileSync(resolve(buildTreePath));
  const tree = JSON.parse(bytes.toString('utf8').replace(/^\uFEFF/, ''));
  if (resolve(tree.build) !== build || !report.sourceIdentity ||
      tree.sourceDigest !== report.sourceIdentity.sourceDigest) throw Error('Build tree source/root mismatch');
  const names = [];
  function visit(dir) {
    for (const entry of readdirSync(dir, {withFileTypes:true})) {
      const path = join(dir, entry.name);
      if (entry.isDirectory()) visit(path);
      else if (entry.isFile()) {
        const name = relative(build,path).split('\\').join('/');
        const expected = tree.files[name];
        const content = readFileSync(path);
        if (!expected || content.length !== expected.bytes ||
            createHash('sha256').update(content).digest('hex') !== expected.sha256) {
          throw Error('Release member changed: '+name);
        }
        names.push(name);
      } else throw Error('Non-regular release member: '+path);
    }
  }
  visit(build);
  if (names.length !== Object.keys(tree.files).length) throw Error('Release membership changed');
  const identity = {path:resolve(buildTreePath),sha256:createHash('sha256').update(bytes).digest('hex'),files:names.length};
  if (report.buildTree && report.buildTree.sha256 !== identity.sha256) throw Error('Build tree manifest changed');
  report.buildTree = identity;
}
const deadline = Date.now() + seconds * 1000;
const remaining = () => Math.max(0, deadline - Date.now());
const pause = ms => new Promise(r => setTimeout(r, ms));
async function until(label, f, maxMs = 15000) {
  const end = Math.min(deadline, Date.now() + maxMs);
  let last;
  while (Date.now() < end) {
    if (report.errors.length || report.blockedExternal.length) {
      throw new Error('Runtime/network error while waiting for ' + label);
    }
    try {
      const result = await f();
      if (result) return result;
    } catch (e) { last = e; }
    await pause(Math.min(200, Math.max(0, end - Date.now())));
  }
  throw new Error(`Timed out: ${label}${last ? ': ' + last.message : ''}`);
}
const mime = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json', '.wasm': 'application/wasm',
  '.mjs': 'text/javascript; charset=utf-8',
  '.png': 'image/png', '.svg': 'image/svg+xml', '.ico': 'image/x-icon',
  '.woff2': 'font/woff2', '.ttf': 'font/ttf', '.otf': 'font/otf',
  '.css': 'text/css', '.map': 'application/json',
};
let server, child, page, browser, origin;
let childError;
let browserLog = '';
const logBrowser = chunk => { browserLog = (browserLog + chunk.toString()).slice(-100000); };
let activeViewport, activeStep = 'startup', activeStage = null;
const checkpoint = () => {
  writeFileSync(join(out, 'report.json'), JSON.stringify(report, null, 2) + '\n');
  writeFileSync(join(out, 'chrome.log'), browserLog);
};
async function step(name, fn) {
  activeStep = name;
  const entry = { viewport: activeViewport?.name ?? null, name, startedUtc: new Date().toISOString(), status: 'running' };
  report.steps.push(entry);
  console.log('[smoke] ' + (entry.viewport ?? 'setup') + ': ' + name);
  checkpoint();
  try {
    const result = await fn();
    if (!remaining()) throw new Error('Functional deadline reached during ' + name);
    if (report.errors.length || report.blockedExternal.length) {
      throw new Error('Runtime/network error or blocked external request; inspect report');
    }
    entry.status = 'passed';
    return result;
  } catch (e) {
    entry.status = 'failed';
    entry.error = String(e);
    throw e;
  } finally {
    entry.completedUtc = new Date().toISOString();
    checkpoint();
  }
}

class Cdp {
  constructor(url, onEvent) {
    this.socket = new WebSocket(url);
    this.pending = new Map();
    this.id = 0;
    this.ready = new Promise((resolve, reject) => {
      this.socket.addEventListener('open', resolve, { once: true });
      this.socket.addEventListener('error', () => reject(new Error('CDP socket failed')), { once: true });
    });
    this.socket.addEventListener('message', event => {
      const msg = JSON.parse(String(event.data));
      if (msg.id !== undefined) {
        const call = this.pending.get(msg.id);
        if (!call) return;
        clearTimeout(call.timer);
        this.pending.delete(msg.id);
        if (msg.error) call.reject(new Error(JSON.stringify(msg.error)));
        else call.resolve(msg.result);
      } else {
        try { onEvent?.(msg); }
        catch (e) { report.errors.push({ type: 'CDP event', message: String(e) }); }
      }
    });
    this.socket.addEventListener('close', () => {
      for (const call of this.pending.values()) {
        clearTimeout(call.timer);
        call.reject(new Error('CDP socket closed'));
      }
      this.pending.clear();
    });
  }
  async send(method, params = {}, timeout = Math.min(10000, remaining())) {
    if (timeout <= 0) throw new Error(`Deadline reached before ${method}`);
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('CDP connection timeout')), timeout);
      this.ready.then(
        () => { clearTimeout(timer); resolve(); },
        e => { clearTimeout(timer); reject(e); },
      );
    });
    return new Promise((resolve, reject) => {
      const id = ++this.id;
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`CDP timeout: ${method}`));
      }, timeout);
      this.pending.set(id, { resolve, reject, timer });
      try { this.socket.send(JSON.stringify({ id, method, params })); }
      catch (e) { clearTimeout(timer); this.pending.delete(id); reject(e); }
    });
  }
  close() { this.socket.close(); }
}
const requestUrls = new Map();
function onEvent({ method, params: p }) {
  if (method === 'Runtime.exceptionThrown') {
    report.errors.push({ type: method, details: p.exceptionDetails });
  } else if (method === 'Runtime.consoleAPICalled') {
    const entry = { type: p.type, args: p.args.map(a => a.value ?? a.description ?? a.type) };
    report.browserEvents.push(entry);
    if (p.type === 'error' || p.type === 'assert') report.errors.push(entry);
  } else if (method === 'Log.entryAdded') {
    report.browserEvents.push(p.entry);
    if (p.entry.level === 'error') report.errors.push({ type: method, ...p.entry });
  } else if (method === 'Network.requestWillBeSent') {
    requestUrls.set(p.requestId, p.request.url);
  } else if (method === 'Network.responseReceived') {
    const entry = { url: p.response.url, status: p.response.status, viewport: activeViewport?.name ?? null };
    report.requests.push(entry);
    if (entry.status >= 400) report.errors.push({ type: 'HTTP', ...entry });
  } else if (method === 'Network.loadingFailed' && !p.canceled) {
    report.errors.push({ type: method, url: requestUrls.get(p.requestId), message: p.errorText });
  } else if (method === 'Fetch.requestPaused') {
    const url = p.request.url;
    const allowed = url.startsWith(origin + '/') || url === origin ||
      url.startsWith('data:') || url.startsWith('blob:' + origin + '/');
    if (!allowed) report.blockedExternal.push(url);
    void page.send(allowed ? 'Fetch.continueRequest' : 'Fetch.failRequest',
      allowed ? { requestId: p.requestId } : { requestId: p.requestId, errorReason: 'BlockedByClient' })
      .catch(e => report.errors.push({ type: 'Fetch interception', message: String(e) }));
  }
}
async function evaluate(expression) {
  const r = await page.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails));
  return r.result.value;
}
// Only inspect clipboard data produced by this owned browser's trusted copy
// action. Return equality/length evidence, never unrelated clipboard text.
async function copiedSource(expected) {
  return until('actual copied Dart source', async()=>{
    const evidence=await evaluate(`(async()=>{
      const expected=${JSON.stringify(expected)};
      const actual=await navigator.clipboard.readText();
      const normalize=s=>s.replace(/\\r\\n/g,'\\n');
      if(normalize(actual)!==normalize(expected))return null;
      const digest=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(actual));
      return {exactText:actual===expected,newlinesOnlyNormalized:actual!==expected,
        codeUnits:actual.length,sha256:Array.from(new Uint8Array(digest),x=>x.toString(16).padStart(2,'0')).join('')};
    })()`);
    return evidence;
  });
}
const deepElements = `() => {
  const result = [];
  function walk(root) {
    for (const node of root.querySelectorAll('*')) {
      result.push(node);
      if (node.shadowRoot) walk(node.shadowRoot);
    }
  }
  walk(document);
  return result;
}`;
async function enableSemantics() {
  return evaluate(`(() => {
    const nodes = (${deepElements})();
    const placeholder = nodes.find(el => el.localName === 'flt-semantics-placeholder');
    if (placeholder) { placeholder.click(); return 'clicked placeholder'; }
    return 'no placeholder';
  })()`);
}
const axRow=n=>({
      name: String(n.name?.value ?? ''),
      role: n.role?.value,
      description: n.description?.value,
      value: n.value?.value,
      properties: Object.fromEntries((n.properties ?? []).map(p => [p.name, p.value?.value])),
      backendDOMNodeId: n.backendDOMNodeId,
    });
async function axNames(timeout) {
  const tree = await page.send('Accessibility.getFullAXTree', {}, timeout);
  return tree.nodes.filter(n => !n.ignored && (n.name?.value || n.value?.value !== undefined)).map(axRow);
}
async function stageAXNames(asset) {
  const {nodes}=await page.send('Accessibility.getFullAXTree',{});
  const roots=nodes.filter(n=>!n.ignored&&n.backendDOMNodeId&&
    matchLabel(axRow(n),'Live preview: '+asset)&&
    !['StaticText','InlineTextBox'].includes(n.role?.value));
  if(roots.length!==1)throw Error('Expected exactly one current stage AX root');
  const byId=new Map(nodes.map(n=>[n.nodeId,n])),visited=new Set(),pending=[roots[0].nodeId],rows=[];
  while(pending.length){
    const id=pending.pop();
    if(visited.has(id))continue;
    visited.add(id);
    const n=byId.get(id);
    if(!n)throw Error('Incomplete current stage AX subtree');
    pending.push(...(n.childIds??[]));
    if(n!==roots[0]&&!n.ignored&&(n.name?.value||n.value?.value!==undefined))rows.push(axRow(n));
  }
  return rows;
}
const normalize = value => String(value ?? '').replace(/\s+/g, ' ').trim().toLowerCase();
function matchLabel(node, label, contains = false) {
  const a = normalize(node.name), b = normalize(label);
  return contains ? a.includes(b) : a === b;
}
function candidates(nodes, label, { roles, contains = false, actionable = false, exactAlternates = [] } = {}) {
  const interactive = n => ['tab', 'button', 'radio', 'checkbox', 'switch', 'menuitem', 'combobox', 'textbox'].includes(n.role);
  return nodes.filter(n => (matchLabel(n, label, contains) || exactAlternates.some(a => matchLabel(n, a))) &&
    (!roles || roles.includes(n.role)) &&
    (!actionable || (n.backendDOMNodeId && n.properties.disabled !== true)))
    .sort((a, b) => (actionable ? Number(interactive(b)) - Number(interactive(a)) : 0) ||
      Number(matchLabel(b, label)) - Number(matchLabel(a, label)) ||
      Number(b.backendDOMNodeId !== undefined) - Number(a.backendDOMNodeId !== undefined));
}
async function requireLabel(label, options = {}) {
  return until('Flutter semantics label ' + label, async () => {
    const nodes = await axNames();
    const match = candidates(nodes, label, options)[0];
    return match ? { match, labels: nodes } : null;
  });
}
async function absentLabel(label, options = {}) {
  return until('Flutter semantics label absent ' + label, async () =>
    candidates(await axNames(), label, options).length === 0);
}
async function nodeRect(node) {
  if (!node.backendDOMNodeId) return null;
  const resolved = await page.send('DOM.resolveNode', { backendNodeId: node.backendDOMNodeId });
  const objectId = resolved.object.objectId;
  if (!objectId) return null;
  try {
    const result = await page.send('Runtime.callFunctionOn', {
      objectId, returnByValue: true,
      functionDeclaration: `function() {
        const plain=r=>({left:r.left,top:r.top,right:r.right,bottom:r.bottom,width:r.width,height:r.height});
        let r, proxy=null;
        if (this.nodeType === 3) {
          const range = document.createRange(); range.selectNodeContents(this); r = range.getBoundingClientRect();
        } else if (this.getBoundingClientRect) {
          r = this.getBoundingClientRect();
          // Flutter's SemanticIncrementable exposes a hidden surrogate range
          // for accessibility. Pointer gestures belong to the framework, not
          // that input's zero-sized HTML box. Walk only its actual ancestor
          // chain to the owning flt-semantics element; never estimate from
          // the label or the surrounding page.
          if (this instanceof HTMLInputElement && this.type === 'range' &&
              this.getAttribute('role') === 'slider') {
            let owner=this.parentElement;
            while(owner&&owner.localName!=='flt-semantics')owner=owner.parentElement;
            const bounds=owner?.getBoundingClientRect();
            if(owner&&bounds.width>2 && bounds.height>2){
              proxy={kind:'flutter-semantic-incrementable-owner',inputRect:plain(r),
                inputDisabled:this.disabled,inputValue:this.value,
                ariaValueText:this.getAttribute('aria-valuetext'),ownerTag:owner.localName,
                ownerRole:owner.getAttribute('role'),ownerId:owner.id};
              r=bounds;
            }
          }
        }
        return r?{rect:plain(r),proxy}:null;
      }`,
    });
    const v=result.result?.value, r=v?.rect;
    return r && r.width > 2 && r.height > 2 &&
      Object.values(r).every(Number.isFinite) ? {...r,...(v.proxy?{geometryWitness:v.proxy}:{})} : null;
  } finally {
    try { await page.send('Runtime.releaseObject', { objectId }); } catch {}
  }
}
async function observeStage(scope, phase, sample=null) {
  // Read one actual AX tree, retaining its hierarchy rather than inferring
  // membership from a label or from a previous idle screenshot. A native
  // menu/route can live outside the stage subtree; record recipe witness
  // matches separately, never promote them to a stage descendant.
  const axStart=await evaluate('performance.now()');
  const tree=await page.send('Accessibility.getFullAXTree',{});
  const axEnd=await evaluate('performance.now()');
  const nodes=tree.nodes.filter(n=>!n.ignored&&(n.name?.value||n.value?.value!==undefined)).map(axRow);
  const matches=tree.nodes.filter(n=>!n.ignored&&n.backendDOMNodeId&&
    matchLabel(axRow(n),'Live preview: '+scope.asset)&&
    !['StaticText','InlineTextBox'].includes(n.role?.value));
  const axObservation={clock:'page-performance-now-ms',before:axStart,after:axEnd,
    requestedWitness:sample?.witness??null,
    // This is the unmodified CDP AX value, not the additional DOM slider
    // aria-valuetext used by some recipe resolvers. Absence is not proof of
    // a failed recipe; retain the independent recipe result in its report.
    witnessRows:sample?.sampleWitness&&!sample.witness?.stageOnly?sample.sampleWitness(nodes):null,
    witnessScope:sample?.witness?.stageOnly?'current stage AX subtree; unavailable until resolved':'whole-page AX tree; overlay matches may be outside stage'};
  if(matches.length!==1)return {missing:'Expected one actual stage semantic region',count:matches.length,
    phase,t:axEnd,axObservation};
  const root=matches[0],node=axRow(root);
  const byId=new Map(tree.nodes.map(n=>[n.nodeId,n]));
  const visited=new Set(),pending=[root.nodeId],descendants=[];
  let unresolvedChildren=0;
  while(pending.length){
    const id=pending.pop();
    if(visited.has(id))continue;
    visited.add(id);
    const raw=byId.get(id);
    if(!raw){unresolvedChildren++;continue;}
    pending.push(...(raw.childIds??[]).slice().reverse());
    if(raw!==root&&!raw.ignored&&raw.role?.value!=='InlineTextBox')descendants.push(raw);
  }
  if(sample?.witness?.stageOnly&&sample.sampleWitness&&unresolvedChildren===0){
    // Use the same actual stage membership as the polling witness, including
    // InlineTextBox rows; do not silently substitute the whole page.
    const scoped=tree.nodes.filter(n=>n!==root&&visited.has(n.nodeId)&&!n.ignored&&
      (n.name?.value||n.value?.value!==undefined)).map(axRow);
    axObservation.witnessRows=sample.sampleWitness(scoped);
    axObservation.witnessScope='current stage AX subtree';
  }
  // Bound report volume without disguising incomplete evidence. Retain exact
  // values for included nodes; never truncate a value into a state match.
  const stateLimit=128,valueLimit=4096;
  const retained=descendants.slice(0,stateLimit).filter(n=>
    [n.name?.value,n.value?.value,n.description?.value].every(v=>typeof v!=='string'||v.length<=valueLimit));
  axObservation.stageSubtree={rootId:root.nodeId,total:descendants.length,
    unresolvedChildren,complete:unresolvedChildren===0&&retained.length===descendants.length,
    rows:retained.map(n=>({axNodeId:n.nodeId,parentId:n.parentId,...axRow(n)}))};
  const resolved=await page.send('DOM.resolveNode',{backendNodeId:node.backendDOMNodeId});
  const objectId=resolved.object.objectId;
  if(!objectId)return {missing:'Stage semantic DOM node unavailable',phase,t:axEnd,node,axObservation};
  try{
    const response=await page.send('Runtime.callFunctionOn',{objectId,returnByValue:true,
      functionDeclaration:`function(){
        const r=this.getBoundingClientRect();
        let clip={left:0,top:0,right:innerWidth,bottom:innerHeight};
        const ancestors=[];
        for(let e=this.parentElement;e;e=e.parentElement){
          const s=getComputedStyle(e),p=e.getBoundingClientRect();
          if(/^(hidden|clip|auto|scroll)$/.test(s.overflowX)){
            clip.left=Math.max(clip.left,p.left);clip.right=Math.min(clip.right,p.right);
          }
          if(/^(hidden|clip|auto|scroll)$/.test(s.overflowY)){
            clip.top=Math.max(clip.top,p.top);clip.bottom=Math.min(clip.bottom,p.bottom);
          }
          if(/^(hidden|clip|auto|scroll)$/.test(s.overflowX)||/^(hidden|clip|auto|scroll)$/.test(s.overflowY))
            ancestors.push({tag:e.localName,x:p.x,y:p.y,w:p.width,h:p.height,overflowX:s.overflowX,overflowY:s.overflowY});
        }
        // Actual semantics bounds plus viewport/ancestor clipping. The
        // fixed documented 64px toolbar excludes the top strip.
        const ancestorClip={...clip};
        clip.top=Math.max(64,clip.top);
        const visibleFraction=r.width>0&&r.height>0?
          Math.max(0,Math.min(r.right,clip.right)-Math.max(r.left,clip.left))*
          Math.max(0,Math.min(r.bottom,clip.bottom)-Math.max(r.top,clip.top))/(r.width*r.height):0;
        const physicalRect={x:r.x*devicePixelRatio,y:r.y*devicePixelRatio,
          w:r.width*devicePixelRatio,h:r.height*devicePixelRatio};
        return {t:performance.now(),rect:{x:r.x,y:r.y,w:r.width,h:r.height},
          physicalRect,integerPhysicalRect:Object.values(physicalRect).every(Number.isInteger),
          clip,ancestorClip,ancestors,visibleFraction,clipped:visibleFraction!==1,
          viewport:{width:innerWidth,height:innerHeight,dpr:devicePixelRatio},
          geometryKind:'Flutter stage semantics DOM bounds; no occlusion or raster boundary attestation',
          motionHint:this.getAttribute('aria-description'),
          prefersReducedMotion:matchMedia('(prefers-reduced-motion: reduce)').matches};
      }`});
    if(response.exceptionDetails||!response.result?.value)return{missing:'Stage bounds unavailable',phase,t:axEnd,node,axObservation};
    const themeNode=nodes.find(n=>n.role==='button'&&/cycle light, dark and system theme/i.test(n.name));
    const themeMatch=themeNode?.name.match(/current\s+(light|dark)\b/i);
    const hint=node.description??response.result.value.motionHint??null;
    const motionPolicy=hint==='Reduced motion is active in this preview.'?'reduced':hint==='Standard motion is active in this preview.'?'standard':null;
    return {...response.result.value,phase,theme:themeMatch?.[1]?.toLowerCase()??null,motionPolicy,motionPolicyWitness:hint,
      themeWitness:themeNode?.name??null,node,axObservation,
      renderer:null,rendererReady:null,sourceFrameSha256:null,stateKey:null,
      limitation:'Actual stage semantic bounds and AX samples only; no shared phase contract, source-frame hash or shader readiness attested.'};
  }finally{await page.send('Runtime.releaseObject',{objectId}).catch(()=>{});}
}
function visibleRect(rect, { content = false } = {}) {
  if (!rect) return false;
  const { width, height } = activeViewport;
  // Leave room for the fixed gallery navigation and the Components app bar
  // when scrolling content. Never hit an offscreen or clipped target.
  return rect.left >= -1 && rect.right <= width + 1 &&
    rect.top >= (content ? 64 : -1) &&
    rect.bottom <= height - (content ? 88 : -1);
}
async function wheel(direction, amount, point) {
  const { width, height } = activeViewport;
  await page.send('Input.dispatchMouseEvent', {
    type: 'mouseWheel', x: point?.x ?? Math.round(width / 2), y: point?.y ?? Math.round(height * .60),
    deltaX: 0, deltaY: direction * (amount ?? Math.min(360, Math.round(height * .42))),
  });
  await pause(320);
}
async function scrollSnapshot(point) {
  const p=point??{x:Math.round(activeViewport.width/2),y:Math.round(activeViewport.height*.30)};
  return evaluate(`(() => {
    const x=${p.x},y=${p.y},hit=document.elementFromPoint(x,y),chain=[];
    for(let e=hit;e;e=e.parentElement){
      const s=getComputedStyle(e),r=e.getBoundingClientRect();
      if(e.scrollHeight>e.clientHeight+1||/(auto|scroll)/.test(s.overflowY)){
        chain.push({tag:e.localName,id:e.id||null,className:typeof e.className==='string'?e.className:null,
          overflowY:s.overflowY,scrollTop:e.scrollTop,scrollHeight:e.scrollHeight,clientHeight:e.clientHeight,
          rect:{left:r.left,top:r.top,right:r.right,bottom:r.bottom,width:r.width,height:r.height}});
      }
    }
    const root=document.scrollingElement;
    return {point:{x,y},hit:hit?{tag:hit.localName,id:hit.id||null,
      className:typeof hit.className==='string'?hit.className:null,role:hit.getAttribute('role')}:null,
      windowScrollY:window.scrollY,documentScrollTop:root?.scrollTop??null,
      documentScrollHeight:root?.scrollHeight??null,documentClientHeight:root?.clientHeight??null,
      chain};
  })()`);
}
async function locate(label, options = {}) {
  const { scroll = 0, content = false, scrollAttempts = 9, scrollPoint, rectFilter } = options;
  let lastGeometry = [];
  // Re-read the AX tree after each actual wheel event: Flutter's scroll view
  // is rendered by the engine, not by ordinary DOM element scrolling.
  for (let attempt = 0; attempt <= (scroll ? scrollAttempts : 0); attempt++) {
    let offscreen, observed = [];
    const target = await until('visible bounds for ' + label, async () => {
      observed = [];
      for (const node of candidates(await axNames(), label, options)) {
        const rect = await nodeRect(node).catch(() => null);
        observed.push({name:node.name,role:node.role,backendDOMNodeId:node.backendDOMNodeId??null,
          rect,visible:visibleRect(rect,{content})});
        if (rectFilter && !rectFilter(rect)) continue;
        if (visibleRect(rect, { content })) return { node, rect };
        if (rect && !offscreen) offscreen = rect;
      }
      return null;
    }, scroll ? 900 : 12000).catch(e => {
      if (!scroll || attempt === scrollAttempts || remaining() === 0 || report.errors.length || report.blockedExternal.length) {
        lastGeometry = observed;
        report.locateFailures ??= [];
        report.locateFailures.push({viewport:activeViewport.name,label,content,scroll,scrollAttempts,attempt,
          viewportBounds:{width:activeViewport.width,height:activeViewport.height},
          error:String(e),candidates:lastGeometry});
        throw new Error(String(e)+'; observed candidate geometry '+JSON.stringify(lastGeometry));
      }
      return null;
    });
    if (target) return target;
    lastGeometry = observed;
    if (attempt === scrollAttempts) {
      report.locateFailures ??= [];
      report.locateFailures.push({viewport:activeViewport.name,label,content,attempts:attempt+1,
        viewportBounds:{width:activeViewport.width,height:activeViewport.height},candidates:lastGeometry});
    }
    if (offscreen && (offscreen.top < (content ? 64 : 0) ||
        offscreen.bottom > activeViewport.height - (content ? 88 : 0))) {
      const delta = (offscreen.top + offscreen.bottom) / 2 - activeViewport.height * .50;
      if(catalogScrollDiagnostics){
        const before=await scrollSnapshot(scrollPoint);
        await wheel(Math.sign(delta) || scroll, Math.min(360, Math.max(80, Math.abs(delta))), scrollPoint);
        const after=await scrollSnapshot(scrollPoint);
        report.scrollObservations??=[];
        report.scrollObservations.push({viewport:activeViewport.name,label,attempt,before,after});
      }else await wheel(Math.sign(delta) || scroll, Math.min(360, Math.max(80, Math.abs(delta))), scrollPoint);
    } else {
      if(catalogScrollDiagnostics){
        const before=await scrollSnapshot(scrollPoint);
        await wheel(scroll, undefined, scrollPoint);
        const after=await scrollSnapshot(scrollPoint);
        report.scrollObservations??=[];
        report.scrollObservations.push({viewport:activeViewport.name,label,attempt,before,after});
      }else await wheel(scroll, undefined, scrollPoint);
    }
  }
  throw new Error('No visible actionable bounds: ' + label + ' ' + JSON.stringify(lastGeometry));
}
async function click(label, options = {}) {
  const { node, rect } = await locate(label, { ...options, actionable: true });
  const point = { x: (rect.left + rect.right) / 2, y: (rect.top + rect.bottom) / 2 };
  await mouseClick(point);
  report.interactions.push({ viewport: activeViewport.name, step: activeStep, label, node, rect, point, method: 'trusted CDP mouse' });
  return node;
}
async function mouseClick(point) {
  await page.send('Input.dispatchMouseEvent', { type: 'mouseMoved', ...point });
  await page.send('Input.dispatchMouseEvent', { type: 'mousePressed', ...point, button: 'left', buttons: 1, clickCount: 1 });
  await page.send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point, button: 'left', buttons: 0, clickCount: 1 });
}
// A released pointer can precede Flutter's first editing-state update. The
// browser briefly accepted "range" before the engine reset the field to empty.
// Require the same focused, empty AX editor across two frames, then type once.
async function enterCatalogQuery(label, query = 'range') {
  const focused = async () => (await axNames()).find(n =>
    n.role === 'textbox' && matchLabel(n, label, true) &&
    n.properties.focused && !n.properties.readonly && !n.value &&
    n.backendDOMNodeId);
  const editor = await until('stable catalog editor focus', async () => {
    const before = await focused();
    if (!before) return null;
    await evaluate('new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve(true))))');
    const after = await focused();
    return after?.backendDOMNodeId === before.backendDOMNodeId ? after : null;
  });
  report.interactions.push({viewport:activeViewport.name,step:activeStep,
    label,method:'focused empty editor before insertion',observed:editor});
  await page.send('Input.insertText', {text:query});
}
async function catalogQueryValue(label) {
  const nodes = await axNames();
  const named = nodes.find(n => n.role === 'textbox' && matchLabel(n,label,true));
  if (!named) return null;
  if (String(named.value ?? '').trim() === 'range') return named;
  // Some Wasm engine frames expose the labelled semantics placeholder as
  // disabled while the actual native input owns the entered text. Observe
  // the real input through DOM and shadow roots, without writing app state.
  const native = await evaluate(`(() => {
    const found = [];
    function visit(root) {
      for (const element of root.querySelectorAll('*')) {
        if (element.matches('input,textarea') && element.value === 'range') {
          const r = element.getBoundingClientRect();
          if (r.width > 0 && r.height > 0) found.push({
            value: element.value, tag: element.tagName,
            focused: element.getRootNode().activeElement === element,
            width: r.width, height: r.height
          });
        }
        if (element.shadowRoot) visit(element.shadowRoot);
      }
    }
    visit(document);
    return found.length === 1 ? found[0] : null;
  })()`);
  return native ? {name:label, role:'textbox', value:native.value,
    observation:'native DOM editor', semantics:named, native} : null;
}
// Actual mobile return AX evidence from catalog-button-1 exposed a
// single native Back button as "Back Back" (merged semantics). Accept
// only these two exact names and the visible app-bar hit region.
// Chromium AX can merge the app-bar Back tooltip/icon with same-named demo
// actions into "Back Back ...". Accept only repeated Back tokens, while the
// strict top-left rectFilter still isolates the fixed app-bar hit region.
const catalogBack = () => click('Back', {roles:['button'],
  exactAlternates: Array.from({length:8}, (_, i) => Array(i+2).fill('Back').join(' ')),
  rectFilter: r => r && r.top >= -1 && r.bottom <= 80 && r.left >= -1 && r.right <= 100});
// Pinned Flutter web's incrementable semantics uses a range input with
// aria-valuetext set to the actual semanticFormatterCallback result.
// Read it; never assign DOM values or invoke widget callbacks.
async function sliderInfo(label) {
  return evaluate(`(() => {
    const prefix = ${JSON.stringify(label + ' ')};
    const matches = (${deepElements})().filter(el =>
      el.getAttribute('role') === 'slider' &&
      el.getAttribute('aria-valuetext')?.startsWith(prefix));
    if (matches.length !== 1) return null;
    const el = matches[0];
    const value = Number(el.getAttribute('aria-valuetext').slice(prefix.length));
    const host = el.closest('flt-semantics') ?? el;
    const r = host.getBoundingClientRect();
    if (!Number.isFinite(value)) return null;
    return { value, text:el.getAttribute('aria-valuetext'), rect:{
      left:r.left,top:r.top,right:r.right,bottom:r.bottom,width:r.width,height:r.height
    }};
  })()`);
}
async function changeSeparation() {
  await locate('Separation', { content: true, scroll: 1 });
  let before;
  for (let i = 0; i < 6; i++) {
    before = await sliderInfo('Separation');
    if (before && visibleRect(before.rect, { content: true }) && before.rect.width > 50) break;
    await wheel(1, 140);
  }
  if (!before || !visibleRect(before.rect, { content: true }) || before.rect.width <= 50) {
    throw new Error('Separation slider has no usable semantic geometry');
  }
  const start = await screenshot('motion-cohesion-before');
  const point = { x: before.rect.left + before.rect.width * .80, y: (before.rect.top + before.rect.bottom) / 2 };
  await mouseClick(point);
  const after = await until('Separation value increased', async () => {
    const value = await sliderInfo('Separation');
    return value && value.value > before.value + .15 ? value : null;
  });
  report.interactions.push({
    viewport: activeViewport.name, step: activeStep, label: 'Separation',
    method: 'trusted CDP mouse', point, before, after,
  });
  different(start, await screenshot('motion-cohesion-after'), 'Cohesion separation');
}
function pngStats(buffer) {
  if (buffer.subarray(0, 8).toString('hex') !== '89504e470d0a1a0a') throw new Error('Invalid PNG');
  const width = buffer.readUInt32BE(16), height = buffer.readUInt32BE(20);
  const depth = buffer[24], color = buffer[25], interlace = buffer[28];
  if (depth !== 8 || ![2, 6].includes(color) || interlace !== 0) {
    throw new Error('Unsupported screenshot PNG layout');
  }
  const bpp = color === 2 ? 3 : 4, stride = width * bpp;
  if (width < 100 || height < 100 || width * height > 4000000) throw new Error('Unexpected screenshot extent');
  const chunks = [];
  for (let pos = 8; pos + 12 <= buffer.length;) {
    const len = buffer.readUInt32BE(pos), type = buffer.toString('ascii', pos + 4, pos + 8);
    if (pos + 12 + len > buffer.length) throw new Error('Truncated PNG');
    if (type === 'IDAT') chunks.push(buffer.subarray(pos + 8, pos + 8 + len));
    pos += 12 + len;
  }
  const raw = inflateSync(Buffer.concat(chunks), { maxOutputLength: (stride + 1) * height });
  if (raw.length !== (stride + 1) * height) throw new Error('Unexpected decoded PNG size');
  const colors = new Set();
  const sampledPixels = createHash('sha256');
  let prior = Buffer.alloc(stride);
  let cornerRgb;
  function paeth(a, b, c) {
    const p = a + b - c, pa = Math.abs(p-a), pb = Math.abs(p-b), pc = Math.abs(p-c);
    return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
  }
  for (let y = 0; y < height; y++) {
    const start = y * (stride + 1), filter = raw[start];
    const row = Buffer.allocUnsafe(stride);
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? row[x-bpp] : 0;
      const b = prior[x], c = x >= bpp ? prior[x-bpp] : 0;
      const add = filter === 0 ? 0 : filter === 1 ? a : filter === 2 ? b :
        filter === 3 ? Math.floor((a+b)/2) : filter === 4 ? paeth(a,b,c) : NaN;
      if (!Number.isFinite(add)) throw new Error('Invalid PNG filter');
      row[x] = (raw[start+1+x] + add) & 255;
    }
    if (y === 8 && width > 8) cornerRgb = Array.from(row.subarray(8 * bpp, 8 * bpp + 3));
    if (y % 8 === 0) {
      const sampledRow = Buffer.alloc(Math.ceil(width / 8) * 3);
      let j = 0;
      for (let x = 0; x < width; x += 8) {
        const i = x * bpp;
        colors.add((row[i]<<16)|(row[i+1]<<8)|row[i+2]);
        sampledRow[j++] = row[i];
        sampledRow[j++] = row[i+1];
        sampledRow[j++] = row[i+2];
      }
      sampledPixels.update(sampledRow);
    }
    prior = row;
  }
  return {
    width, height, sampledUniqueRgb: colors.size, cornerRgb,
    sampledRgbSha256: sampledPixels.digest('hex'),
    sha256: createHash('sha256').update(buffer).digest('hex'),
  };
}
async function screenshot(name, sample = null, previous = null) {
  // Each requested interaction sample gets its own AX/DOM observations.
  // A recipe phase name is not a measured optical phase. The bracket can
  // change or be incomplete (including during navigation); retain the PNG
  // and both observations without asserting source/renderer/frame identity.
  const scope=activeStage&&(name===activeStage.name||sample?.asset===activeStage.asset)?activeStage:null;
  const phase=sample?'interaction-sample':'idle';
  const observe=async()=>{
    try{return await observeStage(scope,phase,sample);}
    catch(error){return {phase,missing:'Stage observation failed: '+String(error)};}
  };
  const acquisitionStart=performance.now();
  const stageBefore=scope?await observe():null;
  name = activeViewport.name + '-' + name;
  const before = await evaluate('({t:performance.now(),width:innerWidth,height:innerHeight,dpr:devicePixelRatio})');
  const captureStart=performance.now();
  // AX updates can reach CDP before SwiftShader presents the new route.
  // Retry only the old pixels. Capture failures and blank frames still fail.
  let result;
  do {
    if (result) await pause(200);
    result = await page.send('Page.captureScreenshot', { format: 'png', fromSurface: true, captureBeyondViewport: false });
  } while (previous && performance.now() - captureStart < 8000 && remaining() > 200 &&
           pngStats(Buffer.from(result.data, 'base64')).sampledRgbSha256 === previous.sampledRgbSha256);
  const captureEnd=performance.now();
  const after = await evaluate('({t:performance.now(),width:innerWidth,height:innerHeight,dpr:devicePixelRatio})');
  const stageAfter=scope?await observe():null;
  const acquisitionEnd=performance.now();
  const bytes = Buffer.from(result.data, 'base64');
  writeFileSync(join(out, name + '.png'), bytes, {flag:'wx'});
  const stats = pngStats(bytes);
  report.screenshots[name] = {...stats,before,after};
  if(scope)report.screenshots[name].stageEvidence={scope:'demo-stage',page:scope.page,
    demo:scope.demo,asset:scope.asset,assetSha256:scope.assetSha256,before:stageBefore,after:stageAfter};
  if(sample){
    const {sampleWitness,...metadata}=sample;
    report.screenshots[name].interactionSample={...metadata,
      captureKind:'CDP Page.captureScreenshot fromSurface',
      pageClock:'page-performance-now-ms',hostClock:'node-performance-now-ms',
      hostTimes:{acquisitionStart,captureStart,captureEnd,acquisitionEnd},
      bracketDurationMs:Number.isFinite(stageBefore?.t)&&Number.isFinite(stageAfter?.t)?stageAfter.t-stageBefore.t:null,
      compositorFrameTime:null,
      limitation:'Sample requested by recipe, not a verified optical phase. AX/DOM acquisition adds latency; no compositor frame timestamp or source raster acquired.',
      ...(scope?{}:{missing:'No matching active stage identity'})};
  }
  const { width, height, dpr } = activeViewport;
  if (stats.width !== width * dpr || stats.height !== height * dpr) {
    throw new Error(name + ' screenshot dimensions differ from requested device metrics');
  }
  if (stats.sampledUniqueRgb < 16) throw new Error(name + ' screenshot appears blank');
  if (after.t < before.t || before.width !== width || before.height !== height || before.dpr !== dpr || after.width !== width || after.height !== height || after.dpr !== dpr) throw new Error('Screenshot viewport/time changed: '+name);
  return stats;
}
function different(a, b, label) {
  if (a.sampledRgbSha256 === b.sampledRgbSha256) throw new Error(label + ': identical sampled RGB pixels');
}
const nav = label => click(label, { roles: ['tab', 'button'], contains: true });
const button = (label, scroll = 0) =>
  click(label, { roles: ['button'], contains: true, content: true, scroll });

async function runViewport(v) {
  activeViewport = v;
  await step('first frame and viewport', async () => {
    await page.send('Emulation.setDeviceMetricsOverride', {
      width: v.width, height: v.height, deviceScaleFactor: v.dpr,
      // Catalog matches the pinned reference CDP mobile configuration.
      // This is emulation, not evidence from a physical phone.
      mobile: v.mobile, screenWidth: v.width, screenHeight: v.height,
    });
    await page.send('Emulation.setTouchEmulationEnabled', v.mobile
      ? {enabled:true,maxTouchPoints:1} : {enabled:false});
    const query = '?liquid-smoke=' + v.name;
    await page.send('Page.navigate', { url: origin + '/' + query });
    await until('Flutter first rendered frame', () => evaluate(
      'location.search === ' + JSON.stringify(query) + ' && window.__liquidFirstFrame === true'
    ), 30000);
    const metrics = await evaluate('({width:innerWidth,height:innerHeight,dpr:devicePixelRatio,maxTouchPoints:navigator.maxTouchPoints,visualViewport:visualViewport?{width:visualViewport.width,height:visualViewport.height,scale:visualViewport.scale}:null})');
    if (metrics.width !== v.width || metrics.height !== v.height || metrics.dpr !== v.dpr) {
      throw new Error('Unexpected browser viewport: ' + JSON.stringify(metrics));
    }
    if (v.mobile && (metrics.maxTouchPoints !== 1 || metrics.visualViewport?.width !== v.width || metrics.visualViewport?.height !== v.height || metrics.visualViewport?.scale !== 1)) {
      throw new Error('Unexpected emulated mobile viewport/touch: ' + JSON.stringify(metrics));
    }
    report.labels[v.name] = { metrics, firstFrameUtc: new Date().toISOString() };
    // The browser may advertise a GPU while the page falls back to CPU
    // CanvasKit. Check this viewport's actual context and loaded entry.
    const pageRenderer = hardware ? await evaluate(`(() => {
      const gl = document.createElement('canvas').getContext('webgl2', {failIfMajorPerformanceCaveat:true});
      if (!gl) return null;
      const ext = gl.getExtension('WEBGL_debug_renderer_info');
      const name = ext && gl.getParameter(ext.UNMASKED_RENDERER_WEBGL);
      gl.getExtension('WEBGL_lose_context')?.loseContext();
      return name;
    })()`) : null;
    report.labels[v.name].runtime = verifyFlutterRuntime({
      viewport: v.name, requests: report.requests,
      hardware, pageRenderer, requireWasm,
    });
    if (scope === 'catalog' || scope === 'docs') {
      // Browser permission overrides are scoped to the attached DevTools
      // session. Keep that session alive through the actual clipboard copy.
      // Do not read pre-existing clipboard contents as a permission probe.
      const permission = await evaluate(`(async()=>({read:(await navigator.permissions.query({name:'clipboard-read'})).state,write:(await navigator.permissions.query({name:'clipboard-write'})).state,focused:document.hasFocus()}))()`);
      report.labels[v.name].clipboardPermission = permission;
      if (permission.read !== 'granted' || permission.write !== 'granted') {
        throw new Error('Scoped clipboard permissions unavailable: ' + JSON.stringify(permission));
      }
    }
  });
  const labels = report.labels[v.name];
  if (scope === 'docs') {
    await runDocs(v, labels);
    return;
  }
  if (scope === 'catalog') {
    await runCatalog(v, labels);
    return;
  }
  let gallery;
  await step('gallery semantics and pixels', async () => {
    labels.semanticsActivation = await enableSemantics();
    labels.gallery = (await requireLabel('Light, motion, depth')).labels;
    gallery = await screenshot('gallery');
  });
  if (scope === 'bootstrap') return;

  await step('optical lab navigation', async () => {
    await nav('Optical lab');
    labels.lab = (await requireLabel('Droplets UI · optical lab')).labels;
    await requireLabel('Baseline');
    await requireLabel('Shader filter:', { contains: true });
    different(gallery, await screenshot('optical-lab', null, gallery), 'Gallery versus optical lab');
  });
  if (scope === 'gallery') return;

  if (scope !== 'components') await runMotion(v, labels);
  if (scope === 'motion') return;
  await runComponents(labels);
}

// Enumerate real documentation routes from the checked-in inventory and
// catalog entries. No synthetic demo mounts or private Navigator calls.
function catalogManifest() {
  const pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
  const manifestPath = arg('--catalog-manifest');
  if (!manifestPath) throw new Error('catalog requires --catalog-manifest <fresh audit JSON>');
  const inventory = JSON.parse(readFileSync(resolve(manifestPath), 'utf8').replace(/^\uFEFF/, ''));
  if (inventory.schema === 'catalog_browser_manifest/2') {
    // Complete current Flutter Gallery inventory. Pinned React reference
    // totals live under inventory.pinnedReference and are never substituted
    // for the current 33-page / 92-placement scope.
    if (inventory.scope !== 'current-catalog' || inventory.pin !== pin) {
      throw new Error('Invalid current catalog manifest identity');
    }
    if (inventory.sourceDigest && report.sourceIdentity &&
        inventory.sourceDigest !== report.sourceIdentity.sourceDigest) {
      throw new Error('Current catalog manifest does not match the frozen source identity');
    }
    const counts = inventory.counts ?? {};
    if (counts.componentPages !== 33 || counts.placements !== 92 ||
        counts.variantPlacements !== 59 || counts.distinctSources !== 71 ||
        counts.cliSources !== 71 || counts.sourceCliItems !== 38 ||
        counts.guides !== 6 || inventory.pages?.length !== 33 ||
        inventory.guides?.length !== 6) {
      throw new Error('Incomplete current catalog manifest counts');
    }
    const recipeManifest = JSON.parse(readFileSync(resolve(sourceRoot, '../../droplets_ui_cli/gallery_commands.json'), 'utf8'));
    const cliDart = readFileSync(join(sourceRoot, 'lib/catalog_cli_commands.g.dart'), 'utf8');
    const verifiedAssets = new Map();
    const seenShaders = new Map();
    function verifiedAsset(asset, expectedSha) {
      if (verifiedAssets.has(asset) && expectedSha && verifiedAssets.get(asset) !== expectedSha) {
        throw new Error('Conflicting expected SHA-256 for ' + asset);
      }
      const file = readFileSync(join(sourceRoot, asset));
      const built = readFileSync(join(build, 'assets', asset));
      const sha256 = createHash('sha256').update(file).digest('hex');
      if ((expectedSha && sha256 !== expectedSha) || !file.equals(built)) {
        throw new Error('Stale source or release asset ' + asset);
      }
      verifiedAssets.set(asset, sha256);
      return sha256;
    }
    function verifyShader(name) {
      const entry = inventory.shaders?.[name];
      if (!entry) throw new Error('Unknown shader in catalog manifest: ' + name);
      if (!seenShaders.has(name)) {
        const source = readFileSync(join(sourceRoot, '../shaders', name));
        const sourceSha = createHash('sha256').update(source).digest('hex');
        const expectedSourceSha = entry.sourceSha256 ?? entry.sha256;
        if (sourceSha !== expectedSourceSha) {
          throw new Error('Stale shader source ' + name);
        }
        const builtPath = join(build, entry.releaseAsset);
        if (!existsSync(builtPath)) {
          throw new Error('Missing compiled shader release asset ' + entry.releaseAsset);
        }
        let compiled;
        try {
          compiled = validateCompiledShaderAsset(readFileSync(builtPath));
        } catch (error) {
          throw new Error('Invalid compiled shader release asset ' + entry.releaseAsset + ': ' + error.message);
        }
        // Flutter compiles GLSL to JSON/SkSL; raw source equality is never
        // claimed. Record both independent digests plus structural metadata.
        seenShaders.set(name, {
          sourceSha256: sourceSha,
          compiledAssetSha256: compiled.sha256,
          compiledAssetBytes: compiled.bytes,
          formatVersion: compiled.formatVersion,
          backends: compiled.backends,
          validation: 'compiled-json-structure-only; not source-equivalence proof',
        });
      }
    }
    function verifyPlacement(asset, sha, cliIds, command, shaders, label) {
      const actual = verifiedAsset(asset, sha);
      const ids = recipeManifest[asset];
      if (!Array.isArray(ids) || !ids.length ||
          JSON.stringify(ids) !== JSON.stringify(cliIds)) {
        throw new Error('CLI recipe mismatch for ' + label + ': ' + asset);
      }
      const expectedCommand = 'droplet add ' + ids.join(' ');
      if (command !== expectedCommand || !cliDart.includes(`'${asset}':`)) {
        throw new Error('CLI command/source mismatch for ' + label + ': ' + asset);
      }
      if (!Array.isArray(shaders) || shaders.some(s => !inventory.shaders?.[s])) {
        throw new Error('Missing shader list for ' + label + ': ' + asset);
      }
      for (const shader of shaders) verifyShader(shader);
      return actual;
    }
    const allSources = new Set();
    const seenPageSlugs = new Set();
    for (const page of inventory.pages) {
      if (page.guide || page.kind !== 'component' ||
          !page.slug || !page.title || seenPageSlugs.has(page.slug)) {
        throw new Error('Invalid or duplicate current catalog page: ' + page.slug);
      }
      seenPageSlugs.add(page.slug);
      allSources.add(page.heroAsset);
      verifyPlacement(page.heroAsset, page.heroSha256, page.cliIds, page.command,
        page.shaders, page.slug + '/hero');
      const seenVariantIds = new Set();
      for (const variant of page.variants ?? []) {
        if (!variant.demo || seenVariantIds.has(variant.demo) ||
            !String(variant.asset).startsWith('lib/catalog_')) {
          throw new Error('Invalid or duplicate variant for ' + page.slug + ': ' + variant.demo);
        }
        seenVariantIds.add(variant.demo);
        allSources.add(variant.asset);
        verifyPlacement(variant.asset, variant.sha256, variant.cliIds,
          variant.command, variant.shaders, page.slug + '/' + variant.demo);
      }
    }
    const placements = inventory.pages.reduce((n, page) => n + 1 + (page.variants?.length ?? 0), 0);
    if (placements !== 92 || allSources.size !== 71 ||
        Object.keys(recipeManifest).length !== 71 ||
        inventory.cliItems?.length !== 38) {
      throw new Error('Current catalog route/source/CLI coverage incomplete');
    }
    const seenGuideSlugs = new Set();
    for (const guide of inventory.guides) {
      if (!guide.guide || guide.kind !== 'guide' || !guide.slug || !guide.title ||
          seenGuideSlugs.has(guide.slug)) {
        throw new Error('Invalid or duplicate current catalog guide: ' + guide.slug);
      }
      seenGuideSlugs.add(guide.slug);
    }
    const fullPages = inventory.pages.map(page => ({
      ...page, guide: false,
      hero: null,
      variants: page.variants ?? [],
    }));
    const fullGuides = inventory.guides;
    const wanted = arg('--catalog-selected-pages') ?? arg('--catalog-pages') ?? arg('--catalog-page');
    const wantedSet = wanted ? new Set(wanted.split(',')) : null;
    const wantedVariants = arg('--catalog-selected-variants') ?? arg('--catalog-variants') ?? arg('--catalog-variant');
    const wantedVarSet = wantedVariants ? new Set(wantedVariants.split(',')) : null;
    let walkPages = fullPages;
    let walkGuides = fullGuides;
    if (wantedSet) {
      const allRows = [...fullPages, ...fullGuides];
      const found = new Set(allRows.filter(row => wantedSet.has(row.slug)).map(row => row.slug));
      if (found.size !== wantedSet.size) throw new Error('Unknown --catalog-selected-pages slug');
      walkPages = fullPages.filter(page => wantedSet.has(page.slug));
      walkGuides = fullGuides.filter(guide => wantedSet.has(guide.slug));
    }
    if (wantedVarSet) {
      const found = new Set(walkPages.flatMap(page =>
        page.variants.filter(v => wantedVarSet.has(v.demo)).map(v => v.demo)));
      if (found.size !== wantedVarSet.size) throw new Error('Unknown --catalog-selected-variants in selected pages');
      walkPages = walkPages.filter(page => page.variants.some(v => wantedVarSet.has(v.demo)))
        .map(page => ({...page, variants: page.variants.filter(v => wantedVarSet.has(v.demo))}));
    }
    if (!walkPages.length && !walkGuides.length) throw new Error('No catalog pages selected');
    return {
      ...inventory,
      pages: fullPages,
      guides: fullGuides,
      ...(wantedSet || wantedVarSet ? {
        selectedPages: walkPages,
        selectedGuides: walkGuides,
        selection: {
          pages: wantedSet ? [...wantedSet] : null,
          variants: wantedVarSet ? [...wantedVarSet] : null,
          retainedFullManifest: true,
        },
      } : {}),
      totalPages: counts.componentPages,
      totalGuides: counts.guides,
      totalVariants: counts.variantPlacements,
      totalVariantPlacements: counts.variantPlacements,
      totalRoutePlacements: counts.placements,
      totalDistinctSources: counts.distinctSources,
      verifiedShaders: Object.fromEntries([...seenShaders.entries()].sort(([a], [b]) => a.localeCompare(b))),
    };
  }
  if (inventory.pin !== pin || inventory.pages.length !== 25 || inventory.variants.length !== 54) {
    throw new Error('Invalid pinned catalog inventory');
  }
  if (inventory.sourceDigest && (!report.sourceIdentity ||
      inventory.sourceDigest !== report.sourceIdentity.sourceDigest ||
      inventory.sourceIdentitySha256 !== report.sourceIdentity.sha256)) {
    throw new Error('Catalog inventory does not match the frozen source identity');
  }
  const titles = {
    introduction: 'Introduction', installation: 'Installation', layout: 'Building a screen', ai: 'For AI agents',
    button: 'Button', 'action-button': 'Action Button', tabs: 'Tabs', badge: 'Badge',
    'slide-to-confirm': 'Slide to confirm', card: 'Card', slider: 'Slider', switch: 'Switch',
    checkbox: 'Checkbox', select: 'Select', 'button-group': 'Button group', 'dropdown-menu': 'Dropdown menu',
    popover: 'Popover', menu: 'Menu', search: 'Search', input: 'Input', dialog: 'Dialog',
    accordion: 'Accordion', toast: 'Toast', 'date-reel': 'Date Reel', sweep: 'Sweep', 'flutter-range': 'Range slider',
  };
  const source = readFileSync(join(sourceRoot, 'lib/component_catalog.dart'), 'utf8');
  const entries = new Map();
  function verifiedAsset(asset, expectedSha) {
    const file = readFileSync(join(sourceRoot, asset));
    const built = readFileSync(join(build, 'assets', asset));
    const sha256 = createHash('sha256').update(file).digest('hex');
    if ((expectedSha && sha256 !== expectedSha) || !file.equals(built)) throw new Error('Stale source or release asset ' + asset);
    return sha256;
  }
  for (const block of source.split(/^  _Entry\(\r?\n/m).slice(1)) {
    const title = block.match(/^\s*'([^']+)',/)?.[1];
    if (!title) throw new Error('Catalog entry title not found');
    const variants = [];
    const [heroBlock, ...children] = block.split(/^      _Entry\(\r?\n/m);
    // This inventory has no pages for Flutter-only blocks. Their demos
    // are covered by the generated route audit and the newer source audit.
    if (!Object.values(titles).includes(title)) continue;
    const heroAsset = heroBlock.match(/sourcePath:\s*'([^']+)'/)?.[1] ??
      ({Button:'lib/catalog_demos/press_demo.dart', 'Range slider':'lib/catalog_demos/range_demo.dart'})[title];
    if (!heroAsset) throw new Error('Unmapped hero source ' + title);
    const heroMapping = inventory.variants.find(row => row.flutter === heroAsset);
    const heroSha256 = verifiedAsset(heroAsset, heroMapping?.flutterSha256);
    for (const child of children) {
      const childTitle = child.match(/^\s*'([^']+)',/)?.[1];
      const asset = child.match(/sourcePath:\s*'([^']+)'/)?.[1];
      // These routes postdate the frozen 54339a38 inventory. Still check
      // the published source asset without claiming an old reference pair.
      if (/^lib\/catalog_variants\/(tabs_vertical|tab_bar_basic|tab_bar_lens|select_search)_demo\.dart$/.test(asset)) {
        verifiedAsset(asset);
        continue;
      }
      const mapping = inventory.variants.find(row => row.flutter === asset);
      if (!childTitle || !mapping) throw new Error('Unmapped catalog entry ' + childTitle + ': ' + asset);
      const demo = mapping.reference.split('/').at(-1).replace(/\.tsx$/, '');
      const sha256 = verifiedAsset(asset, mapping.flutterSha256);
      variants.push({ title: childTitle, asset, demo, sha256 });
    }
    entries.set(title, { variants, heroAsset, heroSha256 });
  }
  const all = [...inventory.pages, { slug: 'flutter-range', hero: null, extension: true }].map(row => {
    const title = titles[row.slug];
    const guide = !row.hero && !row.extension;
    if (!title || (!guide && !entries.has(title))) throw new Error('Missing catalog page ' + row.slug);
    const entry = entries.get(title);
    return { ...row, title, guide, variants: guide ? [] : entry.variants,
      ...(guide ? {} : {heroAsset:entry.heroAsset, heroSha256:entry.heroSha256}) };
  });
  const unique = new Set(all.flatMap(row => row.variants.map(v => v.demo)));
  if (unique.size !== 54 || all.length !== 26 || all.reduce((n,row)=>n+row.variants.length,0) !== 55) throw new Error('Catalog route coverage incomplete');
  for (const row of all) {
    if (!row.guide && catalogHeroAsset(row) !== row.heroAsset) throw new Error('Hero source mapping mismatch: ' + row.slug);
  }
  const wanted = arg('--catalog-pages') ?? arg('--catalog-page');
  let pages = wanted ? all.filter(row => wanted.split(',').includes(row.slug)) : all;
  if (!pages.length || (wanted && pages.length !== new Set(wanted.split(',')).size)) throw new Error('Unknown --catalog-page slug');
  const wantedVariants = arg('--catalog-variants') ?? arg('--catalog-variant');
  if (wantedVariants) {
    const ids = new Set(wantedVariants.split(','));
    const found = new Set(pages.flatMap(row=>row.variants.filter(v=>ids.has(v.demo)).map(v=>v.demo)));
    if (found.size !== ids.size) throw new Error('Unknown --catalog-variant in selected pages');
    pages = pages.filter(row=>row.variants.some(v=>ids.has(v.demo))).map(row=>({...row,variants:row.variants.filter(v=>ids.has(v.demo))}));
  }
  return { pin, pages, totalPages: all.length, totalVariants: unique.size,
    totalVariantPlacements:all.reduce((n,row)=>n+row.variants.length,0) };
}

async function runCatalog(v, labels) {
  const manifest = catalogManifest();
  report.catalogManifest = manifest;
  if (manifest.verifiedShaders) report.catalogShaderAssets = manifest.verifiedShaders;
  let resets = 0;
  async function setupCatalog(prefix) {
    labels.semanticsActivation = await enableSemantics();
    await requireLabel('Component catalog');
    await requireLabel('33 live demonstrations');
    // Use actual public theme action, not a private app state mutation.
    const themeLabel = THEME_LABEL;
    report.catalogThemeWitness ??= {
      schema: 'catalog-theme-witness-report/1',
      version: THEME_WITNESS_VERSION,
      themeLabel,
      luminanceThreshold: THEME_LUMINANCE_DELTA,
      timeoutMs: THEME_WITNESS_TIMEOUT_MS,
      intervalMs: THEME_WITNESS_INTERVAL_MS,
      transitions: [],
    };
    const captureThemeTransition = async ({expectedTheme, baselineLuminance = null}) => {
      const canonicalName = prefix + 'explicit-' + expectedTheme;
      const entry = {
        prefix, expectedTheme, clickLabel: themeLabel, clicks: 1,
        luminanceThreshold: expectedTheme === 'dark' ? THEME_LUMINANCE_DELTA : null,
        baselineLuminance,
        attempts: 0, axThemes: [], frames: [], accepted: null, lastDecision: null,
        startedHostMs: Date.now(),
      };
      report.catalogThemeWitness.transitions.push(entry);
      // One real public theme click per transition; the bounded witness only
      // observes AX state and fresh screenshots and never clicks again.
      await click(themeLabel, {roles:['button'],contains:true});
      const clickedHostMs = Date.now();
      const attemptFrames = new Map();
      const witness = await waitForThemeWitness({
        expectedTheme,
        baselineLuminance,
        threshold: THEME_LUMINANCE_DELTA,
        clicked: true,
        observeAx: () => axNames(),
        captureFrame: async ({attempt}) => {
          const rawName = canonicalName + '-attempt-' + attempt;
          const stats = await screenshot(rawName);
          attemptFrames.set(attempt, {rawName, stats});
          return stats;
        },
        timeoutMs: THEME_WITNESS_TIMEOUT_MS,
        intervalMs: THEME_WITNESS_INTERVAL_MS,
        onAttempt: observation => {
          entry.attempts = observation.attempts;
          entry.elapsedMs = observation.elapsedMs;
          entry.axThemes.push(observation.axTheme);
          entry.lastDecision = observation.decision;
          if (observation.captureError) entry.lastCaptureError = observation.captureError;
          if (observation.axError) entry.lastAxError = observation.axError;
          if (observation.frame) entry.frames.push(observation.frame);
        },
      });
      const acceptedAttempt = attemptFrames.get(witness.attempts);
      if (!acceptedAttempt) throw Error('Theme witness accepted without a captured frame');
      const canonicalPath = join(out, activeViewport.name + '-' + canonicalName + '.png');
      if (existsSync(canonicalPath)) throw Error('Theme witness canonical screenshot already exists: ' + canonicalName);
      writeFileSync(canonicalPath,
        readFileSync(join(out, activeViewport.name + '-' + acceptedAttempt.rawName + '.png')), {flag:'wx'});
      report.screenshots[activeViewport.name + '-' + canonicalName] = acceptedAttempt.stats;
      entry.accepted = {
        attempt: witness.attempts,
        axTheme: witness.axThemes.at(-1),
        sha256: acceptedAttempt.stats.sha256,
        sampledRgbSha256: acceptedAttempt.stats.sampledRgbSha256,
        cornerRgb: acceptedAttempt.stats.cornerRgb,
        luminance: witness.decision.luminance,
        delta: witness.decision.delta,
        before: acceptedAttempt.stats.before,
        after: acceptedAttempt.stats.after,
        attempts: witness.attempts,
        elapsedMs: witness.elapsedMs,
        clickedHostMs,
      };
      entry.elapsedMs = witness.elapsedMs;
      return acceptedAttempt.stats;
    };
    const light = await captureThemeTransition({expectedTheme: 'light'});
    if (catalogTheme === 'dark') {
      const lightLuminance = luminance(light.cornerRgb);
      const dark = await captureThemeTransition({expectedTheme: 'dark', baselineLuminance: lightLuminance});
      if (luminance(light.cornerRgb) - luminance(dark.cornerRgb) < THEME_LUMINANCE_DELTA) {
        throw Error('Catalog dark theme not actually rendered');
      }
    }
  }
  await setupCatalog('catalog-');
  report.catalogTheme = catalogTheme;
  await screenshot('catalog-index');
  const indexPoint = { x: v.name === 'desktop' ? 110 : Math.round(v.width / 2), y: Math.round(v.height * .65) };
  // Wheel inside the actual reading column, not the outer mobile frame rail.
  // Scroll over ordinary article prose, away from live preview hit regions.
  const articlePoint = { x: v.name === 'desktop' ? Math.round(v.width / 2 + 360) : Math.round(v.width / 2), y: Math.round(v.height * .30) };
  const articleOptions = { scroll: 1, scrollAttempts: 35, scrollPoint: articlePoint, content: true };
  // Narrow article ListView starts at x=33 (16px outer + 17px inner
  // rail); ordinary previews inset their interactive content by 24px.
  // Source30 recovery stalls repeatedly at the inline Corners/Link stages
  // with the center wheel point. Navigate on the in-column edge instead,
  // not outside the ListView or over its nested interactive controls.
  // Leave interaction and Code/guide scrolling unchanged.
  const variantNavigationPoint=v.name==='mobile'?{x:40,y:articlePoint.y}:articlePoint;
  const variantNavigationOptions={...articleOptions,scrollPoint:variantNavigationPoint,
    ...(v.name==='mobile'?{roles:['button']}: {})};
  const interactions = args.includes('--catalog-interactions');
  await step('Catalog trusted search and clear',async()=>{
    const searchLabel='Find a component';
    await click(searchLabel,{roles:['textbox'],contains:true});
    await enterCatalogQuery(searchLabel);
    const field=await until('catalog search input range',()=>catalogQueryValue(searchLabel));
    await requireLabel('1 live demonstration');
    await absentLabel('33 live demonstrations');
    await locate('Explore Range slider',{roles:['button'],scroll:1});
    await screenshot('catalog-search-range');
    await click('Clear search',{roles:['button'],contains:true,scroll:-1});
    await requireLabel('33 live demonstrations');
    await absentLabel('1 live demonstration');
    report.catalogSearch??=[];
    report.catalogSearch.push({viewport:v.name,theme:catalogTheme,field,query:'range',cleared:true});
  });
  // catalogManifest verifies the hero against the complete inventory before
  // applying targeted variant filters. A recovery need not include that
  // hero's variant in the filtered list, but still exercises the real hero.
  report.catalogRecipeCoverage = assertCatalogInteractionCoverage(manifest.pages.flatMap(row => [row.heroAsset, ...row.variants.map(x=>x.asset)].filter(Boolean)));
  report.catalogInteractions ??= [];
  async function exercise(asset, prefix) {
    if (!interactions) return;
    const stage = activeStage ? await observeStage(activeStage,'interaction-policy') : null;
    const outcome = await runCatalogInteraction({page, axNames, stageAXNames:()=>stageAXNames(asset), nodeRect, visibleRect, wheel, pause, until, screenshot, different, copiedSource, viewport:v, articleOptions, stageAsset:asset,motionPolicy:stage?.motionPolicy??null}, {asset, prefix, inputMode:v.name === 'mobile' ? 'touch' : 'mouse'});
    outcome.motionPolicyWitness=stage?.motionPolicyWitness??null;
    report.catalogInteractions.push({viewport:v.name,...outcome});
    checkpoint();
    if (outcome.status === 'partial') throw new Error('Catalog interaction blocked: ' + JSON.stringify(outcome));
  }
  async function openIndex(row) {
    if (v.name !== 'desktop') {
      await click('Documentation index', { roles: ['button'], contains: true });
      await requireLabel('Explore the library');
      // Source30 mobile-dark clicked Installation at y425.006 rather than
      // the expected settled row following Introduction, opening Building a screen. AI opened Button;
      // Slider opened Checkbox. The sheet's AX nodes exist before their
      // entrance/scroll geometry settles. Require repeated actual bounds
      // for the unique target, not merely a visible label or a delay.
      await pause(450);
      const options={roles:['button'],actionable:true,scroll:1,scrollAttempts:22,scrollPoint:indexPoint,
        rectFilter:r=>r&&r.left>=0&&r.right<=v.width&&r.top>=v.height*.20&&r.bottom<=v.height-8};
      await locate(row.title,options);
      let previous=null,stableReads=0;
      const target=await until('settled mobile index row '+row.title,async()=>{
        const found=[];
        for(const node of candidates(await axNames(),row.title,options)){
          const rect=await nodeRect(node).catch(()=>null);
          if(options.rectFilter(rect)&&visibleRect(rect))found.push({node,rect});
        }
        if(found.length!==1){previous=null;stableReads=0;return null;}
        const current=found[0];
        const stable=previous&&previous.node.backendDOMNodeId===current.node.backendDOMNodeId&&
          ['left','top','right','bottom'].every(k=>Math.abs(previous.rect[k]-current.rect[k])<.25);
        stableReads=stable?stableReads+1:1;
        previous=current;
        return stableReads>=3?current:null;
      },4000);
      const {node,rect}=target,point={x:(rect.left+rect.right)/2,y:(rect.top+rect.bottom)/2};
      await mouseClick(point);
      report.interactions.push({viewport:v.name,step:activeStep,label:row.title,node,rect,point,
        method:'trusted CDP mouse',navigationWitness:'three stable mobile index AX rectangles'});
      await requireArticle(row.title,row.heroAsset,row.guide);
      return;
    }
    // Source30 clicked the Menu row clipped at the viewport bottom
    // (865..900 instead of its usual 40px height) without opening it.
    // Scroll the independent desktop index before clicking an edge row.
    // Do not use the article's 88px bottom exclusion here: the final index
    // row can legitimately be at y841.59..881.59 in a 900px viewport.
    const options = { roles: ['button'], actionable: true, scroll: 1, scrollAttempts: 22, scrollPoint: indexPoint,
      rectFilter: rect => rect && (v.name !== 'desktop' ||
        (rect.left >= 0 && rect.right <= 232 && rect.top >= 64 && rect.bottom <= v.height - 8)) };
    // The desktop rail keeps its scroll offset across routes. Reset it to the
    // top so a virtualized earlier row (Surface / Introduction after Dialog or
    // Floating Tab Bar) is mounted before locate() scrolls downward to it.
    await wheel(-1, 2000, indexPoint);
    await pause(120);
    // Source33's Range slider was fully in bounds, yet the click just after
    // returning from Sweep did not open the article. Reacquire the current
    // index and require stable, unique AX geometry before dispatching input.
    await locate(row.title, options);
    const stableTarget = createStableIndexTarget();
    const {node, rect, samples} = await until('settled desktop index row '+row.title, async () => {
      let found = [];
      try {
        const nodes = await axNames();
        const snackbarActive = nodes.some(n =>
          matchLabel(n, 'Demo source copied') || matchLabel(n, 'Documentation copied'));
        // Release 0.2 exposes the catalog app bar as StaticText/RootWebArea
        // rather than role=banner; require an actual visible header node
        // with real geometry, not merely a role or label somewhere in AX.
        let catalogReady = false;
        if (!snackbarActive && catalogHeaderPresent(nodes)) {
          const headers = nodes.filter(n =>
            n.backendDOMNodeId && (
              matchLabel(n, 'Component catalog') ||
              normalize(n.name).startsWith('component catalog ')));
          for (const header of headers) {
            const rect = await nodeRect(header).catch(() => null);
            if (visibleRect(rect) && rect.top >= 0 && rect.bottom <= 80) {
              catalogReady = true;
              break;
            }
          }
        }
        if (catalogReady) {
          for (const node of candidates(nodes, row.title, options)) {
            const rect = await nodeRect(node).catch(() => null);
            if (options.rectFilter(rect) && visibleRect(rect)) found.push({node,rect});
          }
        }
      } catch (_) {
        // An interrupted read is not a consecutive geometry observation.
        found = [];
      }
      return stableTarget(found);
    }, 4000);
    const point = {x:(rect.left+rect.right)/2,y:(rect.top+rect.bottom)/2};
    await mouseClick(point);
    report.interactions.push({viewport:v.name,step:activeStep,label:row.title,node,rect,point,
      method:'trusted CDP mouse',navigationWitness:'three stable desktop index AX rectangles',
      navigationSamples:samples});
    await requireArticle(row.title, row.heroAsset, row.guide);
  }
  // A title in the index is not proof of navigation. Current release AX
  // merges the article title, description and filename into one banner;
  // the newer explicit title semantics also has an independent heading.
  async function requireArticle(title, asset, guide = false) {
    const prefix = normalize((guide ? 'Get started ' : 'Components ') + title);
    const file = asset ? normalize(asset.split('/').at(-1)) : null;
    return until('actual catalog article ' + title, async () => {
      const nodes = await axNames();
      const banner = nodes.find(n => n.role === 'banner' &&
        (normalize(n.name) === prefix || normalize(n.name).startsWith(prefix + ' ')) &&
        (!file || normalize(n.name).endsWith(file)));
      if (banner) return {kind:'merged-article-banner',node:banner};
      const heading = nodes.find(n => ['banner','heading'].includes(n.role) && matchLabel(n,title));
      const stage = asset && nodes.find(n => matchLabel(n,'Live preview: '+asset));
      const filename = file && nodes.find(n => matchLabel(n,file) ||
        (n.role==='group' && normalize(n.name).startsWith(file+' ')));
      if (heading && (guide || filename || stage)) return {kind:'article-heading',node:heading,filename,stage};
      return null;
    });
  }
  async function preview(name,scope) {
    activeStage={...scope,name};
    const tab = await locate('Preview', { ...articleOptions, roles: ['button', 'radio', 'checkbox', 'tab'] });
    const delta = tab.rect.top - 100;
    if (delta > 30) await wheel(1, delta, articlePoint);
    await pause(450);
    const actual = await locate('Preview', {...articleOptions, scroll:0, roles:['button','radio','checkbox','tab']});
    report.catalogPreviews ??= [];
    report.catalogPreviews.push({viewport:v.name,theme:catalogTheme,name,tab:actual.rect,labels:await axNames()});
    await screenshot(name);
  }
  async function verifyCode(asset,name) {
    const expected=readFileSync(join(sourceRoot,asset),'utf8');
    const sentinel=expected.split(/\r?\n/).find(line=>line.trim().startsWith('class '))?.trim();
    if(!sentinel)throw Error('No rendered-source sentinel: '+asset);
    const tabRoles=['button','radio','checkbox','tab'];
    const stageLabel='Live preview: '+asset;
    const file=asset.split('/').at(-1);
    const sourceSentinel=node=>[node.name,node.value].some(s=>String(s??'').replace(/\s+/g,' ').includes(sentinel.replace(/\s+/g,' ')));
    const codeOptions={...articleOptions,roles:tabRoles,scrollAttempts:6};
    const readPanel=async()=>{
      const nodes=await axNames();
      return {
        stages:candidates(nodes,stageLabel,{roles:['group']}),
        // Source27's actual AX tree merges the plain Demo source title into
        // the article group: "Components ... <exact filename> Demo source".
        // Retain both native forms, but never match unrelated article prose.
        headings:nodes.filter(n=>matchLabel(n,'Demo source')||
          (n.role==='group'&&normalize(n.name).startsWith('components ')&&
            normalize(n.name).endsWith(' '+normalize(file+' Demo source')))),
        unavailable:candidates(nodes,'The bundled demo source is unavailable.'),
        copy:candidates(nodes,'Copy source',{roles:['button'],contains:true,actionable:true}),
        rendered:nodes.filter(sourceSentinel).map(n=>({role:n.role,backendDOMNodeId:n.backendDOMNodeId,sentinel})),
        // This particular demo closes a native anchored menu immediately
        // before Code is clicked. Wait for its real AX overlay to disappear.
        overlay:asset.endsWith('/popover_basic_demo.dart')
          ? candidates(nodes,'Reminder options',{roles:['group']})
            .concat(candidates(nodes,'Tomorrow morning',{roles:['button','menuitem']})) : [],
        tabs:candidates(nodes,'Code',{roles:tabRoles,actionable:true}),
      };
    };
    // The exact live stage was present immediately before trusted input.
    // Its removal and the real code-panel title OR loaded native copy
    // control plus actual source sentinel establish the transition.
    const opened=panel=>panel.stages.length===0&&
      (panel.headings.length>0||(panel.copy.length>0&&panel.rendered.length>0));
    const sameRect=(a,b)=>['left','top','right','bottom'].every(k=>Math.abs(a[k]-b[k])<1);
    const transition={viewport:v.name,theme:catalogTheme,asset,name,attempts:[],status:'pending'};
    report.catalogCodeTransitions??=[];
    report.catalogCodeTransitions.push(transition);
    try {
      for(let attempt=1;attempt<=2;attempt++) {
        // The selection may restore native focus and change the article's
        // scroll offset. Sample the actual tab and its own preview twice;
        // don't send input to a stale rectangle or an unrelated Code tab.
        await locate('Code',codeOptions);
        let previous=null;
        const target=await until('settled Code tab for '+asset,async()=>{
          const panel=await readPanel();
          if(attempt===2&&opened(panel))return {alreadyOpened:panel};
          if(panel.stages.length!==1||panel.headings.length||panel.copy.length||panel.overlay.length||panel.tabs.length!==1){
            previous=null;
            return null;
          }
          const node=panel.tabs[0];
          const rect=await nodeRect(node);
          const stageRect=await nodeRect(panel.stages[0]);
          if(!rect||!stageRect||!visibleRect(rect,{content:true})||
            rect.left<stageRect.left-1||rect.right>stageRect.right+1||
            rect.bottom>stageRect.top+1||stageRect.top-rect.bottom>32){
            previous=null;
            return null;
          }
          const sample={node,rect,stage:panel.stages[0],stageRect};
          const stable=previous&&previous.node.backendDOMNodeId===node.backendDOMNodeId&&
            previous.stage.backendDOMNodeId===sample.stage.backendDOMNodeId&&
            sameRect(previous.rect,rect)&&sameRect(previous.stageRect,stageRect);
          previous=sample;
          return stable?sample:null;
        },3500);
        if(target.alreadyOpened){
          transition.attempts.push({attempt,status:'opened-before-retry',after:target.alreadyOpened});
          transition.status='opened';
          break;
        }
        const {node,rect}=target;
        const point={x:(rect.left+rect.right)/2,y:(rect.top+rect.bottom)/2};
        const record={attempt,target,point,status:'clicked'};
        transition.attempts.push(record);
        await mouseClick(point);
        report.interactions.push({viewport:activeViewport.name,step:activeStep,label:'Code',node,rect,point,method:'trusted CDP mouse'});
        try {
          record.after=await until('actual Code panel transition '+asset,async()=>{
            const panel=await readPanel();
            return opened(panel)?panel:null;
          },3000);
          record.status='opened';
          transition.status='opened';
          break;
        } catch(error) {
          record.error=String(error);
          record.after=await readPanel();
          // A late successful transition needs no second click. Retry once
          // only when the same preview is still present and no code panel
          // has appeared. Keep genuine runtime/network failures fatal.
          if(!remaining()||report.errors.length||report.blockedExternal.length)throw error;
          if(opened(record.after)){
            record.status='opened-late';
            transition.status='opened';
            break;
          }
          record.status='transition-missed';
          checkpoint();
          if(attempt===2||record.after.stages.length!==1||record.after.headings.length||record.after.copy.length)throw error;
        }
      }
      // Loading the bundled source is separate from switching panels. Don't
      // scroll blindly for a button that has not been rendered yet.
      const loaded=await until('bundled source ready '+asset,async()=>{
        const panel=await readPanel();
        return !panel.stages.length&&(panel.unavailable.length||panel.copy.length)?panel:null;
      },5000);
      if(loaded.unavailable.length)throw Error('Bundled demo source unavailable: '+asset);
      transition.loaded=loaded;
      transition.status='source-ready';
    } catch(error) {
      transition.status='blocked';
      transition.error=String(error);
      checkpoint();
      throw error;
    }
    checkpoint();
    await locate('Copy source',{...articleOptions,roles:['button'],contains:true,scrollAttempts:6});
    const rendered=await until('rendered actual source '+asset,async()=>
      (await axNames()).find(n=>[n.name,n.value].some(s=>String(s??'').replace(/\s+/g,' ').includes(sentinel.replace(/\s+/g,' ')))));
    await screenshot(name);
    await absentLabel('Demo source copied');
    await click('Copy source',{...articleOptions,roles:['button'],contains:true});
    const snackbar=(await requireLabel('Demo source copied')).match;
    const clipboard=await copiedSource(expected);
    report.catalogCodeCopies??=[];
    report.catalogCodeCopies.push({viewport:v.name,theme:catalogTheme,asset,name,sentinel,rendered,snackbar,clipboard,
      sourceSha256:createHash('sha256').update(readFileSync(join(sourceRoot,asset))).digest('hex')});
    checkpoint();
  }
  const guideSections={
    introduction:['Library layers and page anatomy','How it works','Render a scene'],
    installation:['Requirements','Add the package','Run the documentation'],
    'source-cli':['Install once','Browse components, motion and blocks','Preview, compare and update'],
    credits:['Original Liquid Glass — Bilal Abdullah Gürşen','shadcn/ui — editable-source workflow','Original code and distribution'],
    layout:['Choose surfaces and panels','Give clear glass a backdrop','Fill the screen and pass the checklist'],
    ai:['Sources of truth','Run checks from the checkout','Validation and scope'],
  };
  async function verifyGuide(row) {
    const sections=guideSections[row.slug];
    if(!sections)throw Error('Missing guide content witness '+row.slug);
    const witnesses=[];
    for(const heading of sections) {
      const actual=await locate(heading,{...articleOptions,contains:true});
      witnesses.push({heading,node:actual.node,rect:actual.rect});
    }
    await screenshot('guide-'+row.slug+'-body');
    await absentLabel('Documentation copied');
    await click('Copy page',{...articleOptions,scroll:-1,roles:['button'],contains:true});
    await requireLabel('Documentation copied');
    const clipboard=await until('actual guide markdown clipboard',()=>evaluate(`(async()=>{
      const actual=await navigator.clipboard.readText();
      const normalized=actual.replace(/\\r\\n/g,'\\n');
      const headings=${JSON.stringify(sections)};
      if(!normalized.startsWith(${JSON.stringify('# ')}+${JSON.stringify(row.title)}+'\\n')||
        !headings.every(h=>normalized.includes('## '+h+'\\n'))||normalized.length<300)return null;
      const digest=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(actual));
      return {codeUnits:actual.length,normalizedCodeUnits:normalized.length,newlinesOnlyNormalized:actual!==normalized,headings,sha256:Array.from(new Uint8Array(digest),x=>x.toString(16).padStart(2,'0')).join('')};
    })()`));
    report.catalogGuides??=[];
    report.catalogGuides.push({viewport:v.name,theme:catalogTheme,page:row.slug,witnesses,clipboard});
  }
  // Record every failure before recovering. Never mark a failed interaction
  // as passing just because the next public navigation succeeds.
  report.catalogFailures ??= [];
  async function resetHome() {
    activeStage=null;
    const query='?liquid-smoke='+v.name+'-recovery-'+(++resets);
    await page.send('Page.navigate',{url:origin+'/'+query});
    await until('fresh catalog first frame',()=>evaluate(
      'location.search === '+JSON.stringify(query)+' && window.__liquidFirstFrame === true'
    ),30000);
    await setupCatalog('recovery-'+resets+'-');
  }
  async function catalogStep(name, fn) {
    try { await step(name,fn); return true; }
    catch (error) {
      if (!catalogContinue || !remaining() || report.errors.length || report.blockedExternal.length) throw error;
      const failure={viewport:v.name,theme:catalogTheme,step:name,error:String(error)};
      report.catalogFailures.push(failure);
      try {failure.labels=await axNames(2000);}catch(e){failure.labelsError=String(e);}
      activeStage=null;
      try {await screenshot('catalog-failure-'+report.catalogFailures.length);}catch(e){failure.screenshotError=String(e);}
      checkpoint();
      await step('Recover public catalog after '+name,resetHome);
      return false;
    }
  }
  const walkPages = manifest.selectedPages ?? manifest.pages;
  const walkGuides = manifest.selectedGuides ?? manifest.guides ?? [];
  for (const row of [...walkPages, ...walkGuides]) {
    let onArticle=await catalogStep('Catalog page ' + row.slug, async () => {
      await openIndex(row);
      await pause(450);
      await screenshot('page-' + row.slug);
      if (!row.guide) {
        await preview('hero-' + row.slug,{page:row.slug,demo:row.heroDemo??row.hero??'flutter-range',
          asset:row.heroAsset,assetSha256:row.heroSha256});
        await exercise(row.heroAsset, 'hero-' + row.slug);
        activeStage=null;
      }
      else {
        await verifyGuide(row);
      }
    });
    for (const variant of row.variants) {
      onArticle=await catalogStep('Catalog variant ' + row.slug + '/' + variant.demo, async () => {
        if(!onArticle){await openIndex(row);await pause(450);}
        const parentTarget=await locate(variant.title,{...variantNavigationOptions,contains:true});
        const parentScrollBefore=await scrollSnapshot(variantNavigationPoint);
        await click(variant.title, { ...variantNavigationOptions, contains: true });
        const navigationClick=report.interactions.at(-1);
        if(navigationClick?.label!==variant.title||navigationClick.method!=='trusted CDP mouse')
          throw Error('Missing actual variant navigation input');
        await requireArticle(variant.title,variant.asset);
        await pause(450);
        await preview('variant-' + row.slug + '-' + variant.demo,{page:row.slug,demo:variant.demo,
          asset:variant.asset,assetSha256:variant.sha256});
        await exercise(variant.asset, 'variant-' + row.slug + '-' + variant.demo);
        activeStage=null;
        if (args.includes('--catalog-code')) {
          await verifyCode(variant.asset,'code-'+row.slug+'-'+variant.demo);
        }
        await catalogBack();
        // Require the real actionable variant tile in the parent, rather
        // than its index title alone. Source30 recorded 17px text bounds
        // expanding to 72px rows on return. Require the original trusted
        // click point to remain in the returned row and unobscured article
        // region, rather than demanding the new row center be there. This
        // is a geometry witness, not a second click or a scroll-pass claim.
        const returned=await locate(variant.title,{...articleOptions,scroll:0,content:false,
          contains:true,roles:['button'],
          rectFilter:r=>returnedTileContainsOriginalPoint(r,navigationClick.point,activeViewport)});
        const parentScrollAfter=await scrollSnapshot(variantNavigationPoint);
        const scrollOwner=s=>s.chain?.filter(c=>c.clientHeight>0&&c.scrollHeight>c.clientHeight+1)
          .sort((a,b)=>(b.scrollHeight-b.clientHeight)-(a.scrollHeight-a.clientHeight))[0]??null;
        const beforeOwner=scrollOwner(parentScrollBefore),afterOwner=scrollOwner(parentScrollAfter);
        const sameScrollOwner=!!beforeOwner&&!!afterOwner&&beforeOwner.id===afterOwner.id&&
          beforeOwner.scrollHeight===afterOwner.scrollHeight&&beforeOwner.clientHeight===afterOwner.clientHeight;
        const beforeTop=beforeOwner?.scrollTop??null,afterTop=afterOwner?.scrollTop??null;
        const topDelta=returned.rect.top-parentTarget.rect.top;
        const scrollTopDelta=sameScrollOwner?afterTop-beforeTop:null;
        report.catalogReturns??=[];
        report.catalogReturns.push({viewport:v.name,theme:catalogTheme,page:row.slug,
          demo:variant.demo,beforeRect:parentTarget.rect,afterRect:returned.rect,
          parentScrollBefore:{windowY:parentScrollBefore.windowScrollY,documentY:parentScrollBefore.documentScrollTop,
            ownerId:beforeOwner?.id??null,scrollTop:beforeTop,scrollHeight:beforeOwner?.scrollHeight??null},
          parentScrollAfter:{windowY:parentScrollAfter.windowScrollY,documentY:parentScrollAfter.documentScrollTop,
            ownerId:afterOwner?.id??null,scrollTop:afterTop,scrollHeight:afterOwner?.scrollHeight??null},
          returnScrollTopDelta:scrollTopDelta,returnTargetTopDelta:topDelta,
          returnScrollPreserved:sameScrollOwner?Math.abs(scrollTopDelta)<=1&&Math.abs(topDelta)<=1:null,
          originalNavigationRect:navigationClick.rect,returnWitnessKind:'original-trusted-point-inside-returned-tile',
          originalNavigationPoint:navigationClick.point,
          hitCenter:navigationClick.point,
          returnedRectCenter:{x:(returned.rect.left+returned.rect.right)/2,
            y:(returned.rect.top+returned.rect.bottom)/2},
          visibleFraction:Math.max(0,Math.min(returned.rect.bottom,activeViewport.height-88)-
            Math.max(returned.rect.top,64))/returned.rect.height});
      });
    }
    if(onArticle)await catalogStep('Catalog return ' + row.slug, async () => {
      await catalogBack();
      // Guide routes opened from the narrow modal index return to the sheet.
      if (row.guide && v.name !== 'desktop') {
        await pause(350);
        await mouseClick({ x: Math.round(v.width / 2), y: 40 });
      }
      await requireLabel('Component catalog');
      await requireLabel('33 live demonstrations');
    });
  }
}

async function runDocs(v, labels) {
  const asset = 'lib/catalog_demos/range_demo.dart';
  const sentinel = 'DropletRangeValues _values = const DropletRangeValues(20, 70);';
  const count = '33 live demonstrations';
  const searchLabel = 'Find a component';
  const themeLabel = 'Cycle light, dark and system theme';
  // Preserve case and punctuation; normalize only whitespace because AX can
  // fold line breaks. The complete built asset is separately checked byte
  // for byte against the actual demo file.
  const sourceText = value => String(value ?? '').replace(/\s+/g, ' ').trim();
  // Flutter's canvas accessibility tree may merge the static range text
  // into the named preview group. Accept only the exact standalone value
  // or its observed filename-prefixed group, not arbitrary page prose.
  const rangeLabel = n => sourceText(n.name) === '20 – 70' ||
    (n.role === 'group' && sourceText(n.name) === 'range_demo.dart 20 – 70');
  async function requireRangePreview() {
    return until('range value and two native slider controls', async () => {
      const nodes = await axNames();
      const sliders = nodes.filter(n => n.role === 'slider' && n.backendDOMNodeId && n.properties.settable === true);
      if (!nodes.some(rangeLabel) || new Set(sliders.map(n => n.backendDOMNodeId)).size !== 2) return null;
      return { valueLabel: nodes.find(rangeLabel), sliders };
    });
  }
  let initial, preview;
  await step('Docs catalog and responsive layout', async () => {
    labels.semanticsActivation = await enableSemantics();
    labels.docsCatalog = (await requireLabel('Glass that feels alive.')).labels;
    await requireLabel('Component catalog');
    await requireLabel(count);
    await locate(searchLabel, { roles: ['textbox'], contains: true });
    if (v.name === 'desktop') {
      // The actual desktop layout contains an independent permanent index.
      const index = await locate('Explore the library');
      const search = await locate(searchLabel, { roles: ['textbox'], contains: true });
      if (index.rect.right >= search.rect.left) {
        throw new Error('Desktop documentation index is not beside the catalog');
      }
      labels.docsLayout = { index: index.rect, search: search.rect };
    } else {
      await absentLabel('Explore the library');
      await locate('Documentation index', { roles: ['button'], contains: true });
      labels.docsLayout = { permanentIndex: false };
    }
    initial = await screenshot('docs-catalog');
  });
  await step('Docs light and dark theme cycle', async () => {
    // First activation changes system to explicit light; second to dark.
    // No synthetic theme state or media-query override is necessary.
    await click(themeLabel, { roles: ['button'], contains: true });
    await pause(500);
    await requireLabel(count);
    const light = await screenshot('docs-light');
    await click(themeLabel, { roles: ['button'], contains: true });
    await pause(500);
    await requireLabel(count);
    const dark = await screenshot('docs-dark');
    different(light, dark, 'Docs light versus dark');
    // Sample the unobstructed top-left app bar background, not a demo whose
    // animation/focus state might also change the screenshot hash.
    const luminance = rgb => .2126 * rgb[0] + .7152 * rgb[1] + .0722 * rgb[2];
    if (!light.cornerRgb || !dark.cornerRgb ||
        luminance(light.cornerRgb) - luminance(dark.cornerRgb) < 64) {
      throw new Error('Docs theme cycle did not visibly darken the app bar');
    }
    // Leave the app at its starting system mode.
    await click(themeLabel, { roles: ['button'], contains: true });
    await pause(500);
    await requireLabel(count);
    labels.docsTheme = await axNames();
    await screenshot('docs-system');
  });
  await step('Docs section filters', async () => {
    for (const [label, expected] of [
      ['Primitives', '4 live demonstrations'],
      ['Controls', '13 live demonstrations'],
      ['Navigation', '7 live demonstrations'],
      ['Motion', '5 live demonstrations'],
      ['Blocks', '4 live demonstrations'],
      ['All', count],
    ]) {
      await click(label, { roles: ['button'], scroll: 1 });
      await requireLabel(expected);
    }
  });
  await step('Docs trusted search and result count', async () => {
    await click(searchLabel, { roles: ['textbox'], contains: true });
    await enterCatalogQuery(searchLabel);
    const field = await until('trusted range input filters the real catalog',async()=>{
      const nodes=await axNames();
      const count=nodes.find(n=>matchLabel(n,'1 live demonstration'));
      return count?{observation:'filtered app result after trusted range text',count,
        editor:nodes.find(n=>n.role==='textbox'&&matchLabel(n,searchLabel,true))}:null;
    });
    report.interactions.push({
      viewport: v.name, step: activeStep, label: searchLabel,
      method: 'trusted CDP text input', text: 'range', observed: field,
    });
    labels.docsSearch = (await requireLabel('1 live demonstration')).labels;
    await absentLabel(count);
    // The permanent index still includes all names on desktop. Assert the
    // filtered tile action, not the absence of a sidebar component name.
    await locate('Explore Range slider', { roles: ['button'], scroll: 1 });
    different(initial, await screenshot('docs-range-search'), 'Docs filtered catalog');
  });
  await step('Docs range detail preview', async () => {
    await click('Explore Range slider', { roles: ['button'], scroll: 1 });
    // The short description belongs to the index tile. Identify the article
    // by its live source asset before checking both native slider nodes.
    labels.docsPreview = (await requireLabel('Live preview: ' + asset)).labels;
    await requireLabel('Preview');
    await requireLabel('Code');
    labels.rangePreview = await requireRangePreview();
    await absentLabel('Copy source', { contains: true });
    preview = await screenshot('docs-range-preview');
  });
  await step('Docs real bundled source and code tab', async () => {
    await click('Code', { roles: ['button', 'radio', 'checkbox', 'tab'] });
    await until('live range preview hidden in Code', async () => {
      const nodes = await axNames();
      return !nodes.some(rangeLabel) && !nodes.some(n => n.role === 'slider');
    });
    // Put the beginning of the code panel on screen; on narrow screens the
    // source follows the prose and cannot be assumed visible at initial offset.
    // The named source container is flattened into the actual source text
    // in Chromium AX, not a separate "Demo source" node. Anchor the visible
    // code panel using its real copy action, then verify the bundled bytes,
    // HTTP response and rendered source sentinel below.
    await locate('Copy source', { roles: ['button'], contains: true, scroll: 1 });
    const expected = readFileSync(join(sourceRoot, asset));
    const bundled = readFileSync(join(build, 'assets', asset));
    const expectedText = expected.toString('utf8');
    if (!expectedText.includes(sentinel) || !expected.equals(bundled)) {
      throw new Error('Range demo source sentinel missing or release asset differs from current source');
    }
    const request = await until('actual bundled range source response', () =>
      report.requests.find(r => r.viewport === v.name && r.status === 200 &&
        new URL(r.url).pathname.replace(/^\/v\/[0-9a-f]{24}\//, '/') === '/assets/' + asset));
    // The source must also be exposed by the rendered code view, not merely
    // present in the build. Selected source text must be accessible as a name
    // or value without focusing a disabled editor.
    const actual = await until('rendered exact Dart source sentinel', async () => {
      const nodes = await axNames();
      return nodes.find(n => [n.name, n.value].some(s =>
        sourceText(s).includes(sourceText(sentinel))));
    });
    labels.docsCode = await axNames();
    labels.docsSource = {
      asset, bytes: bundled.length, sha256: createHash('sha256').update(bundled).digest('hex'),
      exactBundleMatchesSource: true, sentinel, renderedNode: actual, request,
      fullRenderedTextMatches: [actual.name, actual.value].some(s =>
        sourceText(s) === sourceText(expectedText)),
    };
    different(preview, await screenshot('docs-range-code'), 'Docs preview versus code');
  });
  await step('Docs preview and catalog return', async () => {
    await click('Preview', { roles: ['button', 'radio', 'checkbox', 'tab'], scroll: -1 });
    labels.rangePreviewReturned = await requireRangePreview();
    await absentLabel('Copy source', { contains: true });
    await screenshot('docs-range-preview-return');
    await catalogBack();
    await requireLabel('1 live demonstration');
    // Search is retained on the actual catalog route after returning.
    await locate(searchLabel, { roles: ['textbox'], contains: true, scroll: -1 });
    await click('Clear search', { roles: ['button'], contains: true });
    labels.docsReturned = (await requireLabel(count)).labels;
    await absentLabel('1 live demonstration');
    await screenshot('docs-catalog-return');
  });
  for (const component of [
    {title:'Carousel',query:'carousel',asset:'lib/catalog_variants/carousel_basic_demo.dart',sentinel:'class CarouselBasicDemo',command:'droplet add carousel'},
    {title:'Floating Tab Bar',query:'floating tab bar',asset:'lib/catalog_variants/tab_bar_basic_demo.dart',sentinel:'class TabBarBasicDemo',command:'droplet add tabs action-target'},
  ]) {
    await step('Docs editable recipe '+component.title, async () => {
      if(v.name !== 'desktop') {
        await click('Documentation index',{roles:['button'],contains:true});
        await pause(550);
      }
      const indexOptions={roles:['button'],scroll:1,scrollAttempts:22,
        scrollPoint:{x:v.name==='desktop'?110:Math.round(v.width/2),y:Math.round(v.height*.65)},
        rectFilter:r=>r&&r.top>=64&&r.bottom<=v.height-8&&
          (v.name!=='desktop'||r.right<=232)};
      await click(component.title,indexOptions);
      await requireLabel('Live preview: '+component.asset);
      await locate(component.command,{contains:true,scroll:1});
      await locate('Copy CLI command',{roles:['button'],contains:true,scroll:1});
      await click('Code',{roles:['button','radio','checkbox','tab'],scroll:1});
      await locate('Copy source',{roles:['button'],contains:true,scroll:1});
      const expected=readFileSync(join(sourceRoot,component.asset));
      const bundled=readFileSync(join(build,'assets',component.asset));
      if(!expected.equals(bundled)||!expected.toString('utf8').includes(component.sentinel)) {
        throw Error('Editable recipe source mismatch: '+component.title);
      }
      await until('rendered recipe Dart source '+component.title,async()=>
        (await axNames()).find(n=>[n.name,n.value].some(t=>sourceText(t).includes(component.sentinel))));
      labels['recipe'+component.title.replaceAll(' ','')]={asset:component.asset,command:component.command,
        sha256:createHash('sha256').update(bundled).digest('hex'),exactBundleMatchesSource:true};
      await screenshot('docs-recipe-'+component.query.replaceAll(' ','-'));
      await catalogBack();
      await requireLabel(count);
    });
  }
}

async function runMotion(v, labels) {
  let motionStart;
  await step('Motion Studio initial', async () => {
    await nav('Motion studio');
    labels.motion = (await requireLabel('Glass in motion')).labels;
    await locate('Position 2 / 3', { content: true, scroll: 1 });
    motionStart = await screenshot('motion-initial');
  });
  await step('Motion Studio controlled selection and toolbar', async () => {
    await click('Far', { roles: ['radio', 'checkbox', 'button'], content: true, scroll: -1 });
    labels.motionFar = (await requireLabel('Position 3 / 3')).labels;
    await locate('Position 3 / 3', { content: true, scroll: 1 });
    const selected = await screenshot('motion-far');
    different(motionStart, selected, 'Motion selection');
    await button('Previous lens', -1);
    labels.motionPrevious = (await requireLabel('Position 2 / 3')).labels;
    await locate('Position 2 / 3', { content: true, scroll: 1 });
    different(selected, await screenshot('motion-previous'), 'Motion toolbar');
  });
  await step('Motion Studio retained-scene toggle', async () => {
    await requireLabel('Shared, static background', { contains: true });
    await click('Retained scene', { roles: ['switch', 'checkbox'], contains: true, content: true, scroll: 1 });
    labels.motionStandalone = (await requireLabel('Standalone ·', { contains: true })).labels;
    await screenshot('motion-standalone');
  });
  await step('Motion Studio bounded cohesion', async () => {
    await locate('Bounded cohesion', { content: true, scroll: 1 });
    await until('cohesion shader fetched', () => report.requests.some(r =>
      r.viewport === v.name && r.status === 200 && /\/packages\/droplets_ui\/shaders\/cohesion_edge_clear\.frag(?:\?|$)/.test(r.url)));
    // Require the explicit-source preparation to finish, not merely a
    // heading or an HTTP response. Scroll the stage and its controls into
    // view so any visible error/pending status is observable.
    await locate('Separation', { content: true, scroll: 1 });
    await absentLabel('Preparing retained optical source', { contains: true });
    const nodes = await axNames();
    if (candidates(nodes, 'Cohesion unavailable:', { contains: true }).length) {
      throw new Error('Cohesion reported unavailable');
    }
    labels.cohesion = nodes;
    await changeSeparation();
  });
}

async function runComponents(labels) {
  let closedMenu;
  await step('Components initial and anchored menu', async () => {
    await nav('Components');
    labels.components = (await requireLabel('Plan a journey')).labels;
    await screenshot('components-initial');
    await locate('Sort', { roles: ['button'], content: true, scroll: 1 });
    closedMenu = await screenshot('components-menu-closed');
    await button('Sort');
    labels.menu = (await requireLabel('Recently added')).labels;
    different(closedMenu, await screenshot('components-menu-open'), 'Anchored menu');
    await click('Recently added', { roles: ['button', 'menuitem'], contains: false });
    await absentLabel('Recently added');
  });
  await step('Components popover', async () => {
    await button('Guide', 1);
    labels.popover = (await requireLabel('Filter guide')).labels;
    await screenshot('components-popover');
    await click('Close guide', { roles: ['button'], contains: true });
    await absentLabel('Filter guide');
  });
  await step('Components native popup route', async () => {
    await click('Workspace options', { roles: ['button'], contains: true });
    labels.popup = (await requireLabel('Toggle details')).labels;
    await screenshot('components-popup');
    await click('Toggle details', { contains: false });
    await absentLabel('Toggle details');
  });
  await step('Components selection and expansion', async () => {
    // Native ListTile selection; no DOM edits or fabricated widget state.
    await click('Nuweiba', { content: true, scroll: 1 });
    await locate('Current filters', { contains: true, content: true, scroll: 1 });
    // The native popup's Toggle details action must have expanded the tile.
    await requireLabel('Details open', { contains: true });
    labels.review = (await requireLabel('Order: Recently added', { contains: true })).labels;
    await locate('Order: Recently added', { contains: true, content: true, scroll: 1 });
    await screenshot('components-review');
    await click('Current filters', { contains: true, content: true, scroll: -1 });
    await requireLabel('Expand to review', { contains: true });
    await click('Current filters', { contains: true, content: true });
    await requireLabel('Details open', { contains: true });
  });
  await step('Components nested route and return', async () => {
    await button('Open destination', 1);
    labels.destination = (await requireLabel('Selected destination preview')).labels;
    await requireLabel('Nuweiba');
    await screenshot('components-destination');
    await button('Back to workspace');
    await absentLabel('Selected destination preview');
    await locate('Open destination', { roles: ['button'], contains: true, actionable: true, content: true, scroll: 1 });
    labels.returned = await axNames();
    await screenshot('components-return');
  });
}
function waitExit(process, ms) {
  if (!process || process.exitCode !== null || process.signalCode !== null) return Promise.resolve(true);
  return new Promise(resolve => {
    const onExit = () => { clearTimeout(timer); resolve(true); };
    const timer = setTimeout(() => { process.off('exit', onExit); resolve(false); }, ms);
    process.once('exit', onExit);
  });
}
try {
  verifyBuildTree();
  activeStep = 'loopback server';
  checkpoint();
  server = createServer((req, res) => {
    try {
      const path = decodeURIComponent(new URL(req.url, 'http://127.0.0.1').pathname);
      const file = resolve(build, '.' + (path === '/' ? '/index.html' : path));
      const rel = relative(build, file);
      if (rel.startsWith('..') || isAbsolute(rel) || !existsSync(file) || !statSync(file).isFile()) {
        res.writeHead(404); res.end('Not found'); return;
      }
      res.writeHead(200, {
        'Content-Type': mime[extname(file)] ?? 'application/octet-stream',
        'Cache-Control': 'no-store',
        'Cross-Origin-Opener-Policy': 'same-origin',
        'Cross-Origin-Embedder-Policy': 'credentialless',
      });
      createReadStream(file).pipe(res);
    } catch { res.writeHead(400); res.end('Bad request'); }
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  origin = 'http://127.0.0.1:' + server.address().port;
  activeStep = 'Chrome DevToolsActivePort';
  child = spawn(chrome, [
    '--headless', ...(hardware
      ? ['--enable-gpu', ...(process.platform === 'darwin' ? ['--use-angle=metal', '--ignore-gpu-blocklist'] : [])]
      : ['--use-angle=swiftshader', '--enable-unsafe-swiftshader']),
    '--no-first-run', '--no-default-browser-check', '--disable-background-networking',
    '--remote-debugging-address=127.0.0.1', '--remote-debugging-port=0',
    '--window-size=1280,800', '--force-device-scale-factor=1',
    '--user-data-dir=' + profile, 'about:blank',
  ], { windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
  child.on('error', e => { childError = e; });
  child.stdout.on('data', logBrowser);
  child.stderr.on('data', logBrowser);
  report.ownedChromePid = child.pid;
  checkpoint();
  const port = await until('Chrome DevToolsActivePort', () => {
    if (childError) throw childError;
    const path = join(profile, 'DevToolsActivePort');
    if (!existsSync(path)) return null;
    const n = Number(readFileSync(path, 'utf8').split(/\r?\n/)[0]);
    return Number.isInteger(n) && n > 0 ? n : null;
  });
  activeStep = 'Browser renderer identity';
  const versionResponse = await fetch('http://127.0.0.1:' + port + '/json/version', { signal: AbortSignal.timeout(Math.min(5000, remaining())) });
  report.browserVersion = await versionResponse.json();
  browser = new Cdp(report.browserVersion.webSocketDebuggerUrl);
  {
    if(scope==='catalog'||scope==='docs') {
      await browser.send('Browser.grantPermissions',{origin,permissions:['clipboardReadWrite','clipboardSanitizedWrite']});
      report.clipboardPermissionScope=origin;
    }
    // DevToolsActivePort can appear before the GPU process reports its
    // renderer. Wait for a name only. A software renderer still fails below.
    const readGpu = async () => (await browser.send('SystemInfo.getInfo')).gpu;
    report.gpu = hardware
      ? await until('GPU renderer identity', async () => {
          const gpu = await readGpu();
          return gpu?.auxAttributes?.glRenderer?.trim() ? gpu : null;
        }, 5000)
      : await readGpu();
    const renderer = report.gpu?.auxAttributes?.glRenderer ?? '';
    report.gpuRenderer = renderer;
    if (hardware) assertHardwareRenderer(renderer);
  }
  activeStep = 'Chrome page target';
  checkpoint();
  const list = await until('Chrome page target', async () => {
    const response = await fetch('http://127.0.0.1:' + port + '/json/list',
      { signal: AbortSignal.timeout(Math.min(1000, remaining())) });
    const targets = await response.json();
    return targets.find(t => t.type === 'page' && t.url === 'about:blank');
  });
  page = new Cdp(list.webSocketDebuggerUrl, onEvent);
  activeStep = 'CDP domains and first-frame listener';
  checkpoint();
  for (const domain of ['Page', 'Runtime', 'Log', 'Network', 'Accessibility', 'DOM']) {
    await page.send(domain + '.enable');
  }
  await page.send('Network.setCacheDisabled', { cacheDisabled: true });
  await page.send('Network.setBypassServiceWorker', { bypass: true });
  await page.send('Fetch.enable', { patterns: [{ urlPattern: 'http://*' }, { urlPattern: 'https://*' }] });
  await page.send('Page.addScriptToEvaluateOnNewDocument', {
    source: "window.__liquidFirstFrame = false; window.addEventListener('flutter-first-frame', () => { window.__liquidFirstFrame = true; });",
  });
  for (const v of viewports) await runViewport(v);
  if (hardware) {
    if (report.browserEvents.some(event => event.args?.some?.(arg =>
      typeof arg === 'string' && /falling back to CPU-only rendering/i.test(arg)))) {
      throw new Error('Unexpected CPU-only Flutter fallback in hardware mode');
    }
    report.browserMode = 'headless hardware verified; functional evidence only';
  }
  verifyBuildTree();
  if (report.errors.length || report.blockedExternal.length) {
    throw new Error('Browser runtime/network errors or external resource requests; see report');
  }
  report.status = report.catalogFailures?.length ? 'partial' : 'passed';
} catch (e) {
  report.failure = String(e.stack ?? e);
  report.failedAt = { viewport: activeViewport?.name ?? null, step: activeStep };
  checkpoint();
  // Retain bounded diagnostic evidence even when the functional deadline
  // elapsed. A failure screenshot is never counted as a passing capture.
  if (page) {
    try { report.failureLabels = await axNames(2000); } catch (error) {
      report.failureLabelsError = String(error);
    }
    try {
      const result = await page.send('Page.captureScreenshot', {
        format: 'png', fromSurface: true, captureBeyondViewport: false,
      }, 2000);
      const bytes = Buffer.from(result.data, 'base64');
      writeFileSync(join(out, 'failure.png'), bytes);
      report.failureScreenshot = pngStats(bytes);
    } catch (error) { report.failureScreenshotError = String(error); }
  }
} finally {
  // Only close the owned headless instance. The user's Chrome is untouched.
  if (page) {
    try { await page.send('Browser.close', {}, 2000); } catch {}
    try { page.close(); } catch {}
  }
  if (browser) {
    if (!page) { try { await browser.send('Browser.close', {}, 2000); } catch {} }
    try { browser.close(); } catch {}
  }
  if (child && !await waitExit(child, 3000)) {
    if (process.platform === 'win32' && child.pid) {
      spawnSync('taskkill.exe', ['/PID', String(child.pid), '/T', '/F'],
        { windowsHide: true, timeout: 3000 });
    } else child.kill('SIGKILL');
    if (!await waitExit(child, 3000)) {
      report.status = 'failed';
      report.cleanupFailure = 'Owned browser did not exit';
    }
  }
  if (server) {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
  }
  try { rmSync(temp, { recursive: true, force: true, maxRetries: 3, retryDelay: 100 }); }
  catch (e) {
    report.status = 'failed';
    report.cleanupFailure = String(e);
    report.retainedTemp = temp;
  }
  report.completedUtc = new Date().toISOString();
  writeFileSync(join(out, 'chrome.log'), browserLog);
  writeFileSync(join(out, 'report.json'), JSON.stringify(report, null, 2) + '\n');
  console.log(report.status + ': ' + join(out, 'report.json'));
  if (report.status !== 'passed') process.exitCode = 1;
}
