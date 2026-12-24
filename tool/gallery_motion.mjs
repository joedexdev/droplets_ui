// Chromium's compositor clock keeps ticking while Playwright time is paused.
// Freeze it too, then seek CSS transitions and Web Animations on every tick.
export async function freezeAnimations(page) {
  const session = await page.context().newCDPSession(page);
  await session.send('Animation.enable');
  await session.send('Animation.setPlaybackRate', {playbackRate:0});
  await page.evaluate(() => {
    const starts = new WeakMap();
    const zero = performance.now();
    // NumberFlow animates elements in an open shadow tree. Chromium's
    // document-level enumeration can omit those animations.
    function collect(root, animations, inShadow = false) {
      for (const element of root.querySelectorAll('*')) {
        if (inShadow) for (const animation of element.getAnimations()) {
          animations.add(animation);
        }
        if (element.shadowRoot) collect(element.shadowRoot, animations, true);
      }
    }
    window.syncMotion = () => {
      const now = performance.now() - zero;
      const css = [];
      const animations = new Set(document.getAnimations());
      collect(document, animations);
      for (const a of animations) {
        if (a.playState === 'paused' || a.playState === 'idle') continue;
        if (!starts.has(a)) starts.set(a, now - (a.currentTime ?? 0));
        a.currentTime = now - starts.get(a);
        if (a.transitionProperty) css.push([a.transitionProperty, a.currentTime]);
      }
      return {now, css};
    };
    window.syncMotion();
  });
}

// Call before navigation so every renderer starts from the same paused clock.
export async function prepareMotionClock(page, time) {
  await page.clock.install({time:new Date(time)});
  await page.clock.pauseAt(new Date(time + 1000));
  await freezeAnimations(page);
}

export async function advanceMotionClock(page, ms) {
  while (ms > 0) {
    const step = Math.min(ms,16);
    await page.clock.runFor(step);
    await page.evaluate(() => window.syncMotion());
    ms -= step;
  }
}

// Input boundaries are always sampled, even when they fall between frames.
export async function traceMotion(page, name, gesture, shot, interval, end) {
  await freezeAnimations(page);
  const frames = [];
  let time = 0;
  const sync = async () => {
    const clock = await page.evaluate(() => window.syncMotion());
    if (Math.abs(clock.now - time) > .1) throw Error('Clock drift at ' + time);
    return clock;
  };
  const capture = async (phase, clock) => {
    const id = await shot('-t' + String(time).padStart(4,'0'));
    frames.push({time, phase, id, css:clock.css});
  };
  await capture('rest', await sync());
  async function advance(duration, phase) {
    await sync();
    const phaseStart = time;
    const target = Math.min(time + duration, end);
    while (time < target) {
      const step = Math.min(16, target - time);
      await page.clock.runFor(step);
      time += step;
      const clock = await sync();
      // Resolve onset and early acceleration at every 60 Hz step, even when
      // later samples use a coarser interval. Never omit an input boundary.
      if (time - phaseStart <= 128 || time % interval === 0 || time === target) {
        await capture(phase, clock);
      }
    }
    return time >= end;
  }
  const mouse = page.mouse;
  const click = async (x,y) => {
    await mouse.click(x,y);
    await mouse.move(10,10);
  };
  if (name === 'glass-button-pull') {
    // Enter from the wide control and both round controls. The wide one
    // starts following only after the pointer has crossed its edge.
    for (const [start, end, direction] of [
      [340, 116, 'left'], [340, 564, 'right'],
      [219, 420, 'add'], [461, 260, 'record'],
    ]) {
      await mouse.move(start, 260);
      await mouse.down();
      if (await advance(128, direction + '-press')) break;
      await mouse.move(end, 260, {steps:6});
      if (await advance(384, direction + '-pull')) break;
      await mouse.up();
      await mouse.move(10,10);
      if (await advance(704, direction + '-release')) break;
    }
  } else if (name === 'glass-button-group-basic') {
    await mouse.move(444,260);
    if (!await advance(480,'hover')) {
      await mouse.move(10,10);
      await advance(480,'leave');
    }
  } else if (name === 'glass-search-basic') {
    await click(320,260);
    if (!await advance(480,'focus')) {
      await page.keyboard.type('a');
      if (!await advance(832,'query')) {
        await page.keyboard.type('l');
        await advance(640,'prefix');
      }
    }
  } else if (gesture) {
    const [x,y,drag] = gesture;
    await mouse.move(x,y);
    await mouse.down();
    if (drag) await mouse.move(drag,y,{steps:6});
    if (!await advance(256, drag ? 'drag' : 'press')) {
      await mouse.up();
      await mouse.move(10,10);
      await advance(name.includes('sweep') || name.includes('action') ? 3200 : 960,'release');
    }
  } else {
    const select = name === 'glass-select-basic';
    await click(332,select ? 274 : 260);
    if (!await advance(960,'open')) {
      if (select) {
        await click(315,388);
        if (await advance(640,'choose')) return frames;
        await click(332,274);
        if (await advance(960,'reopen')) return frames;
      }
      const pointer = process.env.TRACE_CLOSE === 'pointer';
      if (pointer) await click(10,10);
      else await page.keyboard.press('Escape');
      await advance(640, pointer ? 'outside' : 'escape');
    }
  }
  return frames;
}

