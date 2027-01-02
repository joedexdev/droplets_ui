// Trusted input recipes for the actual Flutter documentation catalog.
// Import-only module. Does not start Chrome, navigate into private routes,
// install packages, write files, invoke widget callbacks or mutate app state.
// browser_release_smoke.mjs owns the current route, browser and screenshots.
import { basename } from 'node:path';

const roles = {
  button:['button'],
  choice:['button','radio','checkbox','switch','tab'],
  menu:['button','menuitem','menuitemcheckbox','menuitemradio','radio','checkbox','option'],
  editor:['textbox','searchbox','combobox'],
};
const label = (name, extra={})=>({name,...extra});
const button = name=>label(name,{roles:roles.button});
const choice = name=>label(name,{roles:roles.choice});
const item = name=>label(name,{roles:roles.menu});
const exact = name=>({name});
const match = pattern=>({pattern});
const state = (name,prop,value,extra={})=>({name,prop,equals:value,...extra});
const gone = name=>({name,absent:true});
const changed = (pattern,extra={})=>({pattern,changed:true,...extra});
const axValue = (pattern,extra={})=>({pattern,roles:['slider'],...extra});
const tap = (target,witness,phase,wait=180,extra={})=>({kind:'tap',target:typeof target==='string'?button(target):target,witness,phase,wait,...extra});
const wait = (ms,phase,witness,extra={})=>({kind:'wait',wait:ms,phase,witness,...extra});
const keys = (sequence,witness,phase,extra={})=>({kind:'keys',sequence,witness,phase,wait:180,...extra});
const edit = (name,text,witness,phase,replace=false)=>({kind:'type',target:label(name,{roles:roles.editor,contains:true}),text,replace,witness,phase,wait:180});
const drag = (target,start,end,witness,phase,extra={})=>({kind:'drag',target,start,end,witness,phase,wait:200,...extra});
const hold = (target,witness,phase)=>({kind:'hold',target,witness,phase,wait:180});
const hover = (target,phase,witness=null,extra={})=>({kind:'hover',target,phase,witness,wait:800,mouseOnly:true,...extra});
const plan = (steps,limitations=[])=>({classification:'interactive',steps,limitations});
const staticPlan = reason=>({classification:'static',steps:[],limitations:[reason]});
const motionPlan = (steps,reason)=>({classification:'motion-only',steps,limitations:[reason]});
const selection = (trigger,entry,expected,closed=entry)=>[
  tap(trigger,exact(entry),'open',220),
  tap(item(entry),exact(expected),'selected',350,{overlay:true}),
  wait(0,'returned',gone(closed),{allowExisting:true}),
];
const slider = (target,pattern,phase,from=.38,to=.79)=>drag(target,{x:from,y:.5},{x:to,y:.5},changed(pattern),phase);
const play = plan([
  hold(button('Play'),exact('Pause'),'press-release'),
  tap('Pause',exact('Play'),'playback-restored'),
]);
const deploy = plan([
  tap('Deploy to production',{pattern:/^Deploying(?: In progress)?$/i,stageOnly:true},'pending-gather-sample',120,{timeout:5000}),
  wait(350,'pending-frame',null),
  wait(0,'success-arrival',{pattern:/^Deployed(?: Succeeded)?$/i,stageOnly:true},{timeout:15000,allowExisting:true}),
  wait(180,'post-success-wave-sample',null),
  wait(550,'later-wave-sample',null),
  // Sweep is local and same-page. There is no public optical phase AX marker
  // in this demo. Don't infer successful GPU Gather or Sweep from success text.
  wait(4200,'after-wave-window',null),
  tap('Start over',label('Deploy to production',{stageOnly:true}),'reset',300),
],['Gather and Sweep frames are real wall-clock samples around pending and success; no phase-ready/renderer marker is exposed. Success and reset prove behavior only. Capture failure can fall back to ordinary successful deployment.']);
const colorSlider = (color,initial)=>drag(
  label(color,{roles:['slider'],allowPointerProxy:true}),{x:.5,y:.5},{dx:initial<65?28:-28,dy:0},
  changed(new RegExp('^'+color+':\\s*\\d+%$','i')),'adjust-'+color.toLowerCase());
const checkColor = (name,count)=>tap(choice(name),exact(count),'toggle-'+name.toLowerCase());
const sweepSteps = trigger=>[
  tap(trigger,exact('Gathering · preparing the next page'),'gather',120,{timeout:6000,standardMotionOnly:true}),
  tap(trigger,exact('Motion reduced · page changed directly'),'reduced-direct-change',120,{timeout:6000,reducedMotionOnly:true}),
  wait(0,'wave',exact('Sweeping · live destination'),{timeout:12000,allowExisting:true,standardMotionOnly:true}),
  wait(330,'wave-later',null,{standardMotionOnly:true}),
  wait(0,'settled',exact('Sweep complete'),{timeout:12000,allowExisting:true,standardMotionOnly:true}),
];

