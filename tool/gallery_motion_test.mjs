import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { freezeAnimations, compareMotion } from './gallery_motion.mjs';

const frames = [0,16,32].map((time,id) => ({id,time,phase:id ? 'hover' : 'rest'}));
const pixels = (r,f) => (i,key) => ({
  width:1, height:1, data:[(key === 'r' ? r : f)[i],0,0,255],
});

test('static differences cancel when timing and deltas match', () => {
  const report = compareMotion(frames, frames, pixels([1,21,21],[11,31,31]));
  assert.equal(report.timingMs, 0);
  assert.equal(report.motionError, 0);
});

test('one delayed frame with identical endpoints costs 16 ms', () => {
  const report = compareMotion(frames, frames, pixels([0,30,30],[0,0,30]));
  assert.equal(report.timingMs, 16);
  assert.equal(report.motionError, 1);
  assert.equal(report.phases[0].timingMs,16);
  assert.equal(report.phases[0].motionError,1);
});

test('a motion mismatch confined to one icon is retained in the local report', () => {
  const read = (i,key) => {
    const data = new Uint8Array(32*16*4);
    for (let y=0; y<16; y++) for (let x=16; x<32; x++) {
      data[(y*32+x)*4] = (key === 'r' ? [0,100,100] : [100,0,0])[i];
    }
    return {width:32,height:16,data};
  };
  const report = compareMotion(frames,frames,read);
  assert.deepEqual(report.worstTile,{error:1,x:16,y:0,time:16});
});

test('opposite changes are detected even with identical timing', () => {
  const report = compareMotion(frames, frames, pixels([0,30,30],[30,0,0]));
  assert.equal(report.timingMs, 0);
  assert.equal(report.motionError, 1);
});

test('reject stale, stationary and misaligned pairs', () => {
  const read = pixels([1,1,1],[0,1,2]);
  assert.throws(() => compareMotion(frames,frames,read), /Stationary/);
  assert.throws(() => compareMotion(frames,frames.slice(1),read), /Incomplete/);
  for (const change of [{phase:'leave'}, {time:32}, {id:3}]) {
    const other = frames.with(1,{...frames[1],...change});
    assert.throws(() => compareMotion(frames,other,read), /Unpaired/);
  }
  assert.throws(() => compareMotion(frames,frames,(i,k) =>
    ({...read(i,k),width:i+1})), /Size mismatch/);
});

// Exercise the browser-side clock against animations created after warm-up.
// This catches unsynchronised CSS motion even when JS frame timestamps agree.
test('CSS transitions follow the sampled clock across late creation and retargeting', async () => {
  let now = 2400;
  const animations = [];
  const calls = [];
  const shadowAnimations = [];
  const shadow = {querySelectorAll:() => [
    {getAnimations:() => shadowAnimations},
  ]};
  const realm = vm.createContext({window:{}, performance:{now:() => now},
    document:{getAnimations:() => animations,
      querySelectorAll:() => [{shadowRoot:shadow}]}});
  const page = {
    context:() => ({newCDPSession:async () => ({send:async (...args) => calls.push(args)})}),
    evaluate:async fn => vm.runInContext('(' + fn.toString() + ')()',realm),
  };
  await freezeAnimations(page);
  assert.deepEqual(calls,[['Animation.enable'],['Animation.setPlaybackRate',{playbackRate:0}]]);
  const sync = () => realm.window.syncMotion();
  const transition = {playState:'running',currentTime:0,transitionProperty:'width'};
  animations.push(transition);
  const digit = {playState:'running',currentTime:0};
  shadowAnimations.push(digit);
  sync();
  now += 16;
  assert.equal(sync().css[0][1],16);
  now += 32;
  sync();
  assert.equal(transition.currentTime,48);
  assert.equal(digit.currentTime,48);
  const replacement = {playState:'running',currentTime:4,transitionProperty:'width'};
  animations.splice(0,1,replacement);
  sync();
  now += 16;
  sync();
  assert.equal(replacement.currentTime,20);
  replacement.playState = 'paused';
  now += 160;
  sync();
  assert.equal(replacement.currentTime,20);
  await freezeAnimations(page);
  assert.equal(sync().now,0);
});
