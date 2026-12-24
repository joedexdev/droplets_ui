// Observe actual compositor frames and scoped DOM state independently of
// synchronous PNG encoding latency. No application state or clock changes.
// A frame without a timestamp bracket, full physical dimensions or matching
// state on BOTH sides is not evidence of the requested transient.
export function selectTransientFrame(frames, samples, label, width, height) {
  // A trace with an ambiguous clock cannot establish even local ordering.
  if(samples.some((s,i)=>!Number.isFinite(s.epoch)||(i>0&&samples[i-1].epoch>=s.epoch)))return null;
  const candidates = [];
  for (const frame of frames) {
    const epoch = frame.metadata.timestamp * 1000;
    if (!Number.isFinite(epoch) || frame.width !== width || frame.height !== height) continue;
    const i = samples.findIndex(s => s.epoch > epoch);
    if (i <= 0) continue;
    const before = samples[i - 1], after = samples[i];
    if (before.states[label] !== true || after.states[label] !== true ||
        before.url !== after.url || before.scrollY !== after.scrollY ||
        before.theme !== after.theme ||
        before.viewport.dpr !== after.viewport.dpr ||
        before.viewport.w * before.viewport.dpr !== width ||
        before.viewport.h * before.viewport.dpr !== height ||
        after.viewport.w * after.viewport.dpr !== width ||
        after.viewport.h * after.viewport.dpr !== height ||
        after.epoch - before.epoch > 250) continue;
    candidates.push({frame, before, after, epoch});
  }
  // Prefer an observation well within its matching state interval, not
  // the boundary or an arbitrary most recent frame.
  return candidates.sort((a,b) =>
    Math.min(b.epoch-b.before.epoch,b.after.epoch-b.epoch) -
    Math.min(a.epoch-a.before.epoch,a.after.epoch-a.epoch))[0] ?? null;
}

export class TransientFrames {
  constructor(cdp, evaluate, inspect, id, queries) {
    this.cdp=cdp; this.evaluate=evaluate; this.inspect=inspect;
    this.id=id; this.queries=queries; this.frames=[]; this.bytes=0;
    this.active=false; this.dropped=0;
  }
  async start() {
    const expression = `(${function(id, queries, inspect) {
      const samples=[];
      const observer={samples,active:true};
      if (window.__liquidReferenceObserver) throw Error('Observer already active');
      window.__liquidReferenceObserver=observer;
      function sample() {
        if (!observer.active) return;
        const startT=performance.now();
        const states={};
        for (const [label,q] of Object.entries(queries)) {
          if(q.state) states[label]=inspect(id,'state',q.state)===true;
          else if(q.text) states[label]=inspect(id,'witness',q.text)===true;
          else states[label]=[...document.querySelectorAll(q.selector)].some(e=>{
            const r=e.getBoundingClientRect();
            return r.width>0&&r.height>0&&getComputedStyle(e).visibility!=='hidden';
          });
        }
        // Sample the actual stage on both sides of a candidate frame, not
        // just on state entry. Keep the original transition DOM for the
        // historical behavior witness. These reads do not prove shader
        // execution or optical input identity.
        const previous=samples.at(-1);
        const entered=Object.keys(states).some(k=>states[k]&&!previous?.states[k]);
        const active=Object.values(states).some(s=>s===true);
        const observed=active?inspect(id):null;
        const t=performance.now();
        const entry={t,epoch:performance.timeOrigin+t,url:location.href,scrollY,
          theme:document.documentElement.dataset.theme,
          viewport:{w:innerWidth,h:innerHeight,dpr:devicePixelRatio},states};
        entry.observationInterval={startT,endT:t,epochStart:performance.timeOrigin+startT,
          epochEnd:entry.epoch};
        if(observed){
          // Bounded by previewInfo's existing controls/animation/overlay
          // limits. No source frame hash is derived from output pixels.
          entry.stageObservation={t:observed.t,stage:observed.stage,
            count:observed.count,rect:observed.rect,clip:observed.clip,
            visibleFraction:observed.visibleFraction,theme:observed.theme,
            previewActive:observed.previewActive,controls:observed.controls,
            text:observed.text,animations:observed.animations,overlay:observed.overlay,
            engineMarkers:{hosts:observed.hosts,ready:observed.ready,canvases:observed.canvases},
            sourceFrameSha256:null,renderer:null,rendererReady:null};
          if(entered)entry.dom=observed;
        }
        if(samples.length<1200) samples.push(entry);
        else {observer.active=false;observer.overflow=true;return;}
        requestAnimationFrame(sample);
      }
      sample();
      return true;
    }.toString()})(${JSON.stringify(this.id)},${JSON.stringify(this.queries)},${this.inspect.toString()})`;
    const r=await this.cdp.send('Runtime.evaluate',{expression,returnByValue:true});
    if(r.exceptionDetails)throw Error('Observer failed: '+r.exceptionDetails.text);
    this.active=true;
    try {
      // Explicit physical-pixel maximums, not CSS dimensions. Some Chrome
      // versions still send CSS-sized frames; selection rejects those.
      const size=await this.evaluate(()=>({width:innerWidth*devicePixelRatio,height:innerHeight*devicePixelRatio}));
      await this.cdp.send('Page.startScreencast',{format:'png',everyNthFrame:1,
        maxWidth:size.width,maxHeight:size.height});
    }
    catch(e){await this.stop();throw e;}
  }
  async event(p) {
    // ACK immediately, regardless of retention, to avoid starving Chrome.
    const ack=this.cdp.send('Page.screencastFrameAck',{sessionId:p.sessionId},5000,true);
    try {
    if(!this.active)return;
    const bytes=Buffer.from(p.data,'base64');
    if(bytes.length<24||bytes.subarray(0,8).toString('hex')!=='89504e470d0a1a0a')return;
    if(this.frames.length>=160||this.bytes+bytes.length>128*1024*1024){this.dropped++;return;}
    this.bytes+=bytes.length;
    this.frames.push({bytes,metadata:p.metadata,sessionId:p.sessionId,
      width:bytes.readUInt32BE(16),height:bytes.readUInt32BE(20)});
    }finally{await ack;}
  }
  async samples() {
    return this.evaluate(()=>window.__liquidReferenceObserver?.samples??[]);
  }
  async stop() {
    this.active=false;
    try {await this.cdp.send('Page.stopScreencast',{},5000,true);}
    finally {this.trace=await this.evaluate(()=>{
      const o=window.__liquidReferenceObserver;
      if(!o)return{samples:[],overflow:false};
      o.active=false;delete window.__liquidReferenceObserver;
      return{samples:o.samples,overflow:!!o.overflow};
    });}
  }
}
