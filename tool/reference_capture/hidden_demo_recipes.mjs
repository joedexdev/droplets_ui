// Pinned source-reference expansion. These 19 placements are hidden by the
// shipped documentation page's EXAMPLES_HIDDEN rule; the public Badge hero
// has its own additive export. No browser, DOM
// writes, engine calls, timers, or filesystem effects occur on import.
// See HIDDEN_DEMO_RECIPES.md for the integration and evidence contract.
export const hiddenRecipePin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';

const hold = (name,label,css) => ({kind:'hold',name,alternateName:name+' '+name,label,wait:180,...(css?{css}:{})});
const wait = (label,ms) => ({kind:'wait',label,wait:ms});
const click = (name,label,css,ms=250) => ({kind:'click',name,label,css,wait:ms});
const state = (css,attribute,value,name) => ({css,attribute,value,...(name?{name}:{})});
const stateWait = (label,css,attributes,timeout=6000) => ({kind:'wait',label,wait:0,timeout,expectState:{css,attributes}});
const actionBlue = 'button[data-glass-host][class~="bg-blue-600"]';
const actionRose = 'button[data-glass-host][class~="bg-rose-600"]';
const actionStart = (name,label,css) => ({
  ...click(name,label,css,0),alternateName:name+' '+name,
  expectState:{css,attributes:{'data-state':'pending','aria-busy':'true'}},
});
const badgeMotion = () => [wait('marquee-phase-1',450),wait('marquee-phase-2',1100)];
const toggles = (role) => ['Blue','Green','Orange','Pink'].flatMap(name =>
  ['false','true'].map(value=>({
    ...click(name,`${name.toLowerCase()}-${value==='true'?'on':'off'}`,`[role="${role}"]`,450),
    expectState:state(`[role="${role}"]`,'aria-checked',value,name),timeout:2000,
  })));
const radio = name => ({
  ...click(name,`${name.toLowerCase()}-selected`,'[role="radio"]',500),
  expectState:state('[role="radio"]','aria-checked','true',name),timeout:2000,
});
// Each authored field is a direct child of this exact unique demo wrapper.
// Match its own track; the actual 1px SDK thumb is pointer-events:none.
const sliderTrack = nth => `[class~="max-w-sm"][class~="gap-8"] > :nth-child(${nth}) [class~="cursor-grab"]`;
const sliderDrag = (name,nth,fraction,value) => ({
  kind:'drag',css:sliderTrack(nth),track:sliderTrack(nth),
  label:`${name.toLowerCase()}-drag`,endFraction:fraction,wait:450,
  // Pinned UI SDK beta.13 uses a native range input and deliberately omits
  // aria-valuenow. Require the live native value AND its formatted ARIA text.
  expectState:{css:'input[type="range"][role="slider"]',name,nativeRangeValue:String(value),
    attributes:{'aria-valuetext':String(value)}},timeout:2000,
});