// Source asset keys, not upstream file IDs: all 54 actual variant assets,
// the separate Button hero and the Flutter-only range hero.
export const catalogInteractionPlan = Object.freeze({
  press_demo:play,
  button_clear_demo:play,
  button_corners_demo:plan([tap('New project',exact('Project created'),'create'),tap('Open',exact('Project opened'),'open')]),
  button_link_demo:plan([
    tap('Read the docs',exact('Local guide'),'local-route'),
    tap(button('Return to example'),exact('Start building'),'return',300,{overlay:true}),
    wait(0,'route-closed',gone('Local guide'),{allowExisting:true}),
  ],['Native local Navigator route; not DOM anchor/asChild semantics.']),
  button_props_demo:plan([
    tap('Add',exact('Activations: 1'),'activate'),
    tap('0.75',exact('Tint: 75%'),'tint-75'),
    tap(button('Props settings'),exact('Configured Add'),'settings-open'),
    tap(choice('Disabled'),state('Configured Add','disabled',true,{roles:['button']}),'disable',180,{overlay:true}),
    tap('Close',gone('Configured Add'),'close-disabled',180,{overlay:true}),
    wait(0,'stage-add-disabled',state('Add','disabled',true,{roles:['button']}),{allowExisting:true}),
    tap(button('Props settings'),exact('Configured Add'),'settings-reopen'),
    tap(choice('Disabled'),state('Configured Add','disabled',false,{roles:['button']}),'enable',180,{overlay:true}),
    tap('Close',gone('Configured Add'),'close-enabled',180,{overlay:true}),
    wait(0,'stage-add-enabled',state('Add','disabled',false,{roles:['button']}),{allowExisting:true}),
    tap('Add',exact('Activations: 3'),'reactivate'),
    keys(['Enter'],exact('Activations: 4'),'keyboard-reactivate',{mouseOnly:true,focus:button('Add')}),
  ]),
  button_pull_demo:plan([
    // A held-and-moved press may cancel activation. Capture the optical
    // trajectory without asserting that a drag must activate the button.
    drag(button('Hold and drag'),{x:.5,y:.5},{dx:24,dy:0},null,'pull-release'),
    tap(button('Add'),changed(/^Released actions:\s*\d+$/),'activate'),
  ],['Pull geometry is sampled, not measured; drag may cancel click.']),
  button_scrim_demo:plan([tap('Plan the trip',exact('Trip preview selected'),'trip'),tap('Watch the film',exact('Film preview selected'),'film')]),
  button_tinted_demo:plan([tap('Continue',exact('Selected Continue'),'tinted'),tap('Extra large',exact('Selected Extra large'),'size')]),
  action_button_basic_demo:deploy,
  action_button_reset_demo:plan([
    tap('Add to cart',exact('Adding'),'adding',80,{timeout:800}),
    wait(0,'added',exact('Added'),{timeout:3000,allowExisting:true}),
    wait(0,'auto-reset',exact('Add to cart'),{timeout:4000,allowExisting:true}),
    tap('Send (fails)',exact('Sending'),'sending',80,{timeout:800}),
    wait(0,'error',label('Not sent, retry Failed, retry available',{roles:['button']}),{timeout:3000,allowExisting:true}),
    // Let the live region announce the failure before checking the same
    // transient "Sending" label a second time through the accessibility tree.
    wait(1100,'reported-error',exact('Reported errors: 1'),{allowExisting:true}),
    tap(label('Not sent, retry Failed, retry available',{roles:['button']}),exact('Sending'),'retry-pending',80,{timeout:800}),
    wait(0,'retry-error',exact('Reported errors: 2'),{timeout:3000,allowExisting:true}),
  ]),
  tabs_basic_demo:plan([
    tap(choice('Day'),exact('Distance this day'),'day'),
    tap(choice('Month'),exact('Distance this month'),'month'),
    keys(['ArrowLeft'],exact('Distance this week'),'keyboard-week',{mouseOnly:true,focus:choice('Month')}),
  ],['Key step requires native focus after pointer activation; unsupported focus in web is a blocked step, not simulated selection.']),
  tabs_custom_demo:plan([tap(choice('Monthly'),exact('per month, cancel any time'),'monthly'),tap(choice('Yearly'),exact('per year, four months free'),'yearly')]),
  tabs_icons_demo:plan([tap(choice('List'),exact('Layout: List · 4 blocks'),'list'),tap(choice('Rows'),exact('Layout: Rows · 2 blocks'),'rows')]),
  badge_basic_demo:plan([
    tap(label('Mark as read',{roles:['button'],contains:true}),label('Mark as unread',{roles:['button'],contains:true}),'read'),
    tap(label('Mark as unread',{roles:['button'],contains:true}),label('Mark as read',{roles:['button'],contains:true}),'unread'),
  ]),
  badge_colors_demo:staticPlan('Passive color comparison; no actionable state in this demo.'),
  badge_palette_demo:staticPlan('Six passive palette swatches.'),
  badge_product_demo:staticPlan('Illustrative product/overlap only; no purchase control.'),
  badge_dock_demo:plan([tap('Store',match(/Selected: Store(?: New)?$/),'store'),tap('Home',match(/Selected: Home(?: New)?$/),'home')],['Badge stays attached to Store as in the source; native selection is announced.']),
  badge_inline_demo:plan([hover(label('Team',{roles:['StaticText','InlineTextBox']}),'team-hover')],['Pinned inline rows are passive; hover is a genuine mouse-only input sample, not selection. Standard-motion marquee acceleration still needs optical phase evidence.']),
  badge_tint_demo:plan([hover(label('Colour Fields',{roles:['StaticText','InlineTextBox']}),'card-hover')],['Pinned tint is fixed at .35. Mouse hover is sampled; there is no slider or tap action.']),
  slide_to_confirm_mirror_demo:plan([
    // Endpoint confirmation is enabled. The native slider role may disappear
    // while locked; observe the callback's persistent accessible count while
    // still holding the actual pointer, before any screenshot or release.
    drag(label('Slide to stop',{roles:['slider'],contains:true,allowPointerProxy:true}),{edge:'left-thumb'},{edge:'right-thumb'},
      changed(/^Alarm stop confirmations: \d+$/),'confirm',{timeout:4500,wait:150,witnessWhileHeld:true}),
  ],['Snooze is an intentional local no-op, not an alarm service.']),
  slide_to_confirm_compact_demo:plan([
    // Source30's held AX sample proved that the endpoint invoked the real
    // async action ("Sending In progress", StaticText). Locked phases are
    // not sliders on Flutter web. Require the completed status before the
    // potentially slow screenshot and release, then the actual idle slider.
    drag(label('Send',{roles:['slider'],contains:true,allowPointerProxy:true}),{edge:'left-thumb'},{edge:'right-thumb'},
      {pattern:/^(?:Sent Confirmed|Confirmed Sent|Sent|Confirmed)$/i,stageOnly:true},'confirm',
      {timeout:4500,wait:150,witnessWhileHeld:true}),
    wait(0,'reset',label('Send',{roles:['slider'],stageOnly:true}),{timeout:6500,allowExisting:true}),
  ]),
  card_basic_demo:motionPlan([wait(1700,'moving-source-later',null,{pixelChange:true})],
    'Autonomous moving rows; changed viewport pixels alone do not prove radial refraction or motion parity.'),
  card_widgets_demo:staticPlan('Pinned activity, batteries and playback illustration; no media controls.'),
  slider_basic_demo:plan([slider(axValue(/^Brightness \d+ percent$/i,{allowPointerProxy:true}),/^Brightness:\s*\d+%$/,'brightness',.4,.82)]),
  slider_colors_demo:plan([colorSlider('Blue',30),colorSlider('Green',45),colorSlider('Orange',60),colorSlider('Pink',75)]),
  switch_basic_demo:plan([tap(choice('Sample notifications'),exact('Muted'),'off'),tap(choice('Sample notifications'),exact('Banners and sounds'),'on')]),
  switch_colors_demo:plan([checkColor('Blue','3 enabled'),checkColor('Green','2 enabled'),checkColor('Orange','1 enabled'),checkColor('Pink','0 enabled')]),
  checkbox_basic_demo:plan([tap(choice('Remember this device'),exact('Selected: 0'),'square-off'),tap(choice('Circle'),exact('Selected: 1'),'circle-on')]),
  checkbox_colors_demo:plan([checkColor('Blue','3 checked'),checkColor('Green','2 checked'),checkColor('Orange','1 checked'),checkColor('Pink','0 checked')]),
  select_basic_demo:plan([
    tap(button('Choose a speed'),exact('Express'),'open'),
    wait(0,'disabled-option',{name:'Pickup (closed today)',prop:'disabled',equals:true},{allowExisting:true}),
    tap(item('Express'),exact('Selected: Express'),'select',300,{overlay:true}),
    wait(0,'menu-closed',gone('Same day'),{allowExisting:true}),
  ]),
  button_group_basic_demo:plan([
    tap('Archive',exact('Archived'),'archive'),
    keys(['ArrowRight','Enter'],exact('Reported'),'horizontal-keyboard',{mouseOnly:true,focus:button('Archive')}),
    tap('Report',exact('Reported'),'horizontal-touch',180,{touchOnly:true}),
    tap('Snooze',exact('Snoozed'),'snooze'),
    // The preceding Snooze reveal changes the centered toolbar's width.
    // Moving the mouse off it can relocate More before the press arrives.
    tap('More message actions',exact('Mark as read'),'open',220,{settleMouseTarget:true}),
    tap(item('Mark as read'),exact('Marked read'),'selected',350,{overlay:true}),
    wait(0,'returned',gone('Mark as read'),{allowExisting:true}),
  ],['Horizontal roving focus is exercised when real mouse focus is available. On narrow layouts bodies split; no assertion of cross-leaf focus or SDF merging.']),
  button_group_split_demo:plan([
    tap('Follow',exact('Following'),'follow'),
    tap('Mute notifications',exact('Notifications off'),'split-notifications'),
    // Three identical edit rows and a branch Copy; resolve Cut/Paste by
    // unique geometrical size when possible, never arbitrary DOM order.
    tap(label('Cut',{roles:roles.button,choose:'largest'}),exact('Cut in local editor'),'cut'),
    tap(label('Paste',{roles:roles.button,choose:'largest'}),exact('Paste in local editor'),'paste'),
  ],['Local buffer only; repeated editor buttons require a uniquely largest semantic target, otherwise blocked.']),
  button_group_vertical_demo:plan([
    tap('Zoom in',exact('Map zoom 4 of 5'),'zoom-in'),
    keys(['ArrowDown','Enter'],exact('Map zoom 3 of 5'),'vertical-keyboard',{mouseOnly:true,focus:button('Zoom in')}),
    tap('Zoom out',exact('Map zoom 3 of 5'),'vertical-touch',180,{touchOnly:true}),
    tap('Zoom out',changed(/^Map zoom \d of 5$/),'zoom-out'),
    tap('Reset map zoom',exact('Map zoom 3 of 5'),'reset'),
  ],['Vertical roving key direction differs from horizontal; no GPS.']),
  dropdown_menu_basic_demo:plan(selection('Options','Rename','Selected: Rename')),
  dropdown_menu_stretch_demo:plan(selection('Actions','Duplicate','Selected: Duplicate')),
  dropdown_menu_group_demo:plan([
    tap('Archive',exact('Selected: Archive'),'archive'),
    ...selection('More message actions','Mark as read','Selected: Mark as read'),
  ]),
  popover_basic_demo:plan(selection('Remind me','Tonight at 8','Selected: Tonight at 8','Tomorrow morning')),
  menu_basic_demo:plan([
    tap('More',exact('Move to'),'open'),
    hover(item('Move to'),'submenu-hover',exact('Favourites'),{overlay:true}),
    tap(item('Move to'),exact('Favourites'),'submenu-touch',350,{overlay:true,touchOnly:true}),
    tap(item('Favourites'),exact('Selected: Move to Favourites'),'nested-choice',350,{overlay:true}),
    tap('More',exact('Save to library'),'reopen'),
    keys(['Escape'],gone('Save to library'),'escape-close'),
  ]),
  menu_options_demo:plan([
    tap('View',exact('Sort by'),'open'),
    tap(item('Sidebar'),match(/Sidebar: off/),'sidebar-off',250,{overlay:true}),
    tap(item('Date modified'),match(/Sort: Date modified/),'sort',250,{overlay:true}),
    // Source12 native AX: MenuItemButton includes the visible shortcut in
    // its accessible name ("Refresh Ctrl+R" / "Refresh ⌘+R").
    tap({pattern:/^Refresh(?:\s+(?:Ctrl\s*\+\s*R|Cmd\s*\+\s*R|⌘\s*\+\s*R))?$/i,roles:roles.menu},
      match(/Refreshes: 1\b/),'refresh',300,{overlay:true}),
    wait(0,'refresh-menu-closed',gone('Sort by'),{allowExisting:true}),
  ],['Options remain open when check/radio closeOnActivate is false. Menu item names are resolved by actionable roles, avoiding the documentation Preview tab.']),
  menu_sides_demo:plan([['Open above','up'],['Open to the left','left'],['Open to the right','right'],['Open below','down']].flatMap(([trigger,state],i)=>[
    tap(trigger,exact('Rename'),'open-'+state),
    tap(item('Rename'),exact(state+': Rename'),'choose-'+state,220,{overlay:true}),
    wait(0,'menu-closed-'+state,gone('Rename'),{timeout:2500,allowExisting:true}),
  ]),['Native placement may adjust near viewport edges; no directional geometry acceptance.']),
  search_basic_demo:plan([
    tap(label('Search',{contains:true,roles:roles.editor}),null,'focus-droplets',550),
    edit('Search','Nawawi',label('Nawawi forty hadith.pdf Documents Files',{roles:['button']}),'delayed-file'),
    tap(label('Nawawi forty hadith.pdf',{contains:true,roles:['button','option','menuitem','listitem']}),{...gone('Nawawi forty hadith.pdf Documents Files'),roles:['button']},'result',300),
  ],['Focus/drop and delayed result frames sampled; file search is local. No synthetic async completion.']),
  input_basic_demo:plan([
    tap('Subscribe',exact('Enter your email address.'),'empty-error'),
    edit('Email','not-email',{pattern:/^not-email$/,roles:roles.editor,allowValue:true,stageOnly:true},'typed-invalid'),
    tap('Subscribe',exact('Enter a valid email address.'),'invalid-error'),
    edit('Email','sample@example.com',{pattern:/^sample@example\.com$/,roles:roles.editor,allowValue:true,stageOnly:true},'corrected',true),
    tap('Subscribe',exact('Subscribed'),'valid'),
  ]),
  dialog_basic_demo:plan([
    tap('Spring launch',exact('Rename Board'),'open'),
    {...edit('Board name','Browser sample',null,'rename',true),overlay:true},
    tap(button('Save'),button('Browser sample'),'saved',350,{overlay:true}),
    wait(0,'dialog-closed',gone('Rename Board'),{allowExisting:true}),
  ]),
  dialog_stack_demo:plan([
    tap('Close Draft',match(/Save the changes to .*Spring launch/),'open'),
    tap(button('Save'),exact('Saved and closed'),'saved',350,{overlay:true}),
    tap('Saved and closed',exact('Close Draft'),'reset'),
    tap('Close Draft',match(/Save the changes to .*Spring launch/),'reopen'),
    tap(button('Don’t Save'),exact('Closed without saving'),'discard',350,{overlay:true}),
  ]),
  dialog_alert_demo:plan([
    tap('Empty Trash',exact('Empty the trash?'),'alert'),
    tap(choice('Don’t ask again'),state('Don’t ask again','checked',true),'suppress',220,{overlay:true}),
    tap(button('Empty Trash'),exact('Put them back'),'confirm',350,{overlay:true}),
    tap('Put them back',exact('Empty Trash'),'restore'),
  ],['All actions use simulated boards; suppression is local.']),
  dialog_inline_demo:plan([tap('Share album',button('Copy Link'),'open'),tap(button('Copy Link'),button('Link copied'),'copy',350,{overlay:true,clipboard:'https://example.com/album/lisbon-may'})],['Real clipboard copy of the local example link; no external navigation.']),
  accordion_basic_demo:plan([
    tap(button('Salah'),match(/Five prayers a day/),'expand'),
    tap('Next',match(/One fortieth of the savings/),'next'),
    tap('Close', {pattern:/One fortieth of the savings/,absent:true},'close'),
  ]),
  accordion_tiles_demo:plan([tap(button('Who may leave the fast?'),match(/The sick and the traveller/),'expand'),tap(button('Who may leave the fast?'),{pattern:/The sick and the traveller/,absent:true},'collapse')]),
  toast_basic_demo:plan([
    tap('Notify',exact('Event created'),'arrival',200,{timeout:2500}),
    tap('Notify',exact('Message sent'),'stack',200,{timeout:2500}),
    // Newest front action. Repeated Undo labels are ambiguous unless only
    // the front is exposed by the live semantics. Never arbitrarily pick.
    tap(button('Undo'),match(/Undo: Message sent/),'latest-action',220,{overlay:true}),
  ],['The two arrivals are sampled; expanded-stack/swipe not yet independently witnessed here. Duplicate Undo targets are blocked.']),
  toast_custom_demo:plan([tap('New message',exact('Hollis Grant'),'arrival',250),tap(button('Reply'),match(/Replying to Hollis Grant/),'reply',250,{overlay:true})]),
  toast_types_demo:plan([
    tap('Promise',exact('Uploading photos…'),'loading',150,{timeout:1500}),
    wait(0,'success',exact('Photos uploaded'),{timeout:4500,allowExisting:true}),
    wait(0,'first-toast-expired',gone('Photos uploaded'),{timeout:7500,allowExisting:true}),
    tap('Promise',exact('Uploading photos…'),'second-loading',150,{timeout:1500}),
    wait(0,'failure',exact('Upload failed'),{timeout:4500,allowExisting:true}),
    tap(button('Retry'),exact('Uploading photos…'),'retry',150,{overlay:true,timeout:1500}),
    wait(0,'retry-success',exact('Photos uploaded'),{timeout:4500,allowExisting:true}),
  ]),
  date_reel_basic_demo:plan([
    tap('In an hour',match(/^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), .+ · .+/),'hour-preset',600),
    tap('Monday, 9:00',changed(/^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), .+ · .+/),'monday-preset',800),
  ],['Presets exercise real controlled date state; no hardcoded current day or wheel geometry guess. Wheel fling trajectory is not asserted.']),
  sweep_basic_demo:plan([...sweepSteps('Pay now'),tap('Back to the order',exact('Pay now'),'reset')]),
  sweep_options_demo:plan([
    tap(choice('Left'),match(/sweepFrom\(button, 'left'\)/),'left'),
    tap(choice('Green'),match(/#0d4d1e/),'green'),
    tap(choice('Kit'),match(/colors: null/),'kit'),
    ...sweepSteps('Play'),
    tap('Play it back',exact('Gathering · preparing the next page'),'reverse-gather',120,{timeout:6000,standardMotionOnly:true}),
    tap('Play it back',label('Play',{roles:['button'],stageOnly:true}),'reverse-reduced-return',120,{timeout:6000,reducedMotionOnly:true}),
    wait(0,'reverse-wave',exact('Sweeping · live destination'),{timeout:12000,allowExisting:true,standardMotionOnly:true}),
    wait(0,'reverse-complete',exact('Sweep complete'),{timeout:12000,allowExisting:true,standardMotionOnly:true}),
    wait(0,'reverse-page-return',label('Play',{roles:['button'],stageOnly:true}),{allowExisting:true}),
  ],['Phase strings are public live-region witnesses; wave capture does not by itself prove native-equivalent shader pixels. Custom hex editor not yet exercised.']),
  range_demo:plan([
    // Native RangeSlider exposes separate slider semantics, not a synthetic
    // overall range track. Actual thumb bounds and accessible values are
    // required; the engine disables its input proxy in pointer mode. The
    // demo reports actual Flutter descendant focus, and exact callback
    // values independently establish which endpoint the trusted key changed.
    tap(axValue(/^20(?:%| percent)$/i,{allowPointerProxy:true,stageOnly:true}),label('Range keyboard focus active',{stageOnly:true}),'start-focus',180,{allowExisting:true}),
    keys(['ArrowRight'],label('25 – 70',{stageOnly:true}),'start-step',{focusWitness:label('Range keyboard focus active',{stageOnly:true}),nativeEndpointValues:{before:[20,70],after:[25,70]}}),
    tap(axValue(/^70(?:%| percent)$/i,{allowPointerProxy:true,stageOnly:true}),label('Range keyboard focus active',{stageOnly:true}),'end-focus',180,{allowExisting:true}),
    keys(['ArrowRight'],label('25 – 75',{stageOnly:true}),'end-step',{focusWitness:label('Range keyboard focus active',{stageOnly:true}),nativeEndpointValues:{before:[25,70],after:[25,75]}}),
  ],['Requires independently exposed native thumb bounds/value semantics and actual Flutter range descendant focus. Exact callback values prove separate endpoint changes; group focus is not an AX focused-thumb claim. A disabled engine input proxy is eligible only with actual incrementable-owner geometry; no assumption that a disabled widget responds.']),
  // Flutter-only pages and newer variants added after the pinned 25-page audit.
  surface_demo:plan([
    tap(button('Clear'),exact('Frosted'),'material-1'),
    tap(button('Frosted'),exact('Hybrid'),'material-2'),
    tap(button('Hybrid'),exact('Clear'),'material-3'),
  ]),
  animated_counter_demo:plan([
    tap(choice('Year'),exact('2,480'),'year-roll'),
    tap(choice('Day'),exact('8.4'),'day-roll'),
  ]),
  animated_swap_demo:play,
  animated_reveal_demo:plan([
    tap(button('Add to library'),null,'reveal-word'),
    tap(button('Show shipping details'),null,'reveal-details'),
  ]),
  animated_lens_demo:plan([
    tap(choice('Recent'),null,'select-recent'),
    tap(choice('Favorites'),null,'select-favorites'),
  ]),
  settings_card_demo:plan([
    tap(button('Slow'),exact('Slow on'),'slow-toggle'),
    tap(button('Fail once'),exact('Fail next'),'fail-toggle'),
    tap(button('Save'),null,'save-attempt'),
  ],['Local simulated save; no persistence or network service.']),
  media_toolbar_demo:plan([
    tap(button('Play'),null,'play-toggle'),
    tap(button('Forward 10 seconds'),null,'seek-forward'),
  ],['Local sample clock only; no audio playback.']),
  checkout_confirmation_demo:plan([
    tap(button('Qty  1'),exact('Qty  2'),'quantity-step'),
    tap(button('Decline once'),exact('Decline next'),'decline-toggle'),
  ],['Local simulated payment; never charges a payment method.']),
  gallery_carousel_demo:plan([
    tap(button('Next slide'),null,'next-slide'),
    tap(button('Previous slide'),null,'previous-slide'),
  ]),
  carousel_basic_demo:plan([
    tap(button('Start slide rotation'),null,'play-toggle'),
    tap(label('Slide 2',{roles:roles.choice,contains:true}),null,'select-slide'),
  ],['Carousel steps and play/pause are local; no optical reference claim.']),
  carousel_vertical_demo:plan([
    tap(button('Start slide rotation'),null,'play-toggle'),
    tap(label('Slide 2',{roles:roles.choice,contains:true}),null,'select-slide'),
  ],['Vertical carousel drag shares the page axis; controls are local.']),
  select_search_demo:plan([
    tap(label('City, İzmir',{roles:roles.button}),label('Ankara',{roles:roles.button}),'open'),
    {...edit('Search cities','Ankara',label('Berlin',{roles:roles.button,absent:true}),'filter'),overlay:true,activeEditor:true},
    tap(label('Ankara',{roles:roles.button}),label('City, Ankara',{roles:roles.button}),'choose',300,{overlay:true}),
  ],['Local city list; native popover filter typing and filtered city selection are exercised.']),
  tab_bar_basic_demo:plan([
    tap(choice('Library'),null,'select-library'),
    tap(choice('Profile'),null,'select-profile'),
  ],['Editable Gallery helper composition; native keyboard and reduced motion stay usable.']),
  tab_bar_lens_demo:plan([
    tap(label('Frosted lens',{roles:['group']}),null,'frosted-bar'),
    tap(label('Liquid lens',{roles:['group']}),null,'liquid-bar'),
  ],['Two independent controlled bars; pointer sample exercises both lens kinds.']),
  tabs_vertical_demo:plan([
    tap(choice('Crop'),match(/Trim frame to 16:9 or 4:5/),'select-crop'),
    tap(choice('Layers'),match(/Group, mask and reorder/),'select-layers'),
  ],['Vertical lens and drag geometry are local; exact label colour cut remains open.']),
});