// Compare signed frame changes. A static colour offset contributes nothing.
// Keep the spatial error separate from the distribution of movement over time.
export function compareMotion(reference, flutter, read) {
  if (reference.length < 2 || reference.length !== flutter.length) throw Error('Incomplete capture');
  let previous, totalR = 0, totalF = 0, error = 0;
  let worstTile = {error:0,x:0,y:0,time:0};
  const frames = reference.map(({id, time, phase}, i) => {
    const other = flutter[i];
    if (id !== other.id || time !== other.time || phase !== other.phase ||
        !Number.isInteger(time) || (i ? time <= reference[i-1].time : time !== 0)) {
      throw Error('Unpaired frame at ' + id);
    }
    const r = read(id, 'r'), f = read(id, 'f');
    for (const image of [f, previous?.r ?? r]) {
      if (image.width !== r.width || image.height !== r.height) throw Error('Size mismatch at ' + id);
    }
    let react = 0, dart = 0, difference = 0;
    if (previous) {
      const columns = Math.ceil(r.width / 16);
      const tiles = new Map();
      for (let p = 0; p < r.data.length; p++) {
        if (p % 4 === 3) continue;
        const a = r.data[p] - previous.r.data[p];
        const b = f.data[p] - previous.f.data[p];
        react += Math.abs(a);
        dart += Math.abs(b);
        difference += Math.abs(a - b);
        const pixel = Math.floor(p / 4);
        const tile = Math.floor(pixel % r.width / 16) +
            columns * Math.floor(pixel / r.width / 16);
        const sum = tiles.get(tile) ?? [0,0];
        sum[0] += Math.abs(a - b);
        sum[1] += Math.abs(a) + Math.abs(b);
        tiles.set(tile,sum);
      }
      for (const [tile,[delta,energy]] of tiles) {
        if (energy >= 10000 && delta / energy > worstTile.error) {
          worstTile = {error:delta/energy,x:tile%columns*16,
            y:Math.floor(tile/columns)*16,time};
        }
      }
    }
    previous = {r,f};
    totalR += react;
    totalF += dart;
    error += difference;
    return {id, time, phase, react, flutter:dart, difference};
  });
  if (!totalR || !totalF) throw Error('Stationary capture ' + frames[0].id);
  // Area between normalized cumulative movement curves, in milliseconds.
  let timingMs = 0, balance = 0;
  for (let i = 1; i < frames.length; i++) {
    const frame = frames[i];
    timingMs += Math.abs(balance) * (frame.time - frames[i-1].time);
    balance += frame.react / totalR - frame.flutter / totalF;
  }
  const phases = [];
  for (const phase of new Set(frames.slice(1).map(f => f.phase))) {
    const part = frames.filter(f => f.phase === phase);
    const r = part.reduce((sum,f) => sum + f.react,0);
    const f = part.reduce((sum,f) => sum + f.flutter,0);
    let balance = 0, timingMs = 0;
    for (let i=0; i<part.length; i++) {
      timingMs += Math.abs(balance) * (i ? part[i].time-part[i-1].time : 0);
      balance += (r ? part[i].react/r : 0) - (f ? part[i].flutter/f : 0);
    }
    phases.push({phase,referenceEnergy:r,flutterEnergy:f,timingMs,
      motionError:r+f ? part.reduce((sum,f)=>sum+f.difference,0)/(r+f) : 0});
  }
  return {timingMs, motionError:error / (totalR + totalF), worstTile, phases, frames};
}
