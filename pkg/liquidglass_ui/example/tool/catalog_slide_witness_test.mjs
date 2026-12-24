import assert from 'node:assert/strict';
import test from 'node:test';
import { runCatalogInteraction } from './catalog_interactions.mjs';

// Exercise the real recipe/executor with a deterministic transport fixture.
// This verifies observation ordering and failure behavior, not browser parity.
function fixture({mirror=true, confirmAt='held', inputMode='mouse', staleOutsideStage=false, stageReader=true,
  acquisition,scrollAttempts=0}={}) {
  let held=false, moves=0, confirmed=false, reset=false, wheels=0;
  const asset='lib/catalog_variants/slide_to_confirm_'+(mirror?'mirror':'compact')+'_demo.dart';
  const config=()=>acquisition?.(wheels)??{};
  const targetRect={left:300,top:200,right:588,bottom:296,width:288,height:96};
  const stageRect={left:280,top:180,right:608,bottom:316,width:328,height:136};
  const trace=[];
  const api={
    viewport:{width:1200,height:900},
    async axNames(scoped=false){
      trace.push({kind:'ax',held,moves,confirmed});
      const nodes=[{
        name:mirror?'Slide to stop':confirmed&&!reset?'Sent Confirmed':'Send',
        role:!mirror&&confirmed&&!reset?'StaticText':'slider',value:1,backendDOMNodeId:1,properties:{},
      }];
      if(acquisition){
        const c=config();
        if(c.targets)nodes.splice(0,1,...c.targets);
        for(let i=0;i<(c.stageCount??1);i++){
          nodes.push({name:'Live preview: '+asset,role:'group',backendDOMNodeId:100+i,properties:{}});
        }
      }
      if(mirror){
        nodes.push({name:'Alarm stop confirmations: '+Number(confirmed),
          role:'generic',backendDOMNodeId:2,properties:{}});
      }
      if(staleOutsideStage&&!scoped){
        nodes.push({name:'Sent Confirmed',role:'StaticText',backendDOMNodeId:99,properties:{}});
      }
      return nodes;
    },
    page:{async send(method,args){
      if(method==='DOM.resolveNode')return {object:{objectId:'1'}};
      if(method==='Runtime.callFunctionOn')return {result:{value:'0%'}};
      if(method==='Runtime.releaseObject'||method==='Emulation.setTouchEmulationEnabled')return {};
      const type=args.type;
      if(type==='mousePressed'||type==='touchStart')held=true;
      if(held&&(type==='mouseMoved'||type==='touchMove')){
        moves++;
        if(moves===10&&confirmAt==='held')confirmed=true;
      }
      if(type==='mouseReleased'||type==='touchEnd'||type==='touchCancel'){
        held=false;
        if(confirmAt==='released')confirmed=true;
      }
      trace.push({kind:type,held,moves,confirmed});
      return {};
    }},
    async nodeRect(node){
      const c=config();
      if(node.backendDOMNodeId>=100)return c.stageUnavailable?null:stageRect;
      if(c.rectError)throw Error(c.rectError);
      if(c.rectUnavailable)return null;
      return c.rect??targetRect;
    },
    visibleRect(){return !config().invisible;},
    async wheel(){wheels++;trace.push({kind:'wheel'});},
    async pause(){},
    async until(label,observe){
      if(!mirror&&label==='catalog witness reset'&&!held&&confirmed)reset=true;
      const result=await observe();
      if(!result)throw Error('Timed out: '+label);
      return result;
    },
    async screenshot(name){trace.push({kind:'screenshot',name,held});return {sha256:'fixture'};},
  };
  if(acquisition){
    api.stageAsset=asset;
    api.articleOptions={scrollAttempts};
  }
  if(stageReader)api.stageAXNames=()=>api.axNames(true);
  const run=()=>runCatalogInteraction(api,{
    asset,
    prefix:'test-slide',inputMode,
  });
  return {run,trace};
}