const keyOf=asset=>basename(String(asset).replaceAll('\\','/')).replace(/\.dart$/,'');
/** Resolve the real mounted hero from browser_release_smoke's catalogManifest row. */
export function catalogHeroAsset(row) {
  if(row.guide)return null;
  if(row.heroAsset)return row.heroAsset;
  if(row.slug==='button')return 'lib/catalog_demos/press_demo.dart';
  if(row.slug==='flutter-range')return 'lib/catalog_demos/range_demo.dart';
  const variant=row.variants.find(v=>v.demo===row.hero);
  if(!variant)throw Error('No mapped hero source for '+row.slug+': '+row.hero);
  return variant.asset;
}
export function assertCatalogInteractionCoverage(assets) {
  const keys=[...new Set(assets.map(keyOf))];
  const missing=keys.filter(k=>!Object.hasOwn(catalogInteractionPlan,k));
  if(missing.length)throw Error('No source-audited recipe: '+missing.join(', '));
  return {assets:keys.length,interactive:keys.filter(k=>catalogInteractionPlan[k].classification==='interactive').length,
    static:keys.filter(k=>catalogInteractionPlan[k].classification==='static').length,
    motionOnly:keys.filter(k=>catalogInteractionPlan[k].classification==='motion-only').length};
}
const norm=v=>String(v??'').replace(/\s+/g,' ').trim().toLowerCase();
function matches(node,q) {
  if(q.roles&&!q.roles.includes(node.role))return false;
  if(q.name!==undefined||q.names){
    // Name is the control's visible/accessibility name. Values are considered
    // only when the caller explicitly requests them (slider or witness).
    const texts=[node.name,...(q.allowValue||q.roles?.includes('slider')?[node.value,node.valueText]:[])];
    if(!(q.names??[q.name]).some(name=>texts.some(t=>q.contains?norm(t).includes(norm(name)):norm(t)===norm(name))))return false;
  }
  if(q.pattern){
    if(![node.name,node.value,node.valueText].some(t=>q.pattern.test(String(t??'').replace(/\s+/g,' ').trim())))return false;
  }
  if(q.prop){
    let actual=node.properties?.[q.prop];
    // AX omits "disabled" for enabled controls; don't infer any other state.
    if(q.prop==='disabled'&&actual===undefined)actual=false;
    if(actual!==q.equals&&String(actual)!==String(q.equals))return false;
  }
  return true;
}
const nodeSignature=n=>JSON.stringify({name:n.name,value:n.value,valueText:n.valueText,role:n.role,
  checked:n.properties?.checked,selected:n.properties?.selected,disabled:n.properties?.disabled});
