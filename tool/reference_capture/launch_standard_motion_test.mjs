import test from 'node:test';
import assert from 'node:assert/strict';
import {resolve} from 'node:path';
import {parseArgs,requestMember,pngSize,validatePoint,verifyCapture} from './launch_standard_motion.mjs';

const args=['--preparation','prep.json','--browser','chrome.exe','--out','out'];
test('launcher rejects unbounded or duplicate parameters',()=>{
  assert.equal(parseArgs(args).timeout,900);
  assert.throws(()=>parseArgs([...args,'--timeout','1801']),/Invalid timeout/);
  assert.throws(()=>parseArgs([...args,'--out','other']),/Unknown\/duplicate/);
  assert.throws(()=>parseArgs([...args,'--force-reduced-motion','false']),/Unknown\/duplicate/);
});

test('loopback static server only accepts exact host, methods and manifested members',()=>{
  const origin='http://127.0.0.1:8312',host='127.0.0.1:8312',files={'index.html':{},'assets/foo.png':{}};
  assert.equal(requestMember('GET',host,'/',origin,files),'index.html');
  assert.equal(requestMember('HEAD',host,'/assets/foo.png?v=1',origin,files),'assets/foo.png');
  for(const [method,h,path] of [['GET','example.org','/',],['GET',host,'http://example.org/'],
    ['CONNECT',host,'/'],['POST',host,'/'],['GET',host,'/assets/%2e%2e/index.html'],
    ['GET',host,'/assets%5cfoo.png'],['GET',host,'/missing'],['GET',host,'//index.html'],['GET',host,'/%ZZ']]){
    assert.equal(requestMember(method,h,path,origin,files),null,path);
  }
});

const viewport={url:'http://127.0.0.1:8312/',w:1000,h:800,dpr:2,prefersReducedMotion:false};
test('navigation requires fresh, unused screenshot and actual matching CSS viewport',()=>{
  const shot={id:'s001',viewport,timestamp:1000,used:false};
  assert.deepEqual(validatePoint(shot,'s001','300.5','400',viewport,1001),[300.5,400]);
  assert.throws(()=>validatePoint(shot,'s002','300','400',viewport,1001),/new screenshot/);
  assert.throws(()=>validatePoint(shot,'s001','1500','400',viewport,1001),/outside/);
  assert.throws(()=>validatePoint(shot,'s001','300','400',{...viewport,dpr:1},1001),/viewport/);
  assert.throws(()=>validatePoint(shot,'s001','300','400',viewport,181001),/expired/);
  shot.used=true;assert.throws(()=>validatePoint(shot,'s001','300','400',viewport,1001),/new screenshot/);
});

test('physical screenshot dimensions retained',()=>{
  const png=Buffer.alloc(33);Buffer.from('89504e470d0a1a0a','hex').copy(png);
  png.writeUInt32BE(13,8);png.write('IHDR',12);png.writeUInt32BE(2000,16);png.writeUInt32BE(1600,20);
  assert.deepEqual(pngSize(png),{width:2000,height:1600});
  assert.throws(()=>pngSize(Buffer.alloc(33)),/Invalid screenshot/);
});

test('capture acceptance requires exact source, pointer, actual policy and scope',()=>{
  const expected={asset:'lib/catalog_variants/button_clear_demo.dart',assetSha256:'asset',observerSha256:'observer',
    runnerSha256:'runner',url:viewport.url,sourceRoot:resolve('source'),seconds:4,point:[200,400],viewport};
  const flutter={asset:expected.asset,stageCount:1,semanticsEnabled:false,platformAccessibleNavigation:false,
    platformDisableAnimations:false,mediaAccessibleNavigation:false,mediaDisableAnimations:false};
  const report={...expected,status:'standard-motion-samples-retained',postInputBracketedFrames:2,errors:[],dropped:0,
    phase:null,renderer:null,sourceFrameSha256:null,samples:[{browser:viewport,flutter},{browser:viewport,flutter}]};
  verifyCapture(report,expected);
  assert.throws(()=>verifyCapture({...report,status:'partial'},expected),/did not retain/);
  assert.throws(()=>verifyCapture({...report,runnerSha256:'wrong'},expected),/did not retain/);
  assert.throws(()=>verifyCapture({...report,point:[201,400]},expected),/did not retain/);
  assert.throws(()=>verifyCapture({...report,phase:17},expected),/did not retain/);
  for(const key of ['semanticsEnabled','platformAccessibleNavigation','platformDisableAnimations','mediaAccessibleNavigation','mediaDisableAnimations']){
    assert.throws(()=>verifyCapture({...report,samples:[report.samples[0],{browser:viewport,flutter:{...flutter,[key]:true}}]},expected),/policy\/viewport/);
  }
});