for(const inputMode of ['mouse','touch']){
  test('mirror observes real transport AX before release ('+inputMode+')',async()=>{
    const {run,trace}=fixture({inputMode});
    const result=await run();
    assert.equal(result.status,'state-witnessed');
    const step=result.steps[0];
    assert.equal(step.targetAcquisitionObservations[0].reason,'unique-visible');
    assert.deepEqual(step.before,[JSON.stringify({name:'Alarm stop confirmations: 0'})]);
    assert.deepEqual(step.heldWitness.after,[JSON.stringify({name:'Alarm stop confirmations: 1'})]);
    assert.deepEqual(step.after,step.heldWitness.after);
    const release=step.inputs.find(i=>i.kind==='up');
    assert.ok(step.heldWitness.atMs<=release.atMs);
    const observed=trace.findIndex(e=>e.kind==='ax'&&e.held&&e.confirmed);
    const capture=trace.findIndex(e=>e.kind==='screenshot'&&e.name.endsWith('-held'));
    assert.ok(observed>=0&&observed<capture);
  });
}

test('mirror blocks a confirmation that only arrives on release',async()=>{
  const {run}=fixture({confirmAt:'released'});
  const result=await run();
  assert.equal(result.status,'partial');
  const step=result.steps[0];
  assert.equal(step.status,'blocked');
  assert.match(step.error,/held witness/);
  assert.equal(step.heldWitness,undefined);
  assert.ok(step.inputs.some(i=>i.kind==='cancel'));
});

test('compact observes locked non-slider success before screenshot and actual idle after release',async()=>{
  const {run,trace}=fixture({mirror:false});
  const result=await run();
  assert.equal(result.status,'state-witnessed');
  const step=result.steps[0];
  assert.equal(JSON.parse(step.heldWitness.after[0]).name,'Sent Confirmed');
  assert.equal(JSON.parse(step.heldWitness.after[0]).role,'StaticText');
  assert.deepEqual(step.after,step.heldWitness.after);
  assert.ok(trace.some(e=>e.kind==='ax'&&e.held&&e.confirmed));
  assert.equal(result.steps[1].phase,'reset');
  assert.equal(JSON.parse(result.steps[1].after[0]).name,'Send');
  assert.equal(JSON.parse(result.steps[1].after[0]).role,'slider');
});

test('compact does not accept release-only confirmation as endpoint success',async()=>{
  const {run}=fixture({mirror:false,confirmAt:'released'});
  const result=await run();
  assert.equal(result.status,'partial');
  assert.match(result.steps[0].error,/held witness/);
  assert.equal(result.steps[0].heldWitness,undefined);
});

test('compact ignores a stale success outside the actual stage',async()=>{
  const {run}=fixture({mirror:false,staleOutsideStage:true});
  const result=await run();
  assert.equal(result.status,'state-witnessed');
  assert.deepEqual(result.steps[0].before,[]);
  assert.equal(JSON.parse(result.steps[0].heldWitness.after[0]).name,'Sent Confirmed');
});

test('compact rejects stale outside-stage success without real held confirmation',async()=>{
  const {run}=fixture({mirror:false,confirmAt:'released',staleOutsideStage:true});
  const result=await run();
  assert.equal(result.status,'partial');
  assert.match(result.steps[0].error,/held witness/);
  assert.equal(result.steps[0].heldWitness,undefined);
});

test('compact fails closed without an actual stage AX reader',async()=>{
  const {run}=fixture({mirror:false,stageReader:false});
  const result=await run();
  assert.equal(result.status,'partial');
  assert.match(result.steps[0].error,/stage AX reader unavailable/);
  assert.deepEqual(result.steps[0].inputs,[]);
});

const mirrorNode=(backendDOMNodeId,properties={})=>({
  name:'Slide to stop',role:'slider',value:1,backendDOMNodeId,properties,
});
const ownerRect={left:300,top:200,right:588,bottom:296,width:288,height:96,
  geometryWitness:{kind:'flutter-semantic-incrementable-owner',inputDisabled:false,ownerId:'fixture-owner'}};