const witnessRows=(nodes,q)=>[...new Set(nodes.filter(n=>matches(n,q)).map(n=>q.changed
  ? JSON.stringify({name:n.name,value:n.value,valueText:n.valueText})
  : nodeSignature(n)))].sort();
function witnessSatisfied(nodes,q,prior) {
  const after=witnessRows(nodes,q);
  if(q.absent)return after.length===0?{after}:null;
  if(!after.length)return null;
  if(q.changed&&(!prior.length||!after.some(s=>!prior.includes(s))))return null;
  return {after};
}
const summarizeQuery=q=>q?{...q,pattern:q.pattern?.source}:null;
function point(rect,spec={x:.5,y:.5}) {
  const y=rect.top+rect.height*(spec.y??.5);
  if(spec.edge==='left-thumb'||spec.edge==='right-thumb'){
    // 96px-high XL thumb inset ~height/2 from its corresponding end.
    const inset=Math.min(rect.height*.5,rect.width*.34);
    return {x:spec.edge==='left-thumb'?rect.left+inset:rect.right-inset,y};
  }
  return{x:rect.left+rect.width*(spec.x??.5),y};
}
const center=r=>point(r);
// A return witness is geometric only, never a synthetic hit or scroll-state
// assertion. The already observed trusted navigation point must remain in
// the returned actionable tile and the unobscured article viewport.
export function returnedTileContainsOriginalPoint(rect,point,viewport) {
  if(!rect||!point||!viewport)return false;
  if(![rect.left,rect.right,rect.top,rect.bottom,point.x,point.y,viewport.width,viewport.height].every(Number.isFinite))return false;
  return point.x>Math.max(0,rect.left)&&point.x<Math.min(viewport.width,rect.right)&&
    point.y>Math.max(64,rect.top)&&point.y<Math.min(viewport.height-88,rect.bottom);
}
const exactRect=(a,b)=>['left','top','width','height'].every(k=>Math.abs(a[k]-b[k])<1);
async function readNodes(api,query) {
  if(query?.stageOnly&&!api.stageAXNames)throw Error('Actual stage AX reader unavailable');
  const nodes=await (query?.stageOnly?api.stageAXNames():api.axNames());
  // The existing harness's sliderInfo reads aria-valuetext directly:
  // Chromium's AX value can be numeric even when Flutter exposes an
  // application-provided formatter. Preserve both read-only witnesses.
  if(!query?.roles?.includes('slider')&&!query?.allowValue)return nodes;
  for(const n of nodes){
    if(n.role!=='slider'||!n.backendDOMNodeId)continue;
    let objectId;
    try{
      const resolved=await api.page.send('DOM.resolveNode',{backendNodeId:n.backendDOMNodeId});
      objectId=resolved.object.objectId;
      if(!objectId)continue;
      const response=await api.page.send('Runtime.callFunctionOn',{
        objectId,returnByValue:true,
        functionDeclaration:'function(){return this.getAttribute?.("aria-valuetext") ?? this.querySelector?.("[role=slider]")?.getAttribute("aria-valuetext") ?? null;}',
      });
      n.valueText=response.result?.value??null;
    }finally{
      if(objectId)await api.page.send('Runtime.releaseObject',{objectId}).catch(()=>{});
    }
  }
  return nodes;
}
// Independently require both distinct native endpoint semantics; the demo's
// visible callback text alone is not enough. Use actual aria-valuetext, not
// the engine's numeric surrogate, even when the pointer-mode input is disabled.
async function rangeEndpointObservation(api,expected){
  const nodes=(await readNodes(api,{roles:['slider'],stageOnly:true}))
    .filter(n=>n.role==='slider'&&n.backendDOMNodeId);
  if(nodes.length!==2||new Set(nodes.map(n=>n.backendDOMNodeId)).size!==2)return null;
  const values=nodes.map(n=>/^(\d+)(?:%| percent)$/i.exec(String(n.valueText??'').trim()));
  if(values.some(v=>!v))return null;
  const sorted=values.map(v=>Number(v[1])).sort((a,b)=>a-b);
  if(sorted.some((v,i)=>v!==expected[i]))return null;
  return nodes.map(n=>({backendDOMNodeId:n.backendDOMNodeId,role:n.role,valueText:n.valueText,disabled:n.properties?.disabled??false}));
}
async function resolveTarget(api,q,{overlay=false,noScroll=false,observations}={}) {
  const opts=api.articleOptions??{};
  const max=noScroll?0:overlay?1:Math.min(opts.scrollAttempts??9,14);
  let last;
  for(let i=0;i<=max;i++){
    let visible=[],all=[];
    // Mirror diagnostic only: retain bounded observations from the existing
    // reads. No additional CDP calls, locator alternatives or input retries.
    const observation=observations?{attempt:i,stage:null,matchingCount:0,candidates:[]}:null;
    if(observation)observations.push(observation);
    const inspect=async()=>{
      visible=[];all=[];
      const allNodes=await readNodes(api,q);
      const rows=observation?new Map():null;
      if(observation){
        const matching=allNodes.filter(n=>matches(n,q));
        observation.matchingCount=matching.length;
        for(const node of matching.slice(0,8)){
          const row={backendDOMNodeId:node.backendDOMNodeId??null,role:node.role,
            disabled:node.properties?.disabled===true,rect:null,
            reason:!node.backendDOMNodeId?'no-backend-node':
              node.properties?.disabled===true&&!(q.allowPointerProxy===true&&node.role==='slider')?'disabled':'not-inspected'};
          observation.candidates.push(row);rows.set(node,row);
        }
      }
      let stage=null;
      if(!overlay&&api.stageAsset){
        const stages=(q.stageOnly?await api.axNames():allNodes).filter(n=>n.backendDOMNodeId&&n.role!=='StaticText'&&n.role!=='InlineTextBox'&&norm(n.name)===norm('Live preview: '+api.stageAsset));
        if(observation)observation.stage={count:stages.length,
          backendDOMNodeIds:stages.slice(0,8).map(n=>n.backendDOMNodeId),rect:null};
        if(stages.length!==1){
          if(observation)observation.reason='stage-root-count';
          return null;
        }
        stage=await api.nodeRect(stages[0]).catch(error=>{
          if(observation)observation.stage.error=String(error).slice(0,200);
          return null;
        });
        if(observation)observation.stage.rect=stage;
        if(!stage){
          if(observation)observation.reason='stage-rect-unavailable';
          return null;
        }
      }
      const nodes=allNodes.filter(n=>n.backendDOMNodeId&&
        (n.properties?.disabled!==true||(q.allowPointerProxy===true&&n.role==='slider'))&&matches(n,q));
      for(const node of nodes){
        const row=rows?.get(node);
        const rect=await api.nodeRect(node).catch(error=>{
          if(row)row.error=String(error).slice(0,200);
          return null;
        });
        if(row)row.rect=rect;
        if(!rect){
          if(row)row.reason='target-rect-unavailable';
          continue;
        }
        // Flutter's web SemanticIncrementable disables its native DOM input
        // in pointer-events mode so the framework receives drag/tap input.
        // Only a narrowly opted-in real slider proxy with measured owner
        // geometry can be targeted; the subsequent callback witness is still
        // mandatory. Never apply this exception to general disabled controls.
        if(node.properties?.disabled===true&&
          !(q.allowPointerProxy===true&&node.role==='slider'&&
            rect.geometryWitness?.kind==='flutter-semantic-incrementable-owner'&&
            rect.geometryWitness.inputDisabled===true)){
          if(row)row.reason='disabled-without-eligible-owner';
          continue;
        }
        // Restrict ordinary targets to the actual current demo. This prevents
        // broad name matches from clicking a similarly titled catalog card.
        if(stage&&(rect.left<stage.left-1||rect.right>stage.right+1||rect.top<stage.top-1||rect.bottom>stage.bottom+1)){
          if(row)row.reason='outside-stage';
          continue;
        }
        all.push({node,rect});
        if(!api.visibleRect(rect,{content:!overlay})){
          if(row)row.reason='outside-visible-viewport';
        }else if(visible.some(p=>exactRect(p.rect,rect))){
          if(row)row.reason='duplicate-visible-rect';
        }else{
          if(row)row.reason='visible';
          visible.push({node,rect});
        }
      }
      if(observation){
        observation.candidateCount=all.length;
        observation.visibleCount=visible.length;
        observation.reason=visible.length===1?'unique-visible':
          visible.length>1?'multiple-visible':all.length?'no-visible-candidate':
            observation.matchingCount?'all-matches-rejected':'no-matching-node';
      }
      if(visible.length===1)return visible[0];
      // Only specifically requested repeated size rows use this policy.
      if(q.choose==='largest'&&visible.length>1){
        const sorted=visible.sort((a,b)=>b.rect.width*b.rect.height-a.rect.width*a.rect.height);
        if(sorted[0].rect.width*sorted[0].rect.height>sorted[1].rect.width*sorted[1].rect.height*1.05)return sorted[0];
      }
      if(visible.length>1)throw Error('Ambiguous visible target: '+JSON.stringify(summarizeQuery(q)));
      return null;
    };
    const result=await inspect();
    if(result)return result;
    last=all.map(p=>({name:p.node.name,value:p.node.value,role:p.node.role,rect:p.rect}));
    if(i===max)break;
    if(overlay){await api.pause(200);continue;}
    const r=all[0]?.rect;
    const delta=r?(r.top+r.bottom)/2-api.viewport.height*.5:api.viewport.height*.38;
    await api.wheel(Math.sign(delta)||1,Math.min(320,Math.max(80,Math.abs(delta))),opts.scrollPoint);
  }
  throw Error('No unique visible semantic target '+JSON.stringify({query:summarizeQuery(q),candidates:last}));
}
async function keyEvent(api,key,modifiers=0,commands=null) {
  const codes={ArrowLeft:37,ArrowUp:38,ArrowRight:39,ArrowDown:40,Escape:27,Enter:13,Tab:9,Backspace:8,Delete:46,Home:36,End:35,a:65};
  if(!codes[key])throw Error('Unplanned key '+key);
  const params={key,code:key==='a'?'KeyA':key,windowsVirtualKeyCode:codes[key],nativeVirtualKeyCode:codes[key],modifiers};
  await api.page.send('Input.dispatchKeyEvent',{type:'rawKeyDown',...params,...(commands?{commands}:{})});
  await api.page.send('Input.dispatchKeyEvent',{type:'keyUp',...params});
}
async function focusedEditor(api) {
  // DOM read only: Flutter's actual HTML text-editing element must own focus.
  const response=await api.page.send('Runtime.evaluate',{returnByValue:true,expression:
    '(() => { let e=document.activeElement; while(e?.shadowRoot?.activeElement)e=e.shadowRoot.activeElement; return !!e && (["INPUT","TEXTAREA"].includes(e.tagName)||e.isContentEditable) && !e.readOnly && !e.disabled && e.type!=="range"; })()'});
  return response.result?.value===true;
}
function input(api,mode,record) {
  let pressed=false,last=null;
  const isTouch=mode==='touch';
  const safe=p=>{
    if(!Number.isFinite(p.x)||!Number.isFinite(p.y)||p.x<1||p.y<1||p.x>api.viewport.width-1||p.y>api.viewport.height-1)
      throw Error('Pointer outside actual viewport: '+JSON.stringify(p));
  };
  async function event(kind,p){
    safe(p);last=p;
    if(isTouch){
      const type={down:'touchStart',move:'touchMove',up:'touchEnd',cancel:'touchCancel'}[kind];
      if(!type)throw Error('Unsupported touch event '+kind);
      await api.page.send('Input.dispatchTouchEvent',{type,touchPoints:kind==='down'||kind==='move'?[{...p,id:1}]:[]});
    }else{
      const type={down:'mousePressed',move:'mouseMoved',up:'mouseReleased',cancel:'mouseReleased'}[kind];
      await api.page.send('Input.dispatchMouseEvent',{type,...p,
        button:kind==='move'?'none':'left',
        buttons:kind==='down'||kind==='move'&&pressed?1:0,clickCount:kind==='move'?0:1});
    }
    record.push({kind,mode,point:p,atMs:performance.now()});
  }
  return {
    async hover(p){if(isTouch)throw Error('Hover is not a touch input');await event('move',p);},
    async down(p,alreadyHovered=false){if(!isTouch&&!alreadyHovered)await event('move',p);await event('down',p);pressed=true;},
    async move(p){if(!pressed)throw Error('No active gesture');await event('move',p);},
    async up(){if(pressed){await event('up',last);pressed=false;}},
    async abort(){if(pressed){await event('cancel',last);pressed=false;}},
    async tap(p,alreadyHovered=false){await this.down(p,alreadyHovered);try{await api.pause(32);}finally{await this.up();}},
  };
}

