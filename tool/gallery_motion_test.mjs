import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {
  freezeAnimations,
  detachCdpSession,
  compareMotion,
  traceMotion,
  NEW_SIX_RECIPES,
} from './gallery_motion.mjs';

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

test('CDP sessions are reused, detached explicitly, and cleaned up on page close', async () => {
  let created = 0;
  let detached = 0;
  const sends = [];
  const closeHandlers = [];
  const realm = vm.createContext({
    window:{},
    performance:{now:() => 100},
    document:{getAnimations:() => [], querySelectorAll:() => []},
  });
  const page = {
    once:(event, fn) => { if (event === 'close') closeHandlers.push(fn); },
    context:() => ({
      newCDPSession:async () => {
        created++;
        return {
          send:async (...args) => sends.push(args),
          detach:async () => { detached++; },
        };
      },
    }),
    evaluate:async (fn, arg) => vm.runInContext(
      '(' + fn.toString() + ')(' + JSON.stringify(arg) + ')', realm,
    ),
  };
  await freezeAnimations(page);
  await freezeAnimations(page, { resetClock: false });
  assert.equal(created, 1);
  assert.equal(sends.length, 2);
  assert.equal(detached, 0);
  assert.equal(closeHandlers.length, 1);
  assert.equal(await detachCdpSession(page), true);
  assert.equal(await detachCdpSession(page), false);
  assert.equal(detached, 1);

  await freezeAnimations(page);
  assert.equal(created, 2);
  assert.equal(closeHandlers.length, 2);
  closeHandlers[1]();
  await Promise.resolve();
  assert.equal(detached, 2);
});

test('freezeAnimations resetClock false preserves clock origin and skips paused CSS transitions', async () => {
  let now = 1000;
  const animations = [
    { playState: 'running', currentTime: 0, transitionProperty: 'opacity' },
    { playState: 'paused', currentTime: 12, transitionProperty: 'transform' },
  ];
  const realm = vm.createContext({
    window:{},
    performance:{now:() => now},
    document:{getAnimations:() => animations, querySelectorAll:() => []},
  });
  const page = {
    context:() => ({ newCDPSession:async () => ({ send:async () => {} }) }),
    evaluate:async (fn, arg) => vm.runInContext(
      '(' + fn.toString() + ')(' + JSON.stringify(arg) + ')', realm,
    ),
  };
  await freezeAnimations(page);
  now += 32;
  await freezeAnimations(page, { resetClock: false });
  const state = realm.window.syncMotion();
  assert.equal(state.now, 32);
  assert.deepEqual(JSON.parse(JSON.stringify(state.css)), [['opacity', 32]]);
  assert.deepEqual(JSON.parse(JSON.stringify(state.paused)), [['transform', 12]]);
  assert.equal(animations[0].currentTime, 32);
  assert.equal(animations[1].currentTime, 12);
});

test('compareMotion flags an unresponsive Flutter phase and reports energyRatio', () => {
  const multiFrames = [
    { id: 0, time: 0, phase: 'rest' },
    { id: 1, time: 16, phase: 'frosted' },
    { id: 2, time: 32, phase: 'liquid' },
  ];
  const read = (i, key) => ({
    width: 1,
    height: 1,
    data: [(key === 'r' ? [0, 40, 80] : [0, 20, 20])[i], 0, 0, 255],
  });
  const report = compareMotion(multiFrames, multiFrames, read);
  assert.equal(report.referenceChanged, true);
  assert.equal(report.flutterChanged, true);
  assert.equal(report.energyRatio, 0.25);
  assert.deepEqual(report.unresponsivePhases, ['liquid']);
  assert.equal(report.phases[0].energyRatio, 0.5);
  assert.equal(report.phases[0].unresponsive, false);
  assert.equal(report.phases[1].energyRatio, 0);
  assert.equal(report.phases[1].unresponsive, true);
});

test('NEW_SIX_RECIPES cover all six demos and enforce the 680x520 viewport guard', async () => {
  const expected = [
    'glass-carousel-basic',
    'glass-carousel-vertical',
    'glass-tab-bar-basic',
    'glass-tab-bar-lens',
    'glass-tabs-vertical',
    'glass-select-search',
  ];
  assert.deepEqual(Object.keys(NEW_SIX_RECIPES).sort(), expected.sort());

  let time = 0;
  const actions = [];
  const realm = vm.createContext({
    window:{},
    performance:{now:() => time},
    document:{getAnimations:() => [], querySelectorAll:() => []},
  });
  const page = {
    context:() => ({ newCDPSession:async () => ({ send:async () => {} }) }),
    evaluate:async (fn, arg) => vm.runInContext(
      '(' + fn.toString() + ')(' + JSON.stringify(arg) + ')', realm,
    ),
    clock:{ runFor:async ms => { time += ms; } },
    mouse:{
      move:async (...args) => actions.push(['move', ...args]),
      down:async () => actions.push(['down']),
      up:async () => actions.push(['up']),
      click:async (...args) => actions.push(['click', ...args]),
    },
    keyboard:{
      type:async text => actions.push(['type', text]),
      press:async key => actions.push(['press', key]),
    },
  };
  await assert.rejects(
    () => traceMotion(page, 'glass-tab-bar-basic', null, async s => s, 64, 128, { viewport: { width: 393, height: 520 } }),
    /requires viewport 680x520/,
  );

  time = 0;
  actions.length = 0;
  const frames = await traceMotion(
    page, 'glass-select-search', null, async s => s, 64, 256, { viewport: { width: 680, height: 520 } },
  );
  assert.ok(frames.length > 1);
  assert.deepEqual(actions[0], ['click', 340, 92]);
});