// All entries contain only kinds/fields the current capture runner understands.
// Omit the passive Card from the actual recipe map so its baseline is captured
// but its interaction is explicitly not attempted. Do not install an empty
// array: the runner would report that as a recorded interaction.
export const hiddenDemoRecipes = {
  'glass-button-tinted':[
    hold('Continue','blue-press'),wait('blue-release',400),
    hold('Publish','neutral-press'),hold('Delete','rose-press'),hold('Cancel','white-press'),
    hold('Extra large','xl-press'),
  ],
  'glass-button-link':[
    {kind:'click',name:'Read the docs',alternateName:'Read the docs Read the docs',
      css:'a[data-glass-host][href="/docs"]',label:'follow-docs-link',wait:1000},
  ],
  'glass-button-scrim':[
    hold('Plan the trip','clear-tint-035-press'),wait('clear-tint-035-release',400),
    hold('Watch the film','clear-tint-015-press'),wait('clear-tint-015-release',400),
  ],
  'glass-button-corners':[
    hold('New project','clear-rounded-press'),hold('Open','tinted-rounded-press'),wait('rounded-release',400),
  ],
  'glass-button-pull':[
    // Pull the left round button toward the right across the ruler. The
    // pinned layer owns pointer capture/elastic deformation; no synthetic
    // geometry is supplied. Existing drag captures an in-flight held PNG.
    {kind:'drag',css:'button[data-glass-host][aria-label="Add"]',
      track:'[class~="h-72"][class~="max-w-xl"][class~="overflow-hidden"]',
      label:'round-button-pull',endFraction:.66,wait:120},
    wait('round-button-recoil',550),
    {kind:'drag',name:'Hold and drag',alternateName:'Hold and drag Hold and drag',
      css:'button[data-glass-host]',track:'[class~="h-72"][class~="max-w-xl"][class~="overflow-hidden"]',
      label:'wide-button-pull',endFraction:.92,wait:120},
    wait('wide-button-recoil',550),
  ],
  'glass-action-button-reset':[
    actionStart('Add to cart','add-pending',actionBlue),
    stateWait('add-success',actionBlue,{'data-state':'success','aria-busy':'false'}),
    stateWait('auto-reset',actionBlue,{'data-state':'idle','aria-busy':'false'}),
    actionStart('Send (fails)','send-pending',actionRose),
    stateWait('failure-idle',actionRose,{'data-state':'idle','aria-busy':'false'}),
    {...wait('failure-label',300),expectText:'Not sent, retry'},
  ],
  'glass-tabs-icons':[radio('List'),radio('Rows'),radio('Grid')],
  'glass-badge-colors':badgeMotion(),
  'glass-badge-palette':badgeMotion(),
  'glass-badge-product':badgeMotion(),
  'glass-badge-dock':badgeMotion(),
  'glass-badge-tint':badgeMotion(),
  'glass-badge-inline':badgeMotion(),
  'range-slider-colors':[
    // Blue starts at 30, Pink at 75. A center press is outside their
    // resting lenses at the canonical viewport widths, so the pinned track
    // jumps to center then adds pointer delta/areaW. Values round to step=1.
    sliderDrag('Blue',1,.85,85),sliderDrag('Pink',4,.15,15),
  ],
  'switch-colors':toggles('switch'),
  'checkbox-colors':toggles('checkbox'),
  'glass-button-group-split':[
    hold('Follow','split-main-press'),hold('Follow options','split-options-press'),
    wait('split-release',400),
  ],
  'glass-button-group-vertical':[
    {...click('Zoom in','zoom-4','[role="toolbar"][aria-label="Map"] button',450),expectText:'Zoom 4'},
    {...click('Zoom in','zoom-5','[role="toolbar"][aria-label="Map"] button',450),expectText:'Zoom 5'},
    {...click('Zoom out','zoom-4-again','[role="toolbar"][aria-label="Map"] button',450),expectText:'Zoom 4'},
    {...click('Zoom out','zoom-3','[role="toolbar"][aria-label="Map"] button',450),expectText:'Zoom 3'},
  ],
};

