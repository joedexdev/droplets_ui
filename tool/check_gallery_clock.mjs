// Real Chromium regression check for the independent gallery's clock protocol.
// Use the same Playwright/CHROMIUM installation as compare_gallery.mjs.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { prepareMotionClock, freezeAnimations, advanceMotionClock } from './gallery_motion.mjs';
const { chromium } = createRequire(import.meta.url)('playwright');
const browser = await chromium.launch({executablePath:process.env.CHROMIUM,
  args:['--enable-unsafe-swiftshader']});
try {
  const page = await browser.newPage();
  await prepareMotionClock(page,Date.UTC(2026,0,1));
  await page.goto('data:text/html,'+encodeURIComponent(`
    <style>@keyframes travel{to{transform:translateX(1000px)}}
    div{width:10px;height:10px;animation:travel 10s linear infinite}</style><div></div>
    <span id="host"></span><script>window.elapsed=0;
    const epoch=performance.now();
    const shadow=document.getElementById('host').attachShadow({mode:'open'});
    const digit=shadow.appendChild(document.createElement('span'));
    window.digitAnimation=digit.animate([{opacity:0},{opacity:1}],10000);
    function frame(){window.elapsed=performance.now()-epoch;requestAnimationFrame(frame)}
    requestAnimationFrame(frame);</script>`));
  await freezeAnimations(page);
  await advanceMotionClock(page,2400);
  const read = () => page.evaluate(() => ({
    css:document.querySelector('div').getAnimations()[0].currentTime,
    shadow:window.digitAnimation.currentTime,js:window.elapsed,
  }));
  const warm = await read();
  assert.ok(Math.abs(warm.css-warm.js) <= 16,JSON.stringify(warm));
  assert.ok(Math.abs(warm.shadow-warm.js) <= 16,JSON.stringify(warm));
  assert.ok(warm.js >= 2368 && warm.js <= 2400,JSON.stringify(warm));
  let worst = Math.abs(warm.css-warm.js);
  for (const step of [8,16,32,64]) {
    await advanceMotionClock(page,step);
    const frame = await read();
    worst = Math.max(worst,Math.abs(frame.css-frame.js),Math.abs(frame.shadow-frame.js));
    assert.ok(Math.abs(frame.css-frame.js) <= 16,JSON.stringify(frame));
    assert.ok(Math.abs(frame.shadow-frame.js) <= 16,JSON.stringify(frame));
  }
  console.log(JSON.stringify({status:'passed',warmup:warm,
    sampledStepsMs:[8,16,32,64],observedMaxClockDifferenceMs:worst,limitMs:16}));
} finally { await browser.close(); }
