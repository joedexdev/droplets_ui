import assert from 'node:assert/strict';
import test from 'node:test';
import {runCatalogInteraction} from './catalog_interactions.mjs';

// Synthetic CDP transport: the two More centers use the expanded/collapsed
// geometry derived from Source33's actual toolbar. This is not a Flutter run
// or proof that pointer relocation caused the retained browser failures.
function fixture({unstable=false,ambiguous=false,menuWorks=true,mode='mouse'}={}){
  const asset='lib/catalog_variants/button_group_basic_demo.dart';
  let status='',focused='',open=false,expanded=true,pressed=null,hoveredMore=false;
  const trace=[];
  const row=(name,role,id,properties={})=>({name,role,backendDOMNodeId:id,properties});
  const rect=(x,width=40,y=332,height=32)=>({left:x-width/2,right:x+width/2,top:y-height/2,bottom:y+height/2,width,height});
  const bounds=id=>({1:rect(649.733,98),2:rect(751,98),3:rect(824.407,32),
    4:rect(expanded?899.475:876.407),5:rect(880,100,390),6:rect(970),
    99:{left:500,right:1050,top:200,bottom:600,width:550,height:400}})[id];
  const buttons=['Archive','Report','Snooze','More message actions'];
  const api={
    stageAsset:asset,viewport:{width:1200,height:900},articleOptions:{scrollAttempts:0},
    async axNames(){return [row('Live preview: '+asset,'group',99),
      ...buttons.map((name,i)=>row(name,'button',i+1,{focusable:true,focused:focused===name})),
      ...(hoveredMore&&ambiguous?[row(buttons[3],'button',6)]:[]),
      ...(status?[row(status,'StaticText',10)]:[]),...(open?[row('Mark as read','menuitem',5)]:[])];},
    async nodeRect(node){return bounds(node.backendDOMNodeId);},
    visibleRect(){return true;},async wheel(){throw Error('Unexpected scroll');},async pause(){},
    async until(label,observe){const result=await observe();if(!result)throw Error('Timed out: '+label);return result;},
    async screenshot(){return {sha256:'synthetic'};},
    page:{async send(method,args){
      if(method==='Input.dispatchKeyEvent'&&args.type==='rawKeyDown'){
        if(args.key==='ArrowRight'&&focused==='Archive')focused='Report';
        if(args.key==='Enter'&&focused==='Report')status='Reported';
      }
      const type=args.type;
      if(type==='mouseMoved'&&status==='Snoozed'&&!open&&args.x>850){
        hoveredMore=true;expanded=unstable?!expanded:false;
      }
      if(type==='mousePressed'||type==='touchStart'){
        const p=type==='touchStart'?args.touchPoints[0]:args;
        pressed=[1,2,3,4,5].find(id=>{const r=bounds(id);return (id!==5||open)&&p.x>r.left&&p.x<r.right&&p.y>r.top&&p.y<r.bottom;});
        trace.push({type,id:pressed,x:p.x});
      }
      if(type==='mouseReleased'||type==='touchEnd'){
        if(pressed===1){focused='Archive';status='Archived';}
        if(pressed===2){focused='Report';status='Reported';}
        if(pressed===3){focused='Snooze';status='Snoozed';}
        if(pressed===4&&menuWorks){open=true;focused='More message actions';}
        if(pressed===5){open=false;status='Marked read';}
        pressed=null;
      }
      return {};
    }},
  };
  return {trace,run:()=>runCatalogInteraction(api,{asset,prefix:'group-fixture',inputMode:mode})};
}

test('More reacquires the moved semantic target and issues one trusted press',async()=>{
  const {run,trace}=fixture();const result=await run();
  assert.equal(result.status,'state-witnessed');
  const open=result.steps.find(step=>step.phase==='open');
  assert.equal(open.mouseTargetObservations[0].rect.left,879.475);
  assert.equal(open.mouseTargetObservations.at(-1).kind,'pre-press');
  assert.equal(open.target.rect.left,856.407);
  assert.equal(open.inputs.filter(i=>i.kind==='down').length,1);
  assert.deepEqual(trace.filter(i=>i.id===4),[{type:'mousePressed',id:4,x:876.407}]);
  assert.equal(JSON.parse(result.steps.find(step=>step.phase==='selected').after[0]).name,'Marked read');
});

for(const condition of ['unstable','ambiguous']){
  test('More fails closed without a press when target is '+condition,async()=>{
    const {run,trace}=fixture({[condition]:true});const result=await run();
    assert.equal(result.status,'partial');
    const open=result.steps.find(step=>step.phase==='open');
    assert.match(open.error,condition==='unstable'?/geometry did not settle/:/Ambiguous visible target/);
    assert.equal(open.inputs.some(i=>i.kind==='down'),false);
    assert.equal(trace.some(i=>i.id===4),false);
  });
}

test('settled geometry cannot replace the actual menu witness',async()=>{
  const {run,trace}=fixture({menuWorks:false});const result=await run();
  assert.equal(result.status,'partial');
  assert.match(result.steps.find(step=>step.phase==='open').error,/catalog witness open/);
  assert.equal(trace.filter(i=>i.id===4).length,1);
});

test('touch path keeps its single ordinary press and menu callback',async()=>{
  const {run,trace}=fixture({mode:'touch'});const result=await run();
  assert.equal(result.status,'state-witnessed');
  const open=result.steps.find(step=>step.phase==='open');
  assert.equal(open.mouseTargetObservations,undefined);
  assert.deepEqual(trace.filter(i=>i.id===4),[{type:'touchStart',id:4,x:899.475}]);
});
