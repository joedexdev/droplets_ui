# Droplets UI demos

See the real Flutter widgets in motion, then [try them in the live Gallery and documentation](https://droplets.makerr.site/). Select a video title to watch or download its MP4 (H.264, stereo AAC). The linked Dart sources show the corresponding implementation or gallery usage.

## Films

| Film (MP4) | Duration | What to look for |
| --- | ---: | --- |
| [Floating Glass](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/films/floating-glass.mp4) | 50.4 s | The full 15-component tour: follow a single slider, compare its two-handle counterpart, then see the toolbar, glass card and alarm control in depth. |
| [In Motion](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/films/in-motion.mp4) | 35.2 s | A closer, front-on look at the interactions, from search and notifications to the final slide to confirm. |
| [High Pulse](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/films/high-pulse.mp4) | 22.4 s | A short cut on the beat: text spark, button press, scrolling reel and segmented lens. |

The films are 1920 × 1080 at 30 fps. Explore the [Flutter gallery source](../pkg/droplets_ui/example/lib/) for the underlying demos.

## Individual components

| Component (MP4) | Duration | Interaction | Dart source |
| --- | ---: | --- | --- |
| [Button](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/button.mp4) | 10.8 s | Hover, press, then switch between Play and Pause. | [LiquidButton](../pkg/droplets_ui/lib/src/controls/liquid_button.dart) · [Press demo](../pkg/droplets_ui/example/lib/catalog_demos/press_demo.dart) |
| [Switch](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/switch.mp4) | 10.8 s | Watch the thumb move between its on and off positions. | [LiquidSwitch](../pkg/droplets_ui/lib/src/controls/liquid_switch.dart) |
| [Range Slider](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/range-slider.mp4) | 10.8 s | Drag each end of a two-handle range independently. | [LiquidRangeSlider](../pkg/droplets_ui/lib/src/controls/liquid_range_slider.dart) |
| [Tabs](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/tabs.mp4) | 10.8 s | Tap a segment, then drag the moving lens between options. | [LiquidSlidingSegmentedControl](../pkg/droplets_ui/lib/src/controls/liquid_sliding_segmented_control.dart) |
| [Date Reel](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/date-reel.mp4) | 10.8 s | Change the time presets and spin the minute reel. | [LiquidDateReel](../pkg/droplets_ui/lib/src/controls/liquid_date_reel.dart) |
| [Menu](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/menu.mp4) | 10.0 s | Open the glass menu and select an action. | [LiquidMenuAnchor](../pkg/droplets_ui/lib/src/controls/liquid_menu_anchor.dart) |
| [Accordion](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/accordion.mp4) | 10.0 s | Expand and collapse the glass section. | [LiquidAccordion](../pkg/droplets_ui/lib/src/controls/liquid_accordion.dart) |
| [Input](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/input.mp4) | 10.0 s | Focus and enter text in an optical glass field. | [LiquidEditableText](../pkg/droplets_ui/lib/src/controls/liquid_editable_text.dart) |
| [Toast](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/toast.mp4) | 10.0 s | Reveal and dismiss a notification. | [LiquidToast](../pkg/droplets_ui/lib/src/controls/liquid_toast.dart) · [Toast demo](../pkg/droplets_ui/example/lib/catalog_remaining_variants/toast_basic_demo.dart) |
| [Sweep](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/sweep.mp4) | 10.0 s | Trigger a simulated payment and see the Gather/Sweep transition. | [LiquidSweepSurface](../pkg/droplets_ui/lib/src/foundation/liquid_sweep_surface.dart) · [Sweep demo](../pkg/droplets_ui/example/lib/catalog_remaining_variants/sweep_basic_demo.dart) |
| [Slider](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/slider.mp4) | 6.3 s | Drag the single glass thumb and watch the value change. | [LiquidSlider](../pkg/droplets_ui/lib/src/controls/liquid_slider.dart) |
| [Slide to Stop / Snooze](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/components/slide-to-stop.mp4) | 6.0 s | The lens nudges, rolls across the alarm control, then faces forward as the alarm stops. Snooze is the separate orange button. | [LiquidSlideToConfirm](../pkg/droplets_ui/lib/src/controls/liquid_slide_to_confirm.dart) · [Alarm demo](../pkg/droplets_ui/example/lib/catalog_variants/slide_to_confirm_mirror_demo.dart) |

Component clips are 1080 × 1080 (30 or 60 fps). Each uses its own synchronized interaction sounds and the same short water-drop brand signature. For install commands, examples and additional controls, visit the [full documentation](https://droplets.makerr.site/) or the [agent-friendly index](../llms.txt).

## Audio credits

The launch films use two original instrumentals created for Droplets UI with Google Flow Music (Lyria 4): *Crystalline Interface* for **In Motion**, and *Lumina UI* for **Floating Glass** and **High Pulse**. The component sound effects were created for these clips with Google Flow’s Mondo Sónico, then edited to the gestures. For package code and third-party acknowledgments, see the [project credits](../Credits.md).
