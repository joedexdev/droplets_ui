import test from 'node:test';
import assert from 'node:assert/strict';
import {standardSample,bracketFrame,pngDimensions} from './catalog_standard_motion_capture.mjs';

const asset='lib/catalog_variants/button_clear_demo.dart';
const origin=1700000000000;
const sample=(start,end)=>({start,end,timeOrigin:origin,
  browser:{url:'http://127.0.0.1:8080/',w:1200,h:900,dpr:1,prefersReducedMotion:false},
  flutter:{asset,stageCount:1,semanticsEnabled:false,platformAccessibleNavigation:false,
    platformDisableAnimations:false,mediaAccessibleNavigation:false,mediaDisableAnimations:false,
    theme:'light',viewport:{w:1200,h:900,dpr:1},rect:{x:345.5,y:140,w:758,h:384},
    clip:{x:0,y:64,w:1200,h:836},visibleFraction:1}});
const frame=(t,width=1200,height=900)=>({metadata:{timestamp:(origin+t)/1000},width,height});

test('policy requires actual Flutter and browser witnesses, not merely CSS preference',()=>{
  assert.equal(standardSample(sample(0,2),asset),true);
  for(const key of ['semanticsEnabled','platformAccessibleNavigation','platformDisableAnimations',
    'mediaAccessibleNavigation','mediaDisableAnimations']){
    const s=sample(0,2);s.flutter[key]=true;
    assert.equal(standardSample(s,asset),false,key);
    delete s.flutter[key];assert.equal(standardSample(s,asset),false,key+' absent');
  }
  const s=sample(0,2);s.browser.prefersReducedMotion=true;
  assert.equal(standardSample(s,asset),false);
});
test('actual adjacent clock brackets accept fractional geometry without rounding',()=>{
  const b=bracketFrame(frame(25),[sample(0,5),sample(50,55)],asset);
  assert.equal(b.beforeIndex,0);assert.equal(b.afterIndex,1);assert.equal(b.spanMs,55);
  assert.ok(Math.abs(b.pageTime-25)<1);
});
test('reject unbracketed, ambiguous clock, geometry changes, reduced policy, downscaled frames',()=>{
  assert.equal(bracketFrame(frame(3),[sample(0,5),sample(50,55)],asset),null);
  assert.equal(bracketFrame(frame(50),[sample(0,5),sample(50,55)],asset),null);
  assert.equal(bracketFrame(frame(25),[sample(0,5),sample(300,305)],asset),null);
  assert.equal(bracketFrame(frame(25),[sample(0,5),sample(4,55)],asset),null);
  assert.equal(bracketFrame(frame(25,600,450),[sample(0,5),sample(50,55)],asset),null);
  for(const change of [s=>s.flutter.rect.x+=0.5,s=>s.flutter.theme='dark',
    s=>s.flutter.mediaAccessibleNavigation=true,s=>s.timeOrigin+=1,s=>s.browser.url+='other']){
    const s=sample(50,55);change(s);
    assert.equal(bracketFrame(frame(25),[sample(0,5),s],asset),null);
  }
});
test('PNG header preserves physical dimensions and rejects invalid input',()=>{
  const png=Buffer.alloc(33);Buffer.from('89504e470d0a1a0a','hex').copy(png);
  png.writeUInt32BE(13,8);png.write('IHDR',12);png.writeUInt32BE(786,16);png.writeUInt32BE(1704,20);
  assert.deepEqual(pngDimensions(png),{width:786,height:1704});
  assert.throws(()=>pngDimensions(Buffer.alloc(33)),/Invalid PNG/);
});