// A separate complete inventory is the source audit, not a list of verified
// runtime outcomes. State witnesses assert behavior only. Press/pull and
// timed motion frames require optical review; they are not parity assertions.
export const hiddenDemoAudit = {
  'glass-button-tinted':{page:'button',classification:'motion-only',note:'No onClick callbacks; colors and sizes are static; held press exercises glass.'},
  'glass-button-link':{page:'button',classification:'navigation',note:'Real asChild link to /docs. Verify screenshot before/after URL and destination readiness; current runner records input/frame only.'},
  'glass-button-scrim':{page:'button',classification:'motion-only',note:'No trip or film action; two real press optics on a still scrim.'},
  'glass-button-corners':{page:'button',classification:'motion-only',note:'No app action; two rounded-2xl hosts with distinct material.'},
  'glass-button-pull':{page:'button',classification:'motion-only',note:'Default pull follows real pointer, stretches and recoils. No app callback.'},
  'glass-action-button-reset':{page:'action-button',classification:'stateful',note:'900ms work on each button; success resets after 2400ms; rejected action returns idle with persistent Not sent, retry. Short state windows can be missed under slow screenshots; record partial.'},
  'glass-tabs-icons':{page:'tabs',classification:'stateful',note:'Grid initially; List/Rows/Grid radio state switches the 4/2/6 blocks. No direct state mutation.'},
  'glass-badge-colors':{page:'badge',classification:'motion-only',note:'Three independent tile-parent marquees; optional desktop hover on Notes tile.'},
  'glass-badge-palette':{page:'badge',classification:'motion-only',note:'Six independently animated swatches; optional desktop hover on Open cell.'},
  'glass-badge-product':{page:'badge',classification:'motion-only',note:'Sale badge straddles product and page; optional desktop hover on product wrapper.'},
  'glass-badge-dock':{page:'badge',classification:'motion-only',note:'Dock buttons have no navigation callbacks; optional Store hover affects New badge.'},
  'glass-badge-tint':{page:'badge',classification:'motion-only',note:'Sold out low tint, speed=.25, static bands; optional desktop hover on cover.'},
  'glass-badge-inline':{page:'badge',classification:'motion-only',note:'Only Team row contains Popular; optional desktop hover on that row.'},
  'glass-card-widgets':{page:'card',classification:'passive',note:'Still wallpaper, fixed activity/battery/music values, no handlers or live prop. Baseline only.'},
  'range-slider-colors':{page:'slider',classification:'stateful',note:'Four single-value sliders (not dual-thumb Range Slider). Blue and Pink dragged; Green/Orange baseline only. Values are locally synced; expected aria values checked.'},
  'switch-colors':{page:'switch',classification:'stateful',note:'All four start checked and locally toggle off/on.'},
  'checkbox-colors':{page:'checkbox',classification:'stateful',note:'All four start checked by Checkbox default=true; locally toggle off/on.'},
  'glass-button-group-split':{page:'button-group',classification:'motion-only',note:'Follow/Follow options have no callbacks or popup. Copy/Cut/Paste are repeated presentation samples, no clipboard writes.'},
  'glass-button-group-vertical':{page:'button-group',classification:'stateful',note:'Zoom starts 3; valid increments/decrements change actual map label. My location has no callback.'},
};

// The public hero previously had no recipe in the canonical matrix. Its
// source has the same continuously moving marquee and positioned-parent
// mouse hover as the hidden badges; the month label is browser date driven.
export const publicBadgeRecipes = {'glass-badge-basic':badgeMotion()};
export const publicBadgeAudit = {
  'glass-badge-basic':{page:'badge',classification:'motion-only',note:'New badge continuously flows; desktop hover on the card speeds it up, mobile has no hover. Month is dynamically localized Turkish.'},
};

// Optional extension only. Current runner DOES NOT accept 'hover'; never
// merge these steps into hiddenDemoRecipes until the runner explicitly
// dispatches mouseMoved, skips them on touch viewports, and labels them
// motion-only. The real host offsetParent is source-audited per demo.
export const badgeDesktopHoverTargets = {
  'glass-badge-basic':'[class~="relative"][class~="max-w-xs"][class~="p-6"]:has(> [data-glass-host][class~="bg-orange-600"])',
  'glass-badge-colors':'[class~="relative"][class~="size-28"][class~="bg-[#ffd60a]"]',
  'glass-badge-palette':'[class~="relative"][class~="rounded-3xl"]:has(> [data-glass-host][class~="bg-emerald-600"])',
  'glass-badge-product':'[class~="relative"][class~="max-w-xs"]:has(> [data-glass-host])',
  'glass-badge-dock':'nav[aria-label="Dock"] > button[aria-label="Store"]',
  'glass-badge-tint':'[class~="relative"][class~="max-w-sm"]:has(> [data-glass-host][class~="w-24"])',
  'glass-badge-inline':'li[class~="relative"]:has([data-glass-host])',
};

// Explicit new action, separate from runner-compatible recipes. Append only
// on desktop after a hover handler has been implemented. The wait observes
// another moving phase while the actual pointer remains over the parent.
export const badgeDesktopHoverRecipes = Object.fromEntries(
  Object.entries(badgeDesktopHoverTargets).map(([id,css])=>[id,[
    {kind:'hover',css,label:'parent-hover-phase-1',wait:750},
    wait('parent-hover-phase-2',1100),
  ]]),
);