// Only the known width-changing toolbar recipe opts in. Hover with actual
// CDP input, then measure the unique current semantic target without scrolling.
// A single press is allowed only after two consecutive post-hover readings
// agree with the hovered target. Never click a guessed point or retry a press.
async function settledMouseTarget(api,pointer,query,initial,record){
  let candidate=initial;
  record.mouseTargetObservations=[{kind:'initial',node:initial.node,rect:initial.rect}];
  const same=(a,b)=>a.node.backendDOMNodeId===b.node.backendDOMNodeId&&exactRect(a.rect,b.rect);
  for(let attempt=0;attempt<10;attempt++){
    const p=center(candidate.rect);
    await pointer.hover(p);
    await api.pause(80);
    const first=await resolveTarget(api,query,{noScroll:true});
    record.mouseTargetObservations.push({kind:'after-hover',attempt,node:first.node,rect:first.rect});
    if(!same(candidate,first)){candidate=first;continue;}
    await api.pause(80);
    const second=await resolveTarget(api,query,{noScroll:true});
    record.mouseTargetObservations.push({kind:'confirm',attempt,node:second.node,rect:second.rect});
    if(same(candidate,second)&&same(first,second)&&p.x>second.rect.left&&p.x<second.rect.right&&p.y>second.rect.top&&p.y<second.rect.bottom){
      return {target:second,point:p};
    }
    candidate=second;
  }
  throw Error('Mouse target geometry did not settle before press');
}