for(const [label,config,reason,candidateReason] of [
  ['missing stage',{stageCount:0},'stage-root-count','not-inspected'],
  ['duplicate stage',{stageCount:2},'stage-root-count','not-inspected'],
  ['missing stage rect',{stageUnavailable:true},'stage-rect-unavailable','not-inspected'],
  ['missing backend node',{targets:[mirrorNode(undefined)]},'all-matches-rejected','no-backend-node'],
  ['disabled input',{targets:[mirrorNode(1,{disabled:true})]},'all-matches-rejected','disabled-without-eligible-owner'],
  ['missing target rect',{rectUnavailable:true},'all-matches-rejected','target-rect-unavailable'],
  ['target DOM error',{rectError:'fixture DOM failure'},'all-matches-rejected','target-rect-unavailable'],
  ['outside stage',{rect:{...ownerRect,left:100,right:388}},'all-matches-rejected','outside-stage'],
  ['outside viewport',{rect:ownerRect,invisible:true},'no-visible-candidate','outside-visible-viewport'],
  ['missing role match',{targets:[]},'no-matching-node',null],
]){
  test('mirror acquisition records '+label+' without input',async()=>{
    const {run,trace}=fixture({inputMode:'touch',acquisition:()=>config});
    const result=await run();
    const step=result.steps[0];
    assert.equal(result.status,'partial');
    assert.equal(step.status,'blocked');
    assert.match(step.error,/No unique visible semantic target/);
    assert.deepEqual(step.inputs,[]);
    assert.ok(!trace.some(e=>e.kind==='touchStart'));
    assert.equal(step.targetAcquisitionObservations.length,1);
    const [o]=step.targetAcquisitionObservations;
    assert.equal(o.reason,reason);
    assert.equal(o.stage.count,config.stageCount??1);
    assert.equal(o.candidates[0]?.reason??null,candidateReason);
    if(config.rectError)assert.equal(o.candidates[0].error,'Error: fixture DOM failure');
    if(config.rect)assert.deepEqual(o.candidates[0].rect,config.rect);
  });
}

test('mirror diagnostics preserve scroll retry and real held confirmation',async()=>{
  const {run,trace}=fixture({inputMode:'touch',scrollAttempts:1,
    acquisition:i=>i===0?{rectUnavailable:true}:{rect:ownerRect}});
  const result=await run();
  assert.equal(result.status,'state-witnessed');
  const step=result.steps[0];
  assert.deepEqual(step.targetAcquisitionObservations.map(o=>o.reason),
    ['all-matches-rejected','unique-visible']);
  assert.deepEqual(step.targetAcquisitionObservations[1].candidates[0].rect,ownerRect);
  assert.equal(trace.filter(e=>e.kind==='wheel').length,1);
  assert.equal(step.inputs.filter(i=>i.kind==='down').length,1);
  assert.deepEqual(step.heldWitness.after,[JSON.stringify({name:'Alarm stop confirmations: 1'})]);
});

test('mirror diagnostics bound retained rows and existing scroll attempts',async()=>{
  const {run,trace}=fixture({inputMode:'touch',scrollAttempts:99,
    acquisition:()=>({targets:Array.from({length:20},(_,i)=>mirrorNode(i+3,{disabled:true}))})});
  const result=await run();
  const step=result.steps[0];
  assert.equal(result.status,'partial');
  assert.deepEqual(step.inputs,[]);
  assert.equal(step.targetAcquisitionObservations.length,15);
  assert.equal(trace.filter(e=>e.kind==='wheel').length,14);
  for(const o of step.targetAcquisitionObservations){
    assert.equal(o.matchingCount,20);
    assert.equal(o.candidates.length,8);
    assert.ok(o.candidates.every(c=>c.reason==='disabled-without-eligible-owner'));
  }
});

test('mirror accepts Flutter pointer-mode disabled slider proxy with eligible owner geometry',async()=>{
  const pointerProxyRect={...ownerRect,geometryWitness:{
    kind:'flutter-semantic-incrementable-owner',inputDisabled:true,ownerId:'fixture-owner'}};
  const {run,trace}=fixture({inputMode:'touch',scrollAttempts:1,
    acquisition:i=>i===0?{rect:ownerRect,invisible:true}:
      {targets:[mirrorNode(1,{disabled:true})],rect:pointerProxyRect}});
  const result=await run();
  assert.equal(result.status,'state-witnessed');
  const step=result.steps[0];
  assert.equal(trace.filter(e=>e.kind==='wheel').length,1);
  assert.equal(step.inputs.filter(i=>i.kind==='down').length,1);
  assert.deepEqual(step.heldWitness.after,[JSON.stringify({name:'Alarm stop confirmations: 1'})]);
});

test('compact does not emit mirror acquisition diagnostics',async()=>{
  const {run}=fixture({mirror:false});
  const result=await run();
  assert.equal(result.status,'state-witnessed');
  assert.ok(result.steps.every(s=>s.targetAcquisitionObservations===undefined));
});