/**
 * API adapter for browser_release_smoke:
 * {page, axNames, nodeRect, visibleRect, wheel, pause, until, screenshot,
 *  different, viewport, articleOptions}. Route must be freshly mounted
 * in Preview mode; caller handles route restoration and report checkpoint.
 */
export async function runCatalogInteraction(api,{asset,prefix,inputMode='mouse'}={}) {
  const key=keyOf(asset);
  const recipe=catalogInteractionPlan[key];
  if(!recipe)throw Error('Unmapped catalog asset '+asset);
  if(!/^[\w.-]+$/.test(prefix??''))throw Error('Unique safe capture prefix required');
  if(!['mouse','touch'].includes(inputMode))throw Error('inputMode must be mouse or touch');
  const result={asset,key,prefix,inputMode,classification:recipe.classification,
    status:'running',steps:[],limitations:[...recipe.limitations],motionPolicy:api.motionPolicy??null};
  if(recipe.classification==='static'){
    result.status='static-not-interactive';return result;
  }
  const {page}=api;
  let touchEnabled=false, baseline;
  const started=performance.now();
  try{
    if(inputMode==='touch'){
      await page.send('Emulation.setTouchEmulationEnabled',{enabled:true,maxTouchPoints:1});
      touchEnabled=true;
    }
    baseline=await api.screenshot(prefix+'-interaction-start',{
      asset,prefix,inputMode,sampleKind:'baseline',requestedPhase:null,recipeStepIndex:null});
    for(let index=0;index<recipe.steps.length;index++){
      const step=recipe.steps[index], name=prefix+'-interaction-'+String(index).padStart(2,'0')+'-'+step.phase;
      const rec={phase:step.phase,kind:step.kind,status:'running',query:summarizeQuery(step.target),
        expected:summarizeQuery(step.witness),inputs:[],elapsedStartMs:performance.now()-started};
      result.steps.push(rec);
      const pointer=input(api,inputMode,rec.inputs);
      const capture=(name,sampleKind)=>api.screenshot(name,{
        asset,prefix,inputMode,recipeStepIndex:index,requestedPhase:step.phase,
        actionKind:step.kind,sampleKind,recipeStatus:rec.status,witness:rec.expected,
        // Read the same recipe's query against the actual AX snapshot at
        // each side of the PNG. This is independent of rec.after and does
        // not assert the same optical phase or even the same observed state.
        sampleWitness:step.witness?nodes=>witnessRows(nodes,{...step.witness,
          allowValue:step.allowValue||step.witness.allowValue}):null,
      });
      if(step.mouseOnly&&inputMode==='touch'||step.touchOnly&&inputMode==='mouse'){
        rec.status='mode-not-attempted';rec.reason='Alternative input-mode recipe';continue;
      }
      if(step.standardMotionOnly||step.reducedMotionOnly){
        if(!['standard','reduced'].includes(api.motionPolicy)){
          rec.status='blocked';rec.error='Actual motion policy unavailable';result.status='partial';break;
        }
        if(step.standardMotionOnly&&api.motionPolicy==='reduced'||step.reducedMotionOnly&&api.motionPolicy==='standard'){
          rec.status='mode-not-attempted';rec.reason='Observed alternate motion policy';continue;
        }
      }
      try{
        let target,settledPoint;
        if(step.target&&!step.activeEditor){
          if(key==='slide_to_confirm_mirror_demo'&&step.phase==='confirm'){
            rec.targetAcquisitionObservations=[];
          }
          target=await resolveTarget(api,step.target,{overlay:step.overlay,
            observations:rec.targetAcquisitionObservations});
          if(step.settleMouseTarget&&inputMode==='mouse'){
            const settled=await settledMouseTarget(api,pointer,step.target,target,rec);
            target=settled.target;settledPoint=settled.point;
          }
          rec.target={node:target.node,rect:target.rect};
        }
        // Read the baseline AFTER real target scrolling; a witness must
        // not appear merely because scrolling exposed an unchanged value.
        const query=step.witness?{...step.witness,allowValue:step.allowValue||step.witness.allowValue}:null;
        const before=await readNodes(api,query);
        const prior=query?witnessRows(before,query):[];
        rec.before=prior;
        let heldObservation=null;
        if(query?.changed&&!prior.length)throw Error('Missing baseline for changed-state witness');
        // A fresh postcondition must actually change; do not accept a
        // pre-existing label. Wait observations may deliberately allow an
        // already completed transition (e.g. a transient action status).
        if(query&&!query.changed&&!step.allowExisting&&
          (query.absent?prior.length===0:prior.length>0))throw Error('Witness already satisfied before input/observation');
        if(step.kind==='tap'){
          if(settledPoint!==undefined){
            const final=await resolveTarget(api,step.target,{noScroll:true});
            rec.mouseTargetObservations.push({kind:'pre-press',node:final.node,rect:final.rect});
            if(final.node.backendDOMNodeId!==target.node.backendDOMNodeId||!exactRect(final.rect,target.rect)||
              settledPoint.x<=final.rect.left||settledPoint.x>=final.rect.right||settledPoint.y<=final.rect.top||settledPoint.y>=final.rect.bottom)
              throw Error('Mouse target changed after baseline before press');
            rec.target={node:final.node,rect:final.rect};
          }
          await pointer.tap(settledPoint??center(target.rect),settledPoint!==undefined);
        }
        else if(step.kind==='hover')await pointer.hover(center(target.rect));
        else if(step.kind==='hold'){
          await pointer.down(center(target.rect));
          await api.pause(step.wait);
          rec.heldFrame=await capture(name+'-held','held');
          await pointer.up();
        }else if(step.kind==='drag'){
          const from=point(target.rect,step.start);
          const to=step.end.dx!==undefined?{x:from.x+step.end.dx,y:from.y+(step.end.dy??0)}:point(target.rect,step.end);
          await pointer.down(from);
          for(let j=1;j<=10;j++){
            await pointer.move({x:from.x+(to.x-from.x)*j/10,y:from.y+(to.y-from.y)*j/10});
            await api.pause(28);
          }
          if(step.witnessWhileHeld){
            // This is an actual AX read before release, not an inference from
            // the held screenshot. Failure remains blocked and aborts input.
            heldObservation=await api.until('catalog held witness '+step.phase,
              async()=>witnessSatisfied(await readNodes(api,query),query,prior),step.timeout??5000);
            rec.heldWitness={after:heldObservation.after,atMs:performance.now()};
          }
          rec.heldFrame=await capture(name+'-held','held');
          await pointer.up();
        }else if(step.kind==='keys'){
          if(step.nativeEndpointValues){
            rec.nativeEndpointsBefore=await api.until('actual native endpoint values before '+step.phase,
              ()=>rangeEndpointObservation(api,step.nativeEndpointValues.before),2000);
          }
          if(step.focusWitness){
            rec.focusWitness=await api.until('actual framework focus witness '+step.phase,async()=>{
              const rows=witnessRows(await readNodes(api,step.focusWitness),step.focusWitness);
              return rows.length?rows:null;
            },2000);
          }
          if(step.focus){
            const focused=async()=>{
              const focused=(await readNodes(api,step.focus)).find(n=>n.properties?.focused===true&&matches(n,step.focus));
              if(focused)rec.focused=focused;
              return focused;
            };
            // Pointer activation need not request keyboard focus on every
            // platform. Use actual bounded keyboard traversal, not .focus()
            // or application-state injection; require the native AX witness.
            let observed=await focused();
            for(let i=0;!observed&&i<48;i++){
              await keyEvent(api,'Tab');rec.inputs.push({kind:'key',key:'Tab',purpose:'native-focus-traversal'});
              await api.pause(80);observed=await focused();
            }
            if(!observed)throw Error('Native keyboard focus not reachable: '+step.phase);
          }
          for(const k of step.sequence){await keyEvent(api,k);rec.inputs.push({kind:'key',key:k});await api.pause(80);}
        }else if(step.kind==='type'){
          if(step.activeEditor){
            await api.until('native editor focus',async()=>{
              if(!await focusedEditor(api))return false;
              return (await readNodes(api,step.target)).some(
                n=>n.properties?.focused===true&&matches(n,step.target));
            },2500);
            rec.inputs.push({kind:'active-editor',target:step.target.name,purpose:'autofocus native editor without pointer retarget'});
          }else{
            await pointer.tap(center(target.rect));
            await api.until('native editor focus',async()=>{
              if(!await focusedEditor(api))return false;
              return (await readNodes(api,step.target)).some(
                n=>n.properties?.focused===true&&matches(n,step.target));
            },2500);
          }
          await api.pause(120);
          if(step.replace){
            const isMac=await api.page.send('Runtime.evaluate',{expression:'/mac/i.test(navigator.platform)',returnByValue:true}).then(r=>r.result?.value===true).catch(()=>false);
            const modifier=isMac?4:2;
            await keyEvent(api,'a',modifier,['selectAll']);await api.pause(60);
            await keyEvent(api,'Backspace');await api.pause(80);
            rec.inputs.push({kind:'key',key:(isMac?'Meta':'Ctrl')+'+A(selectAll) then Backspace'});
          }
          if(inputMode==='touch'){
            const special={'.':{key:'.',code:'Period',vk:190},'-':{key:'-',code:'Minus',vk:189},'@':{key:'@',code:'Digit2',vk:50},' ':{key:' ',code:'Space',vk:32},'_':{key:'_',code:'Minus',vk:189},'+':{key:'+',code:'Equal',vk:187},'!':{key:'!',code:'Digit1',vk:49}};
            for(const ch of step.text){
              const s=special[ch];
              const codeKey=s?.key??ch;
              const code=s?.code??(/[a-z]/i.test(ch)?'Key'+ch.toUpperCase():ch);
              const vk=s?.vk??ch.toUpperCase().charCodeAt(0);
              await page.send('Input.dispatchKeyEvent',{type:'keyDown',key:codeKey,code,text:ch,unmodifiedText:ch,windowsVirtualKeyCode:vk,nativeVirtualKeyCode:vk});
              await page.send('Input.dispatchKeyEvent',{type:'keyUp',key:codeKey,code,windowsVirtualKeyCode:vk,nativeVirtualKeyCode:vk});
              rec.inputs.push({kind:'key',key:ch});
              await api.pause(25);
            }
            await api.pause(120);
          }else{
            await page.send('Input.insertText',{text:step.text});
            rec.inputs.push({kind:'insertText',text:step.text});
            await api.pause(100);
          }
        }else if(step.kind!=='wait')throw Error('Unknown recipe action '+step.kind);
        if(step.wait&&step.kind!=='hold')await api.pause(step.wait);
        if(query){
          const observed=heldObservation??await api.until('catalog witness '+step.phase,
            async()=>witnessSatisfied(await readNodes(api,query),query,prior),step.timeout??5000);
          rec.after=observed.after;
          rec.status='witness-observed';
        }else rec.status='input-frame-only';
        if(step.nativeEndpointValues){
          rec.nativeEndpointsAfter=await api.until('actual native endpoint values after '+step.phase,
            ()=>rangeEndpointObservation(api,step.nativeEndpointValues.after),2000);
        }
        if(step.clipboard)rec.clipboard=await api.copiedSource(step.clipboard);
        rec.frame=await capture(name,'post-action');
        if(step.pixelChange){
          if(api.motionPolicy==='reduced'&&recipe.classification==='motion-only'){
            if(baseline.sha256!==rec.frame.sha256)throw Error('Reduced-motion capture changed during autonomous motion check');
            rec.status='reduced-motion-frame-identical';
            result.limitations.push('Actual accessibility policy requested reduced motion; frozen frames are a reduced-motion witness only. Standard-motion phase acceptance remains separate.');
          }else{
            api.different(baseline,rec.frame,step.phase);rec.status='motion-frame-different';
          }
        }
        rec.elapsedEndMs=performance.now()-started;
      }catch(error){
        rec.status='blocked';rec.error=String(error);
        try{rec.blockedFrame=await capture(name+'-blocked','blocked');}catch(e){rec.blockedFrameError=String(e);}
        result.status='partial';break;
      }finally{
        try{await pointer.abort();}catch(error){rec.releaseError=String(error);result.status='partial';}
      }
    }
    if(result.status!=='partial'){
      const witnessed=result.steps.filter(s=>s.status==='witness-observed').length;
      result.status=result.steps.every(s=>s.status==='mode-not-attempted')?'input-not-applicable':recipe.classification==='motion-only'?(result.steps.some(s=>s.status==='reduced-motion-frame-identical')?'reduced-motion-witnessed':'motion-recorded'):
        witnessed?'state-witnessed':'input-recorded';
    }
  }catch(error){result.status='partial';result.error=String(error);}
  finally{
    if(touchEnabled)try{await page.send('Emulation.setTouchEmulationEnabled',api.viewport.mobile?{enabled:true,maxTouchPoints:1}:{enabled:false});}
    catch(error){result.status='partial';result.touchCleanupError=String(error);}
    result.elapsedMs=performance.now()-started;
  }
  return result;
}
