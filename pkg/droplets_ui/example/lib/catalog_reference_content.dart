// Article content for the Flutter 0.2 documentation, adapted from the
// bilalgursen/liquid-glass docs tree (src/docs/content.ts, branch tree at
// 64e8148) and matched to this package's public Flutter APIs. Reference
// behavior is described as design intent; limitations state what the Flutter
// controls actually do. Usage snippets assume caller-owned state and callbacks.
//
// Integration: look up catalogReferenceContent[entry.file] for component
// articles (not individual variants), and catalogReferenceGuides[guide.title].
// Render limitations separately from design notes and retain existing live
// demonstration source and per-demo acceptance statements.

/// Individual gallery helpers imported by demo files. All are bundled as
/// raw Dart for the Code tab, independently of their compiled widget code.
const catalogSupportSources = {
  'lib/catalog_appearance.dart',
  'lib/catalog_choice.dart',
  'lib/catalog_icons.dart',
  'lib/catalog_text.dart',
};

enum CatalogCodeLanguage { dart, yaml, shell, plain }

class CatalogReferenceSection {
  const CatalogReferenceSection(
    this.title,
    this.body, {
    this.code,
    this.language = CatalogCodeLanguage.dart,
    this.codeTitle = "Snippet",
  });

  final String title;
  final String body;
  final String? code;
  final CatalogCodeLanguage language;
  final String codeTitle;
}

class CatalogReferenceProperty {
  const CatalogReferenceProperty(this.name, this.type, this.description);

  final String name;
  final String type;
  final String description;
}

class CatalogReferenceContent {
  const CatalogReferenceContent({
    required this.upstreamSlug,
    required this.apiName,
    required this.description,
    required this.useFor,
    required this.notFor,
    required this.notes,
    this.usage,
    required this.properties,
    required this.accessibility,
    this.limitations = const [],
  });

  /// Null for Flutter-specific additions without an upstream article.
  final String? upstreamSlug;
  final String apiName;
  final String description;
  final List<String> useFor;
  final List<String> notFor;
  final List<CatalogReferenceSection> notes;
  final String? usage;
  final List<CatalogReferenceProperty> properties;
  final List<String> accessibility;
  final List<String> limitations;
}

class CatalogReferenceGuide {
  const CatalogReferenceGuide({
    required this.upstreamSlug,
    required this.description,
    required this.sections,
  });

  final String upstreamSlug;
  final String description;
  final List<CatalogReferenceSection> sections;
}

/// The ordinary import uses Flutter Widgets; interoperability tests
/// may have a Material dependency, but consumers and gallery controls do not.
const catalogReferenceDependency =
    "dependencies:\n  droplets_ui:\n    path: /absolute/path/to/droplets_ui/pkg/droplets_ui";
const catalogReferenceInstall =
    "import 'package:flutter/widgets.dart';\nimport 'package:droplets_ui/droplets_ui.dart';";
const catalogReferencePackageNote =
    'The droplets_ui 0.2.0-dev.4 development prerelease requires '
    'Dart ^3.14.4 and Flutter >=3.50.4; its runtime dependencies are Flutter '
    'and intl. No Material UI package is required.';

const Map<String, CatalogReferenceContent> catalogReferenceContent = {
  "surface_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletMaterial",
    description: "Compare clear, frosted and hybrid glass over one gradient.",
    useFor: [
      "Preview the clear, frosted and hybrid presets side by side.",
      "Choose a material for a control, a surface or a whole theme.",
    ],
    notFor: [
      "Selecting renderer quality or enabling a GPU backend; quality is a separate setting.",
    ],
    notes: [
      CatalogReferenceSection(
        "Material presets",
        "DropletMaterial.clear bends the backdrop through its edge with a light tint; frosted blurs and milks it; hybrid is frosted glass with a brighter directional rim. hybridFor(Brightness) resolves hybridDark on dark pages so light content keeps contrast. tinted(color) gives own-color glass with a translucent rim, while solid(color) paints without capture.",
      ),
      CatalogReferenceSection(
        "Backdrop and tint",
        "Clear and frosted presets need something visible behind them: colour, a gradient, an image, text or shapes. Over a flat single-colour panel, use tinted(color) or solid(color); the tint alpha controls how much colour covers the backdrop. Set an app default with DropletThemeData(material: ...) and override one control with material:.",
        code: "DropletButton(\n  material: DropletMaterial.hybrid,\n  onPressed: onPlay,\n  child: const Text('Hybrid'),\n)",
      ),
    ],
    usage: "DropletButton(material: DropletMaterial.hybrid, onPressed: onPlay, child: const Text(\"Hybrid\"))",
    properties: [
      CatalogReferenceProperty(
        "tint / blurSigma",
        "Color / double",
        "Own-colour overlay and blur sigma (0–64); clear uses blur 0, frosted/hybrid 10 and tinted 3.",
      ),
      CatalogReferenceProperty(
        "optics",
        "DropletOptics",
        "Refraction, dispersion, magnification, saturation, lighting and optional press light.",
      ),
      CatalogReferenceProperty(
        "isTinted / isSolid",
        "bool",
        "Own-colour gel (tinted) or opaque pass-through (solid).",
      ),
      CatalogReferenceProperty(
        "hybridFor",
        "factory",
        "Resolves hybrid on light pages and hybridDark on dark pages for a Brightness.",
      ),
    ],
    accessibility: [
      "Check text contrast over both bright and dark parts of the backdrop; the material does not guarantee contrast by itself.",
      "Respect reduced motion and high contrast; solid and high-contrast paths reduce or skip optical effects.",
    ],
    limitations: [
      "Colours and blur change with the backdrop; compare on the content you will ship, not only a flat test surface.",
      "tinted and solid do not refract the backdrop; use a visible scene or explicit source for clear glass.",
    ],
  ),
  "animated_counter_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedCounter",
    description: "Rolls each changed digit through a ten-face drum with a landing spring.",
    useFor: [
      "Show changing totals, quantities, scores, distances and timers.",
      "Animate formatted numbers while signs, currency symbols and separators stay put.",
    ],
    notFor: [
      "Animating paragraphs or replacing a whole control; use DropletAnimatedSwap or DropletAnimatedReveal.",
    ],
    notes: [
      CatalogReferenceSection(
        "Rolling digits",
        "Each changed digit sits on a ten-face drum and turns through the numbers up to its target, 130 ms per number with each column starting 90 ms after the one before. Neighbouring numbers pass smaller, dimmer and blurred, the landing target pulls back to .94, springs to 1.03 and settles over 740 ms. A digit that does not change stays still; separators stay in place and other glyphs or unsupported numerals stay put. The final formatted value is announced once per change.",
        code: "DropletAnimatedCounter(\n  value: 99,\n  duration: const Duration(milliseconds: 970),\n  follow: true,\n  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600),\n)",
      ),
      CatalogReferenceSection(
        "Timing, direction and interruption",
        "Defaults to 970 ms for one single-column, one-step roll (130 ms step + 100 ms anticipation + 740 ms landing); longer rolls scale with the number of steps and columns. curve eases drum rotation and defaults to Cubic(0.35, -0.02, 0.43, 1), while the landing uses its own damped spring. A new value during a roll continues from the current drum position; onEnd fires when a roll completes and interrupted rolls do not call it. Set follow: true to turn the drum in the direction the value moved; false always turns onward. System reduced motion, DropletMotion.none and muted TickerMode snap to the target without animating, and no ticker or timer runs at rest.",
      ),
    ],
    usage: "DropletAnimatedCounter(\n  value: 99,\n  duration: const Duration(milliseconds: 970),\n  follow: true,\n)",
    properties: [
      CatalogReferenceProperty(
        "value / formatter",
        "num / String Function(num)?",
        "Number to display and optional text formatter; defaults to value.toString().",
      ),
      CatalogReferenceProperty(
        "style",
        "TextStyle?",
        "Merged over the ambient DefaultTextStyle; defaults to a 14 px base when unset.",
      ),
      CatalogReferenceProperty(
        "duration / curve",
        "Duration / Curve",
        "Defaults to 970 ms for a one-step single-column roll and Cubic(0.35, -0.02, 0.43, 1); longer rolls scale by steps and columns.",
      ),
      CatalogReferenceProperty(
        "onEnd",
        "VoidCallback?",
        "Runs once each time a roll completes; interrupted rolls do not call it.",
      ),
    ],
    accessibility: [
      "The final formatted value is announced once per change; avoid a live counter for rapidly changing clocks.",
      "Respect reduced motion, which snaps the value; keep surrounding units readable.",
    ],
    limitations: [
      "Digits in common decimal Unicode blocks roll on a ten-face drum; other glyphs and unsupported numerals stay in place.",
      "Longer rolls take longer as steps and columns increase, and the width follows the formatted text, so reserve space when adjacent content must not shift.",
    ],
  ),
  "animated_swap_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedSwap",
    description: "Swaps text letter by letter and other children as one piece.",
    useFor: [
      "Swapping a short label, icon or status inside a stable control.",
      "Replacing one keyed child without remounting its parent.",
    ],
    notFor: [
      "Continuously changing numbers; use DropletAnimatedCounter.",
      "Coordinating many unrelated animations at once; key or wrap them yourself.",
    ],
    notes: [
      CatalogReferenceSection(
        "Keyed replacement",
        "A swap animates when Widget.canUpdate reports a different child, such as a new ValueKey or a different widget type; content present from the start does not animate. Plain Text or RichText enters letter by letter out of a blur and the dark over 400 ms ease-out with a 10 ms delay per letter. Icons and other widgets rise in as one piece over 380 ms with Cubic(0.2, 0.8, 0.2, 1), 3 px blur and a 4 px translate. While the new child enters, the previous child stays hidden and is excluded from pointer, focus and semantics, then unmounts when the swap completes.",
        code: "DropletAnimatedSwap(\n  child: Text(\n    notifications ? 'On' : 'Off',\n    key: ValueKey(notifications),\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Overrides and interruption",
        "duration and curve are optional overrides; leave them null to use the reference timing for the incoming child kind, while setting either overrides it for both text and other widgets. A rapid replacement restarts the incoming transition on the latest child, keeps the interrupted content hidden, and does not call onEnd for the interrupted swap. System reduced motion, disabled theme motion and muted TickerMode snap to the new child; a ticker runs only while a swap is in flight.",
      ),
    ],
    usage: "DropletAnimatedSwap(child: const Text(\"Play\"))",
    properties: [
      CatalogReferenceProperty(
        "child / duration",
        "Widget / Duration?",
        "Current child and optional total duration override; null uses 400 ms for text or 380 ms for other children.",
      ),
      CatalogReferenceProperty(
        "curve",
        "Curve?",
        "Optional easing override; null uses easeOut for text and Cubic(0.2, 0.8, 0.2, 1) otherwise.",
      ),
      CatalogReferenceProperty(
        "onEnd",
        "VoidCallback?",
        "Runs once each time a swap completes; interrupted swaps do not call it.",
      ),
    ],
    accessibility: [
      "Only the current child is exposed to pointer, focus and semantics; the outgoing child stays hidden while the new one enters.",
      "Use meaningful keyed content and respect reduced motion, which snaps the swap.",
    ],
    limitations: [
      "Only changes detected by Widget.canUpdate animate; initial content and unkeyed same-type rebuilds do not.",
      "Animates a single child at a time; compose separate swaps for independent regions.",
    ],
  ),
  "animated_reveal_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedReveal",
    description: "Grows or collapses a child by extent and opacity.",
    useFor: [
      "Disclosing a short label or supporting details inside a control or panel.",
      "Revealing content with reduced-motion support and focus containment.",
    ],
    notFor: [
      "Large collapsible sections with headers; use DropletAccordion or DropletExpansionTile.",
      "Keeping hidden content in the focus order.",
    ],
    notes: [
      CatalogReferenceSection(
        "Reveal behavior",
        "visible: true expands from zero extent along axis (vertical by default, horizontal for inline labels) while fading in; visible: false collapses and fades out. Default alignment follows reading direction. While hidden the child is removed from hit testing, focus, semantics and tickers. maintainState: false unmounts it after collapse, while maintainState: true keeps its state mounted and offstage.",
        code: "DropletAnimatedReveal(\n  visible: notifications,\n  axis: Axis.horizontal,\n  child: const Text('Details'),\n)",
      ),
      CatalogReferenceSection(
        "Motion",
        "Defaults to 280 ms with Curves.easeOutCubic, and onEnd runs after reveal or hide completes. Rapid toggles retarget in place. System reduced motion, disabled theme motion and muted TickerMode jump to the target; a zero duration also snaps.",
      ),
    ],
    usage:
        "DropletAnimatedReveal(visible: true, child: const Text(\"Library\"))",
    properties: [
      CatalogReferenceProperty(
        "visible / maintainState",
        "bool / bool",
        "Visibility flag and whether hidden content stays mounted; both default false.",
      ),
      CatalogReferenceProperty(
        "child",
        "Widget",
        "Required content to reveal or hide.",
      ),
      CatalogReferenceProperty(
        "axis / alignment",
        "Axis / AlignmentGeometry?",
        "Reveal direction and alignment; defaults to vertical and reading-direction start.",
      ),
      CatalogReferenceProperty(
        "duration / curve",
        "Duration / Curve",
        "Defaults to 280 ms and Curves.easeOutCubic.",
      ),
      CatalogReferenceProperty(
        "onEnd",
        "VoidCallback?",
        "Runs once after a reveal or hide completes.",
      ),
    ],
    accessibility: [
      "Hidden children are excluded from focus, pointer and semantics, even with maintainState enabled.",
      "Respect reduced motion; the reveal snaps instead of animating.",
    ],
    limitations: [
      "Retaining state with maintainState keeps the hidden subtree allocated.",
      "Only animates extent and opacity; use DropletAccordion or DropletExpansionTile for collapsible sections with headers.",
    ],
  ),
  "animated_lens_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedLens<T>",
    description:
        "Springs a passive glass lens between uniquely valued targets.",
    useFor: [
      "Moving a selection highlight across tabs, filters or uneven labels.",
      "Following a selection through scrolling, resizing, reordering or RTL changes.",
    ],
    notFor: [
      "Implementing selection, focus or gestures; each target still needs a real control.",
      "Refracting the selected label itself; the lens paints behind a crisp foreground.",
    ],
    notes: [
      CatalogReferenceSection(
        "Following a value",
        "Register each option with a unique DropletLensTarget<T> value and set DropletAnimatedLens<T>.follow(value: ...). After layout the lens measures the matching target and springs to it; if no unique target matches it hides. Targets re-measure after scrolling, resizing, text scaling, reordering and reading-direction changes. Use DropletAnimatedLens(target: Rect) for manual geometry or .controlled(controller: DropletLensController) for imperative moves.",
        code: "DropletAnimatedLens<String>.follow(\n  value: 'day',\n  child: Row(\n    mainAxisSize: MainAxisSize.min,\n    children: [\n      DropletLensTarget<String>(\n        value: 'day',\n        child: DropletActionTarget(\n          onPressed: onPlay,\n          child: const Padding(\n            padding: EdgeInsets.symmetric(horizontal: 12),\n            child: Text('Day'),\n          ),\n        ),\n      ),\n      DropletLensTarget<String>(\n        value: 'week',\n        child: DropletActionTarget(\n          onPressed: onPause,\n          child: const Padding(\n            padding: EdgeInsets.symmetric(horizontal: 12),\n            child: Text('Week'),\n          ),\n        ),\n      ),\n    ],\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Lens appearance and state",
        "The lens is passive: it adds no gesture recognizer, focus node or semantics. restingColor draws a flat resting highlight and material takes over while traveling; cornerRadius, swellOnTravel, pressScale, hoverExpansion, pressed, dragging, hovered and lightPosition tune the response. Read DropletAnimatedLens.isTravelingOf(context) in descendants to adjust foreground contrast during travel. Reduced motion or disabled theme motion hides the spring travel.",
      ),
    ],
    usage: "DropletAnimatedLens<int>.follow(value: 1, child: const DropletLensTarget<int>(value: 1, child: Text(\"One\")))",
    properties: [
      CatalogReferenceProperty(
        "value / child",
        "T / Widget",
        "Selected target value for follow and the tree containing its DropletLensTarget widgets.",
      ),
      CatalogReferenceProperty(
        "target",
        "Rect?",
        "Manual lens rectangle in child-local coordinates; null hides the lens.",
      ),
      CatalogReferenceProperty(
        "controller",
        "DropletLensController?",
        "Imperative target, interaction state and pulse control for .controlled.",
      ),
      CatalogReferenceProperty(
        "cornerRadius / material / restingColor",
        "double? / DropletMaterial? / Color?",
        "Capsule radius default, glass material and optional flat resting highlight.",
      ),
      CatalogReferenceProperty(
        "motion / snap",
        "DropletMotion? / bool",
        "Spring configuration and immediate snapping.",
      ),
      CatalogReferenceProperty(
        "swellOnTravel / pressScale / hoverExpansion",
        "bool / Size / double",
        "Travel swell, pressed scale and extra hover enlargement.",
      ),
      CatalogReferenceProperty(
        "pressed / dragging / hovered / lightPosition",
        "bool / bool / bool / Offset?",
        "Interaction state and local light origin for manual control.",
      ),
      CatalogReferenceProperty(
        "renderer / quality",
        "DropletRenderMode / DropletQuality?",
        "Renderer preference and quality override.",
      ),
    ],
    accessibility: [
      "Targets add no semantics; ensure the control inside each target exposes selection and activation and works without the lens.",
      "Do not rely on colour or position alone; keyboard traversal and reduced motion must remain usable.",
    ],
    limitations: [
      "Duplicate target values are reported as Flutter errors and hide the lens for that value while duplicates exist.",
      "The foreground stays crisp; the lens does not magnify or refract selected text.",
    ],
  ),
  "settings_card_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletSettingsCard",
    description: "Edits one normalized level with save progress, error recovery and retry.",
    useFor: [
      "Saving one normalized setting (slider plus preset menu) with a visible save state.",
      "An editable workflow block to copy into an app and connect to your own service.",
    ],
    notFor: [
      "Coordinating a multi-field form; own a shared DropletActionController and compose the controls directly.",
      "Editing arbitrary types; this card edits one double in the 0..1 range.",
    ],
    notes: [
      CatalogReferenceSection(
        "Draft ownership",
        "The card owns a local draft initialized from initialValue and disables the slider, preset menu and save button while onSave runs. A failed save keeps the draft so the user can retry; editing after a success resets completion so you can save again. Change the card key to load a different draft. The demo injects artificial delay and failure; onSave(double value) receives the current draft and its Future decides success or failure.",
      ),
      CatalogReferenceSection(
        "Title and lifecycle hooks",
        "title defaults to 'Brightness' and appears beside a preset menu. onStarted, onCompleted and onError report lifecycle events without replacing onSave. The card owns its DropletActionController internally, so these callbacks are your integration points; pass the same error handling to your own telemetry or user-facing status.",
      ),
    ],
    usage: "DropletSettingsCard(onSave: (level) async => deploy())",
    properties: [
      CatalogReferenceProperty(
        "initialValue / onSave",
        "double / Future<void> Function(double)",
        "Starting draft (default .5, asserted 0..1) and required save operation receiving the current draft.",
      ),
      CatalogReferenceProperty(
        "title",
        "String",
        "Heading text shown in the card; defaults to Brightness.",
      ),
      CatalogReferenceProperty(
        "onStarted / onCompleted / onError",
        "Callbacks",
        "Observe save start, success, or failure with the original error and stack trace.",
      ),
    ],
    accessibility: [
      "Use Tab to reach the slider and arrow keys to adjust it; saving temporarily disables both editors.",
      "Keep a visible text status for save success or failure and announce it through your app's semantics if the result matters.",
    ],
    limitations: [
      "Edits one double from 0 to 1 only; compose your own fields with DropletActionController for larger forms.",
      "The demo's delay and failure are simulated; connect onSave to real persistence.",
    ],
  ),
  "media_toolbar_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletMediaToolbar",
    description: "Controls playback with seek buttons, an animated clock and an optional speed menu.",
    useFor: [
      "Controlling an existing player without building transport controls.",
      "Showing a playback clock and speed picker in one responsive row.",
    ],
    notFor: [
      "Loading media, managing audio sessions or owning a player clock; your app supplies position and callbacks.",
    ],
    notes: [
      CatalogReferenceSection(
        "Controlled playback",
        "playing selects the play or pause icon and label, position is formatted as minutes and seconds through DropletAnimatedCounter, and the -10/+10 buttons call onSeek with a clamped Duration (never before zero). onPlayPause is required. Providing onSpeedChanged adds a 0.5x, 1x, 1.5x and 2x speed menu; omit it to hide that control. The toolbar wraps on narrow widths, while your player owns the clock and state updates.",
      ),
      CatalogReferenceSection(
        "Editable block",
        "Install this workflow with droplet add media-toolbar; add --example for a runnable entry point. The block stays controlled, so the same widget works with a real audio or video player and with a simulated gallery clock.",
      ),
    ],
    usage: "DropletMediaToolbar(playing: false, position: Duration.zero, onPlayPause: onPlay, onSeek: (time) {})",
    properties: [
      CatalogReferenceProperty(
        "playing / position",
        "bool / Duration",
        "Required controlled playback flag and current player position.",
      ),
      CatalogReferenceProperty(
        "onPlayPause / onSeek",
        "VoidCallback? / ValueChanged<Duration>?",
        "Required play/pause action and seek request callback; seek is clamped at zero.",
      ),
      CatalogReferenceProperty(
        "onSpeedChanged",
        "ValueChanged<double>?",
        "When set, shows a speed menu for 0.5x–2x playback rates.",
      ),
    ],
    accessibility: [
      "Transport buttons keep semantic labels that switch with playing state; pair them with your player status.",
      "Use arrow keys within the button group; the clock and speed menu remain keyboard reachable.",
    ],
    limitations: [
      "Does not own a Timer, audio session or player; update position and playing from your player.",
      "Speed choices are fixed to 0.5x, 1x, 1.5x and 2x and appear only when onSpeedChanged is provided.",
    ],
  ),
  "checkout_confirmation_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletCheckoutConfirmation",
    description: "Formats an order amount, animates it and asks for a deliberate slide to pay.",
    useFor: [
      "Collecting a deliberate confirmation before submitting a payment or order.",
      "Pairing a formatted total with slide-to-confirm and failure handling.",
    ],
    notFor: [
      "Processing payments or validating totals; use it as presentation over your own order logic.",
      "Confirming an easily undone action; a simple button is lighter.",
    ],
    notes: [
      CatalogReferenceSection(
        "Amount and confirmation",
        "Pass amount in your chosen units and formatter to produce the displayed string; the demo passes minor currency units and formats cents as dollars. The counter rolls when amount changes, and the slide resets through its internal resetKey of (orderId, amount). label customizes the slide instruction. onConfirm receives the exact displayed amount and may return a Future; onCompleted and onError report the outcome.",
      ),
      CatalogReferenceSection(
        "Order identity",
        "Change orderId or amount to reset the slide for a new order. Changing them while onConfirm is running resets the visual control but cannot cancel caller work, and the slide stays locked until the Future settles. Keep the formatted amount consistent with what your server will charge; this block never charges a payment method.",
      ),
    ],
    usage: "DropletCheckoutConfirmation(amount: 1250, formatter: (n) => n.toString(), onConfirm: (amount) async => deploy())",
    properties: [
      CatalogReferenceProperty(
        "amount / formatter / onConfirm",
        "num / String Function(num) / Future<void> Function(num)?",
        "Displayed amount, required formatter and optional async confirmation receiving the amount.",
      ),
      CatalogReferenceProperty(
        "orderId / label",
        "Object? / String",
        "Order identity for slide resets and the instruction label (defaults to Slide to pay).",
      ),
      CatalogReferenceProperty(
        "onCompleted / onError",
        "Callbacks",
        "Observe confirmation success or failure with the original error and stack trace.",
      ),
    ],
    accessibility: [
      "Retain the slide's keyboard and semantics activation so people who cannot drag can still confirm deliberately.",
      "Show the formatted amount and result in text, not colour alone; keep retry and error messages readable.",
    ],
    limitations: [
      "Presentation only: it never charges a payment method or validates the amount server-side.",
      "Changing orderId or amount resets the slide but cannot cancel an in-flight onConfirm; guard duplicate submissions in your own controller if needed.",
    ],
  ),
  "gallery_carousel_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletGalleryCarousel",
    description: "Browses lazy slides with an animated caption, pager and optional autoplay.",
    useFor: [
      "Browsing image or content slides with app-supplied captions.",
      "A small gallery where one block owns page controls and caption swaps.",
    ],
    notFor: [
      "Automatically advancing mandatory steps or forms.",
      "Full-screen media browsing with custom controls; compose DropletCarousel directly.",
    ],
    notes: [
      CatalogReferenceSection(
        "Lazy slides and captions",
        "The block uses DropletCarousel.builder internally, so only pages near the viewport are built through itemBuilder. Its internal DropletCarouselController drives prev/next buttons that wrap around the item count, a slide counter shows position, and the current caption from captionBuilder is wrapped in DropletAnimatedSwap so it changes with the same index. height defaults to 144 and onPageChanged reports the active index.",
      ),
      CatalogReferenceSection(
        "Autoplay and motion",
        "Autoplay starts off. The Play/Pause button appears only with more than one slide and when system animations are enabled. DropletCarousel pauses autoplay while the user touches or scrolls, while focus is inside, when the route is not current, when TickerMode is off, when the app is not resumed and for reduced motion; each interruption restarts a full interval. For external controls, use DropletCarousel.builder with your own DropletCarouselController.",
      ),
    ],
    usage: "DropletGalleryCarousel(itemCount: 3, itemBuilder: (_, i) => Text(\"\$i\"), captionBuilder: (_, i) => Text(\"Slide \$i\"))",
    properties: [
      CatalogReferenceProperty(
        "itemCount / itemBuilder / captionBuilder",
        "int / IndexedWidgetBuilder / IndexedWidgetBuilder",
        "Required positive count and builders for slide pages and their captions.",
      ),
      CatalogReferenceProperty(
        "height / onPageChanged",
        "double / ValueChanged<int>?",
        "Slide height (defaults to 144) and selection callback.",
      ),
    ],
    accessibility: [
      "Use Previous and Next with their semantic labels; captions should identify the slide without relying on animation.",
      "Autoplay starts off and stops for reduced motion, focus, scrolling, inactive routes and muted tickers; keep captions readable without motion.",
    ],
    limitations: [
      "Controls and autoplay are built into the block; use DropletCarousel.builder with a DropletCarouselController for custom controls or layout.",
      "Both builders must return content for every index, and itemCount must be greater than zero.",
    ],
  ),
  "carousel_basic_demo": CatalogReferenceContent(
    upstreamSlug: "carousel",
    apiName:
        "DropletCarousel / DropletCarouselControls / DropletCarouselPlayPause",
    description: "A paged row or column of slides with peeking neighbours, optional autoplay and composable glass controls.",
    useFor: [
      "A short set of peers such as products, photos or case studies where visible neighbours hint at more.",
      "A gallery browsed by drag, flick, trackpad swipe or explicit previous and next controls.",
      "Highlights that rotate themselves with visible play/pause and pause rules.",
    ],
    notFor: [
      "Mandatory steps or forms; a carousel has no required finish line.",
      "Long lists where users must see every item; show a grid or list instead.",
    ],
    notes: [
      CatalogReferenceSection(
        "Composition and dependencies",
        "DropletCarousel.builder is the public paged control. Compose DropletCarouselPrevious, DropletCarouselNext, DropletCarouselPlayPause, DropletCarouselIndicators or the ready-made DropletCarouselControls inside its subtree; each control connects to the nearest carousel or accepts a controller and itemCount to work anywhere. The Gallery's two reference slideshows are source-authored compositions built on these public controls with flat-colour artwork, while the editable carousel recipe installs the control, its dependencies and shaders.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add carousel",
        codeTitle: "Editable source",
      ),
      CatalogReferenceSection(
        "State and autoplay",
        "The carousel is controlled through an optional caller-owned DropletCarouselController and reports page changes with onPageChanged. Without a controller it owns and disposes one. autoplay defaults to false and autoplayInterval defaults to 4 seconds; the block recipe starts with autoplay off. Autoplay suspends while the user touches or scrolls, while focus is inside, when the route is not current, when TickerMode is off, while the app is not resumed and for reduced motion, then restarts from a fresh interval. loop defaults to true.",
      ),
      CatalogReferenceSection(
        "Customization and motion",
        "The axis is scrollDirection: Axis.horizontal is the default and Axis.vertical stacks pages along the vertical axis. scrollBehavior overrides paging gestures while mouse dragging remains enabled by default. Programmatic transitions use DropletCarouselGlide: the source critically damped trajectory (omega 5), with a 2300 ms settling window. Reduced motion or disabled theme motion jumps immediately. Controls accept size, variant, style and semanticLabel so you can match your own toolbar tokens.",
        code: "DropletCarousel.builder(\n  itemCount: 3,\n  autoplay: true,\n  autoplayInterval: const Duration(seconds: 3),\n  itemBuilder: (context, index) => Center(child: Text('Slide \$index')),\n)",
      ),
      CatalogReferenceSection(
        "Progressive edge fade",
        "Set fade to DropletCarouselFade.standard to fade the ends and layer progressively stronger blur at desktop widths. Its extent, blur and layer count can be configured. At widths below 640 logical pixels it retains the opacity fade and omits the blur bands. This is independent from edge refraction configured through bend.",
        code: "DropletCarousel.builder(\n  itemCount: 3,\n  fade: DropletCarouselFade.standard,\n  itemBuilder: (context, index) => Center(child: Text('Slide \$index')),\n)",
      ),
      CatalogReferenceSection(
        "Custom slide layout",
        "The Gallery reference slides size from the available width, keep neighbours visible with a viewport fraction, scale and dim off-centre pages, and let the current indicator fill over the autoplay interval. Reproduce or replace that layout by editing the installed demo source in the Code tab; the package owns paging, focus, timers and semantics, while your app owns slide artwork, captions and routing.",
      ),
    ],
    usage: "DropletCarousel.builder(\n  itemCount: 3,\n  itemBuilder: (context, index) => Center(child: Text('Slide \$index')),\n)",
    properties: [
      CatalogReferenceProperty(
        "itemCount / itemBuilder",
        "int / IndexedWidgetBuilder",
        "Required page count and lazy page builder; only pages near the viewport are built.",
      ),
      CatalogReferenceProperty(
        "controller / onPageChanged",
        "DropletCarouselController? / ValueChanged<int>?",
        "Optional caller-owned controller (never disposed by the carousel) and page change callback.",
      ),
      CatalogReferenceProperty(
        "scrollDirection / scrollBehavior",
        "Axis / ScrollBehavior?",
        "Horizontal (default) or vertical paging and an optional gesture/scroll behavior override.",
      ),
      CatalogReferenceProperty(
        "autoplay / autoplayInterval",
        "bool / Duration",
        "Autoplay disabled by default (false) with a 4 second default interval.",
      ),
      CatalogReferenceProperty(
        "duration / curve / loop",
        "Duration / Curve / bool",
        "Programmatic settling window (2300 ms), source-derived DropletCarouselGlide.curve and wrap-around (true).",
      ),
      CatalogReferenceProperty(
        "showPrevious / showIndicators / showNext / showPlayPause",
        "bool",
        "Slots shown by DropletCarouselControls; all default to true.",
      ),
      CatalogReferenceProperty(
        "playing / onPlayPause / semanticLabel",
        "bool? / VoidCallback? / String?",
        "Play state, toggle callback and accessible label for the composed play/pause control.",
      ),
      CatalogReferenceProperty(
        "alignment / spacing",
        "WrapAlignment / double",
        "Controls row alignment and gap between buttons and indicators.",
      ),
    ],
    accessibility: [
      "Give the carousel a meaningful label and keep Previous, Next and Play/Pause semantic labels specific to the content.",
      "Keyboard users can step through slides; do not rely on drag alone. Captions and slide meaning stay visible without motion.",
      "Autoplay starts off in the block demo and pauses for reduced motion, focus, scrolling, inactive routes and muted tickers.",
    ],
    limitations: [
      "Endpoint refraction and some source glide springs are approximated; the current fidelity record tracks those gaps.",
      "The Gallery reference slides use flat-colour demo artwork rather than shipping product images.",
    ],
  ),
  "tab_bar_basic_demo": CatalogReferenceContent(
    upstreamSlug: "tab-bar",
    apiName: "DropletActionTarget / DropletAnimatedLens<T>",
    description: "A floating glass bar for an app's main sections with a selection lens that follows taps, drags and arrow keys.",
    useFor: [
      "Two to five top-level app sections such as Home, Library, Saved and Profile.",
      "Mobile or compact desktop shells that need persistent primary navigation over content.",
    ],
    notFor: [
      "Switching views within one section; use Tabs or a segmented control.",
      "One-off actions such as Share or New; use Button or Button group.",
    ],
    notes: [
      CatalogReferenceSection(
        "Editable composition and dependencies",
        "DropletFloatingTabBar currently ships as an editable helper composition in tab_bar_support.dart beside the Gallery demos, not as a package export. The source installs that helper together with the public controls it composes, including DropletActionTarget for stable hit regions and semantics and DropletAnimatedLens for the selection highlight. The recipe command is shown in the page header; keep the helper in your app and adapt it there until a public widget is promoted.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add tabs action-target",
        codeTitle: "Install editable source",
      ),
      CatalogReferenceSection(
        "State and customization",
        "The bar is controlled: pass items with a value, label and glyph, the selected value and onChanged, plus a semanticLabel for the group. Each destination stays normal Flutter state owned by your shell, while page content lives outside the bar. Set lens to frosted or liquid to choose the lifted glass treatment, and adjust labels, glyphs and item order by editing the installed helper. Keep the last row of page content scrollable clear of the bar.",
      ),
      CatalogReferenceSection(
        "Animation and gesture behavior",
        "A copied lens follows the selected slot; pressing lifts it, dragging along the bar moves the target, and releasing selects the nearest destination. Dragging past either end stretches the bar with soft limits and springs back. Arrow Left/Right with RTL awareness plus Home/End move focus and selection, while reduced motion, accessible navigation or disabled theme motion snap selection without travel. Tickers stop on settle and no idle animation runs.",
        code: "DropletAnimatedLens<String>.follow(\n  value: period,\n  child: Row(\n    mainAxisSize: MainAxisSize.min,\n    children: [\n      DropletLensTarget<String>(\n        value: 'day',\n        child: DropletActionTarget(\n          selected: period == 'day',\n          onPressed: onPlay,\n          child: const Padding(\n            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),\n            child: Text('Day'),\n          ),\n        ),\n      ),\n      DropletLensTarget<String>(\n        value: 'week',\n        child: DropletActionTarget(\n          selected: period == 'week',\n          onPressed: onPause,\n          child: const Padding(\n            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),\n            child: Text('Week'),\n          ),\n        ),\n      ),\n    ],\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Accessibility",
        "Each tab is one labeled, selectable button inside a labeled group, so assistive technology can move between destinations without simulating drag. Provide a unique short label and a recognizable glyph for each item; do not rely on icon shape alone. The selected state is exposed to semantics and the hit area stays fixed while the lens moves.",
      ),
    ],
    usage: "DropletAnimatedLens<String>.follow(\n  value: period,\n  child: Row(\n    mainAxisSize: MainAxisSize.min,\n    children: [\n      DropletLensTarget<String>(\n        value: 'day',\n        child: DropletActionTarget(\n          selected: period == 'day',\n          onPressed: onPlay,\n          child: const Padding(\n            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),\n            child: Text('Day'),\n          ),\n        ),\n      ),\n    ],\n  ),\n)",
    properties: [
      CatalogReferenceProperty(
        "child / onPressed",
        "Widget / VoidCallback?",
        "Stable hit and semantics region for each destination and its activation callback.",
      ),
      CatalogReferenceProperty(
        "selected",
        "bool?",
        "Marks the active destination for semantics and state-dependent styling.",
      ),
      CatalogReferenceProperty(
        "style",
        "DropletButtonStyle",
        "State-dependent style overrides for the target's visual face.",
      ),
      CatalogReferenceProperty(
        "value",
        "T?",
        "Selected value followed by DropletAnimatedLens.follow; each target must have a unique DropletLensTarget value.",
      ),
      CatalogReferenceProperty(
        "restingColor / material / cornerRadius",
        "Color? / DropletMaterial? / double?",
        "Flat resting highlight, traveling glass material and lens corner radius.",
      ),
      CatalogReferenceProperty(
        "snap / motion",
        "bool / DropletMotion?",
        "Snap selection without spring travel and override the inherited motion policy.",
      ),
    ],
    accessibility: [
      "Expose each destination as a labeled, selectable button inside a labeled group; keep labels short and meaningful.",
      "Support arrow keys, Home and End, and let reduced motion or disabled animations snap selection instead of animating.",
      "Keep page content readable without relying on the lens or colour alone to show the current section.",
    ],
    limitations: [
      "The floating bar is currently editable Gallery helper source rather than a public package widget, so its constructor may change when promoted.",
      "The light floating surface uses a calibrated local frosted profile; exact upstream lens magnification and motion amplitude remain approximated.",
    ],
  ),
  "press_demo": CatalogReferenceContent(
    upstreamSlug: "button",
    apiName: "DropletButton",
    description: "A clear or tinted glass button that swells under the pointer and bends a visible backdrop.",
    useFor: [
      "One immediate action, such as Play, Save or a toolbar command.",
      "A navigation action or a clear button over imagery.",
    ],
    notFor: [
      "An asynchronous action whose result belongs on the button: use DropletActionButton.",
      "Choosing a persistent option: use Tabs or a segmented control.",
      "Every action in a dense form.",
    ],
    notes: [
      CatalogReferenceSection(
        "Material and backdrop",
        "Use clear or frosted glass over a visible DropletScene background so the button bends real pixels; on a flat panel use DropletMaterial.tinted(color) or solid(color). Material also comes from DropletThemeData.material, buttonMaterial or the widget's material override. Set variant to standard, prominent or subtle (or use DropletFilledButton, DropletOutlinedButton, DropletTextButton and DropletIconButton) for built-in emphasis.",
      ),
      CatalogReferenceSection(
        "Size, shape and state",
        "DropletSize.small is 32 px high, medium is 48 px (default) and large is 56 px. Use DropletButton.styleFrom for constant overrides, or construct a DropletButtonStyle with WidgetStateProperty resolvers for state-dependent colour, padding, shape, side and size. minimumSize controls the native hit bounds; the optical body follows them. DropletButton.icon adds an icon and animated label with iconGap (8 by default).",
      ),
      CatalogReferenceSection(
        "Pull and neighboring glass",
        "pull defaults to true: holding the primary pointer lets the glass follow a bounded spring and return on release while the hit region stays fixed; set pull: false to disable it. In a shared DropletScene, compatible capsule buttons in a direct Row or Wrap can share one optical field when their gap is small (about 2 px joins; around 6 px separates). Turn that off with buttonCohesion: false or use DropletButtonGroup for a single toolbar body.",
      ),
    ],
    usage: "DropletButton(\n  onPressed: onPlay,\n  size: DropletSize.large,\n  variant: DropletButtonVariant.prominent,\n  style: DropletButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24)),\n  child: const Text('Play'),\n)",
    properties: [
      CatalogReferenceProperty(
        "size / variant",
        "DropletSize? / DropletButtonVariant?",
        "Size preset (32/48/56 px for small/medium/large) and visual emphasis (standard, prominent or subtle).",
      ),
      CatalogReferenceProperty(
        "onPressed",
        "VoidCallback?",
        "Required action; null disables the button.",
      ),
      CatalogReferenceProperty("child", "Widget", "Required visible content."),
      CatalogReferenceProperty(
        "style / focusNode / autofocus",
        "DropletButtonStyle? / FocusNode? / bool",
        "Style overrides and native focus configuration.",
      ),
      CatalogReferenceProperty(
        "material / motion",
        "DropletMaterial? / DropletMotion?",
        "Optional optical and motion overrides.",
      ),
      CatalogReferenceProperty(
        "pull / shadows",
        "bool / bool",
        "Bounded held-pointer pull and exterior drop shadow; both default true.",
      ),
      CatalogReferenceProperty(
        "onLongPress",
        "VoidCallback?",
        "Optional secondary pointer gesture.",
      ),
      CatalogReferenceProperty(
        "semanticLabel / glassId",
        "String? / Object?",
        "Accessible name and stable optical identity inside a compatible group.",
      ),
      CatalogReferenceProperty(
        "icon / iconGap",
        "Widget / double",
        "Icon and label constructor content with an 8 px default gap.",
      ),
    ],
    accessibility: [
      "Use a readable label or semanticLabel for icon-only controls.",
      "Native focus, Enter and Space activation remain available; do not duplicate the foreground in semantics.",
      "Respect reduced motion and check contrast over both light and dark backdrops.",
    ],
    limitations: [
      "Navigation and links are caller-owned: wire Navigator in onPressed; there is no React asChild prop.",
      "Pull follows a held pointer only; keyboard activation does not drag the glass.",
    ],
  ),
  "action_demo": CatalogReferenceContent(
    upstreamSlug: "action-button",
    apiName: "DropletActionButton",
    description: "An asynchronous action whose separate droplet joins the body while work runs and stays merged on success.",
    useFor: [
      "A primary commit, such as deploy, publish or subscribe.",
      "An action whose pending and final result should be visible in the same control.",
    ],
    notFor: [
      "Instant commands or links: use DropletButton.",
      "Reversible choices: use Tabs or a segmented control.",
      "Several competing primary actions on one screen.",
    ],
    notes: [
      CatalogReferenceSection(
        "The flow",
        "Idle: the droplet icon is separate. Press: the neck joins the body. Running: the merged control shows progress until the Future from onPressed settles. Success: the check and result remain; failure restores retry and reports the original error and stack trace. onStarted, onCompleted and onError run exactly once per attempt. Provide a shared DropletActionController when related controls must disable together, and dispose any controller you create.",
      ),
      CatalogReferenceSection(
        "Reset and custom content",
        "Change resetKey to reset the same instance, or use resetAfter for a timed reset; do not remount the button merely to reset it. A changed resetKey during a request discards its result but holds the lock until that Future settles. contentBuilder(context, state, child) can replace labels for a phase; omit it for the built-in progress, success and retry feedback. Style controls native typography and padding while the optical body stays pill-shaped.",
      ),
      CatalogReferenceSection(
        "Page sweep integration",
        "Set sweep to run a synchronized page transition when a DropletPageOpticsHost is above the page. The host performs Gather, Strike, Turn and Wave while the button moves from pending to success; onChange runs on the exact turn frame so you can swap the page there. root targets the outermost host instead of the nearest one, and keepOrigin keeps a center-origin button crisp above the gather field. Without a host the action still runs but no page wave appears.",
        code: "DropletActionButton(\n  onPressed: deploy,\n  sweep: const DropletActionSweep(root: true),\n  onCompleted: showDeployed,\n  child: const Text('Deploy'),\n)",
      ),
    ],
    usage: "DropletActionButton(\n  onPressed: deploy,\n  child: const Text('Deploy'),\n  onCompleted: showDeployed,\n  resetAfter: const Duration(seconds: 3),\n)",
    properties: [
      CatalogReferenceProperty(
        "onPressed",
        "Future<void> Function()?",
        "Required asynchronous work; null disables the action.",
      ),
      CatalogReferenceProperty(
        "child / contentBuilder",
        "Widget / builder",
        "Default content and optional per-phase (context, state, child) builder.",
      ),
      CatalogReferenceProperty(
        "icon",
        "Widget?",
        "Idle droplet content shown beside the label before the body merges.",
      ),
      CatalogReferenceProperty(
        "resetKey / resetAfter",
        "Object? / Duration?",
        "Reset the same instance when the key changes or after a successful completion.",
      ),
      CatalogReferenceProperty(
        "onStarted / onCompleted / onError",
        "Callbacks",
        "Observe work starting, succeeding, or failing with the original error and stack trace.",
      ),
      CatalogReferenceProperty(
        "controller / sweep",
        "DropletActionController? / DropletActionSweep?",
        "External lifecycle/shared locking controller and optional page sweep configuration.",
      ),
      CatalogReferenceProperty(
        "material / motion / source / quality",
        "Optional optical configuration",
        "Material, motion, explicit image source and quality override; clear buttons also sample an enclosing scene.",
      ),
      CatalogReferenceProperty(
        "style / focusNode / autofocus / semanticLabel",
        "Button style and native focus",
        "Native typography/padding styling, focus configuration and accessible name.",
      ),
    ],
    accessibility: [
      "Name the action and keep pending, success and error labels meaningful.",
      "Repeated activation is gated while pending or completed.",
      "Use text or a check as well as colour to communicate success; respect reduced motion.",
    ],
    limitations: [
      "Page sweep requires a surrounding DropletPageOpticsHost; without one the action still runs, but no page wave is drawn.",
      "A changed resetKey or resetAfter during a request cannot cancel caller work; the control unlocks only when the Future settles.",
      "contentBuilder swaps phase content rather than animating an individual label letter by letter.",
    ],
  ),
  "selection_demo": CatalogReferenceContent(
    upstreamSlug: "tabs",
    apiName: "DropletSlidingSegmentedControl<T>",
    description: "A segmented control whose selection travels through its options as a glass lens.",
    useFor: [
      "Two to five short options such as Day, Week and Month.",
      "Switching a view or range in place.",
    ],
    notFor: ["Navigation to another page.", "A long list: use Select."],
    notes: [
      CatalogReferenceSection(
        "Selection lens",
        "The caller owns groupValue and updates it in onValueChanged. The selected pill travels as a glass lens over the measured option bounds, bends labels beneath it and settles flat at rest. Dragging previews another option without committing; releasing selects it. disabledChildren stay unavailable, and the visual pill is about 32 px high inside a 48 px native hit target that grows with large text.",
      ),
      CatalogReferenceSection(
        "Motion and sizing",
        "Use at least two short labels or icons with accessible names. The radio group keeps one keyboard tab stop, arrow-key traversal and RTL-aware geometry. System reduced motion, DropletMotion.none or a disabled theme motion snaps the selection without travel. The lens samples a bounded local snapshot of its options, so it does not capture arbitrary surrounding widgets.",
      ),
      CatalogReferenceSection(
        "Tabs for pages",
        "This control selects a value in place. For full page sections use DropletTabs(length: ..., child: ...) above a DropletTabBar (or .secondary) and DropletTabView; DropletTabController synchronizes the strip and PageView, and DropletTabs.of(context).animateTo(index) changes pages programmatically. Listen to the controller to observe swipes as well as taps.",
      ),
    ],
    usage: "DropletSlidingSegmentedControl<String>(\n  groupValue: period,\n  onValueChanged: onPeriodChanged,\n  children: const {\n    'day': Text('Day'),\n    'week': Text('Week'),\n    'month': Text('Month'),\n  },\n)",
    properties: [
      CatalogReferenceProperty(
        "children / groupValue",
        "Map<T, Widget> / T?",
        "Required ordered mapping of at least two options and the caller-owned selected key.",
      ),
      CatalogReferenceProperty(
        "onValueChanged",
        "ValueChanged<T?>?",
        "Required selection callback; null disables interaction.",
      ),
      CatalogReferenceProperty(
        "disabledChildren",
        "Set<T>",
        "Unavailable choices; defaults to empty.",
      ),
      CatalogReferenceProperty(
        "thumbColor / backgroundColor / padding",
        "Color? / Color? / EdgeInsetsGeometry",
        "Resting selection colour, track colour and track padding (defaults to 4 on every side).",
      ),
      CatalogReferenceProperty(
        "material / motion / semanticLabel",
        "Optional overrides",
        "Lens material, motion configuration and group name.",
      ),
    ],
    accessibility: [
      "Use the native radio traversal pattern and provide names for icon-only options.",
      "Make selection perceivable independently of colour.",
      "Reduced motion should avoid the traveling lens animation.",
    ],
    limitations: [
      "Requires at least two children and a groupValue that is null or one of the keys; disabled values are skipped.",
      "Use DropletTabs, DropletTabBar and DropletTabView for page navigation instead of this in-place control.",
    ],
  ),
  "badge_demo": CatalogReferenceContent(
    upstreamSlug: "badge",
    apiName: "DropletBadge.marquee",
    description:
        "A compact glass badge with one short word moving beneath its lens.",
    useFor: [
      "One short word such as New or Beta.",
      "A small accent on a product, dock item or inline row.",
    ],
    notFor: [
      "Counts or important status that must be read at a glance: use a static DropletBadge.",
      "Several animated badges in one view.",
    ],
    notes: [
      CatalogReferenceSection(
        "Behaviour and motion",
        "The marquee paints a scrolling text strip into a local optical texture and bends it through the glass. Hovering its positioned parent or anchor accelerates the flow; hovered can override that state. With reduced motion, animate: false or zero speed the text stands still and centred; an unavailable renderer shows unwarped text. The default 64 x 22 size fits one short word; width accepts 2–256 and height 2–64, and long strings are visually shortened while the full string is announced once.",
      ),
      CatalogReferenceSection(
        "Tint, colour and backdrop",
        "backgroundColor defaults to blue and textColor to white; dotColor defaults to the text colour and marks the separator between repeats. tint (0..1, default .82) controls how strongly the badge colour covers its underlay: lower values reveal more backdrop. Supply backdrop (a DropletImageSource) or backdropColor for a real or coloured local underlay; the marquee does not capture surrounding widgets. For static counts and statuses use DropletBadge or DropletBadge.count(maxCount: ...).",
      ),
    ],
    usage: "const DropletBadge.marquee(\n  text: 'New',\n  width: 64,\n  height: 22,\n  tint: .82,\n)",
    properties: [
      CatalogReferenceProperty("text", "String", "Required short word."),
      CatalogReferenceProperty(
        "width / height",
        "double",
        "Badge bounds in logical pixels; default 64 x 22, width 2–256, height 2–64.",
      ),
      CatalogReferenceProperty(
        "speed",
        "double",
        "Loops per second at rest; defaults to .4.",
      ),
      CatalogReferenceProperty(
        "tint",
        "double",
        "0–1; defaults to .82 and controls colour coverage over the underlay.",
      ),
      CatalogReferenceProperty(
        "dotColor / backgroundColor / textColor",
        "Color?",
        "Separator, glass colour and text colour; blue, white and white by default.",
      ),
      CatalogReferenceProperty(
        "backdrop / backdropColor",
        "DropletImageSource? / Color?",
        "Optional caller-supplied local underlay; no surrounding capture is performed.",
      ),
      CatalogReferenceProperty(
        "animate / hovered",
        "bool / bool?",
        "Animation enabled by default; optional hover override for acceleration.",
      ),
      CatalogReferenceProperty(
        "child / semanticsLabel",
        "Widget? / String?",
        "Optional anchor for the badge and accessible name override.",
      ),
    ],
    accessibility: [
      "The full string is announced once even when visually shortened.",
      "Reduced motion, animate: false or zero speed leaves the text still and centred.",
      "Use DropletBadge.count or static DropletBadge for important counts and statuses.",
    ],
    limitations: [
      "The marquee does not capture surrounding widgets; supply backdrop or backdropColor for a local underlay.",
      "Use one short word per badge; longer sentences are shortened visually and are better as plain text.",
    ],
  ),
  "slide_demo": CatalogReferenceContent(
    upstreamSlug: "slide-to-confirm",
    apiName: "DropletSlideToConfirm",
    description: "A deliberate horizontal confirmation gesture with a glass thumb, trailing fill and asynchronous result.",
    useFor: [
      "A consequential routine action where stray taps must not confirm, such as paying or unlocking.",
      "Touch-first confirmation when the consequences are already clear.",
    ],
    notFor: [
      "Easily undone or immediate actions: use DropletButton.",
      "A decision that needs an explanation before confirmation: use Dialog.",
    ],
    notes: [
      CatalogReferenceSection(
        "The flow",
        "The idle thumb rests at the start with a small hint nudge and instruction shimmer; both respect reduced motion and can be disabled with hint: false and shimmer: false. Dragging bends the track and label, stretches the thumb with speed and trails a fill behind it; early release springs home. Reaching the confirm threshold locks the slider and runs onConfirm. Pending, success and error states use built-in feedback or contentBuilder, resetAfter returns it home after success, and resetKey resets the same instance.",
      ),
      CatalogReferenceSection(
        "Confirmation policy and controls",
        "By default only a drag that starts on the thumb and is released at or past threshold (.9) confirms. confirmOnReachEnd opts into confirming at the physical end before release; confirmOnFastFlick independently accepts a release with at least half progress and 600 logical px/s forward speed. Tapping or dragging the track alone cannot confirm. Keyboard arrow keys, Home/End and Space/Enter, plus the semantics activation action, remain available; null onConfirm disables the control.",
      ),
      CatalogReferenceSection(
        "Shape, colour and mirror",
        "height defaults to 56 logical px (96 gives the reference XL proportions). fill: false removes the trailing coloured fill so the thumb bends only the bare track and label, while fillColor still colours success. mirror: true reflects the surrounding DropletScene background in the held clear thumb when a compatible frame exists. fillColor, trackColor, surfaceColor, material and motion tune appearance; static Text instructions are painted into the local optical source, while arbitrary instruction widgets fall back to crisp text.",
      ),
    ],
    usage: "DropletSlideToConfirm(\n  onConfirm: stopAlarm,\n  child: const Text('Slide to stop'),\n  onCompleted: showStopped,\n  confirmOnReachEnd: true,\n  resetAfter: const Duration(seconds: 2),\n  height: 56,\n)",
    properties: [
      CatalogReferenceProperty(
        "onConfirm",
        "Future<void> Function()?",
        "Required deliberate action; null disables the control.",
      ),
      CatalogReferenceProperty(
        "child / contentBuilder",
        "Widget / builder",
        "Instruction content and optional per-phase builder.",
      ),
      CatalogReferenceProperty(
        "threshold",
        "double",
        "Release progress required to confirm; defaults to .9.",
      ),
      CatalogReferenceProperty(
        "confirmOnReachEnd / confirmOnFastFlick",
        "bool",
        "Both default to false; opt into endpoint or fast-forward-flick confirmation.",
      ),
      CatalogReferenceProperty(
        "height / fill / mirror",
        "double / bool / bool",
        "Height (default 56), trailing fill (default true) and held-thumb scene reflection (default false).",
      ),
      CatalogReferenceProperty(
        "hint / shimmer / icon",
        "bool / bool / Widget?",
        "Idle nudge, instruction shimmer and custom thumb icon; hint and shimmer default true.",
      ),
      CatalogReferenceProperty(
        "fillColor / trackColor / surfaceColor",
        "Color?",
        "Optional fill, track and optical underlay colours.",
      ),
      CatalogReferenceProperty(
        "resetKey / resetAfter / controller",
        "Object? / Duration? / DropletActionController?",
        "Reset token, timed reset after success and optional shared lifecycle controller.",
      ),
      CatalogReferenceProperty(
        "onStarted / onCompleted / onError",
        "Callbacks",
        "Observe start, success or failure with the original error and stack trace.",
      ),
      CatalogReferenceProperty(
        "material / motion / focusNode / autofocus / semanticLabel",
        "Optional configuration",
        "Optics, motion, native focus and accessible name.",
      ),
    ],
    accessibility: [
      "Provide a clear instruction, keyboard operation and a non-gesture semantics action.",
      "Do not communicate confirmation by colour alone.",
      "Keep vertical page scroll available and respect reduced motion.",
    ],
    limitations: [
      "Endpoint confirmation and fast-flick shortcuts are opt-in; by default confirm only on release at or below threshold or by keyboard/semantics.",
      "Duplicate protection is per mounted instance; coordinate irreversible requests across remounts or shared controllers in your app.",
      "Mirror reflection requires a surrounding scene frame; custom non-Text instructions keep a crisp fallback.",
    ],
  ),
  "card_demo": CatalogReferenceContent(
    upstreamSlug: "card",
    apiName: "DropletCard",
    description: "A stationary frosted or clear glass card for content over a visible backdrop.",
    useFor: [
      "A small content surface over colour, imagery or motion, such as a widget, summary or now-playing card.",
      "One or two cards where what is behind them is part of the design.",
    ],
    notFor: [
      "Long text, forms or whole-page layout boxes.",
      "A flat empty backdrop or a single clickable action.",
    ],
    notes: [
      CatalogReferenceSection(
        "Radial glass and materials",
        "DropletCard defaults to the brightness-aware frosted face. Its shadow scales from the small control profile to the panel profile as the card grows. DropletCard.liquidMaterial(brightness) selects the radial liquid face with a dark-page rim and two exterior shadows. A card does not swell under the pointer. Override material with clear, frosted, hybrid (hybridFor(brightness)), tinted(color) or solid(color). Content padding and sizing are your responsibility; shape defaults to a 28 px rounded rectangle.",
      ),
      CatalogReferenceSection(
        "Static and moving backdrops",
        "Provide source: DropletImageSource for an owned image region, or place the card inside a DropletScene that captures or paints its background. For a moving background, share the scene and call its controller.invalidate() when the pixels change, or use DropletScene.painted; invalidateGeometry handles retained movement without recapturing. renderer selects auto, explicit, backdrop or fallback, and quality overrides the tier for this card. A flat panel with nothing to bend should use tinted or solid glass instead.",
      ),
    ],
    usage: "DropletCard(\n  child: const Padding(\n    padding: EdgeInsets.all(24),\n    child: Text('Now playing'),\n  ),\n)",
    properties: [
      CatalogReferenceProperty(
        "child",
        "Widget",
        "Required foreground content.",
      ),
      CatalogReferenceProperty(
        "shape / margin / clipBehavior",
        "ShapeBorder / EdgeInsetsGeometry? / Clip",
        "Rounded 28 px default shape, outer spacing and clipping (antiAlias by default).",
      ),
      CatalogReferenceProperty(
        "material",
        "DropletMaterial?",
        "Override the brightness-dependent frosted material. Use DropletCard.liquidMaterial(brightness) for radial glass.",
      ),
      CatalogReferenceProperty(
        "source",
        "DropletImageSource?",
        "Explicit background image region; descendants can also sample an enclosing DropletScene.",
      ),
      CatalogReferenceProperty(
        "renderer / quality",
        "DropletRenderMode / DropletQuality?",
        "Renderer selection and quality override.",
      ),
      CatalogReferenceProperty(
        "shadows",
        "bool",
        "Draws the exterior card shadow when true (default); omitted for solid and high-contrast glass.",
      ),
    ],
    accessibility: [
      "Keep foreground text readable in both themes and avoid long passages over busy backdrops.",
      "Use a Semantics label or heading when the card represents one named group.",
      "Pause decorative moving backdrops for reduced motion.",
    ],
    limitations: [
      "No live, adaptive or tintAmount props exist directly on DropletCard; choose material and update your source or scene yourself.",
      "Does not size or pad its child; wrap content in Padding or a bounded parent.",
    ],
  ),
  "slider_demo": CatalogReferenceContent(
    upstreamSlug: "slider",
    apiName: "DropletSlider",
    description: "A single-value slider whose small thumb opens into a clear lens while held.",
    useFor: [
      "Continuous settings such as volume, brightness and opacity.",
      "Stepped values with a known minimum and maximum.",
    ],
    notFor: [
      "Exact numbers best typed into a field.",
      "Deliberate confirmation: use Slide to Confirm.",
      "Two endpoints: use Range Slider.",
    ],
    notes: [
      CatalogReferenceSection(
        "Track and lens",
        "At rest the thumb is a white pill; while held it opens into a clear glass lens that bends the filled and unfilled track and stretches with speed, then returns to the smaller pill on release. The slider fills its parent's width and reserves a height that fits the expanded lens. Use divisions for discrete steps and the optional label for the current value.",
      ),
      CatalogReferenceSection(
        "Controlled values",
        "value and onChanged are required; the caller updates the double on each change and passes null onChanged to disable input. min and max default to 0 and 1, trackHeight defaults to 12 and must stay above 0 and at most 26. onChangeStart and onChangeEnd report gesture boundaries for costly commits, while semanticFormatterCallback supplies accessible units. Native keyboard and RTL direction behavior stay on the real slider.",
      ),
    ],
    usage: "DropletSlider(\n  value: brightness,\n  onChanged: onBrightnessChanged,\n  min: 0,\n  max: 100,\n  divisions: 100,\n  label: '\$brightness%',\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "double / ValueChanged<double>?",
        "Required controlled value and callback; null onChanged disables input.",
      ),
      CatalogReferenceProperty(
        "min / max",
        "double",
        "Range endpoints; default 0 / 1.",
      ),
      CatalogReferenceProperty(
        "divisions / label",
        "int? / String?",
        "Optional step count and current-value label.",
      ),
      CatalogReferenceProperty(
        "onChangeStart / onChangeEnd",
        "ValueChanged<double>?",
        "Gesture lifecycle callbacks for committing or previewing values.",
      ),
      CatalogReferenceProperty(
        "activeColor / inactiveColor / thumbColor",
        "Color?",
        "Track fill, remaining track and resting thumb colours.",
      ),
      CatalogReferenceProperty(
        "trackHeight",
        "double",
        "Track height from above 0 to 26; defaults to 12.",
      ),
      CatalogReferenceProperty(
        "semanticFormatterCallback",
        "String Function(double)?",
        "Formats the announced value with units.",
      ),
      CatalogReferenceProperty(
        "focusNode / autofocus / material / motion",
        "Optional configuration",
        "Native focus, optical material and motion overrides.",
      ),
    ],
    accessibility: [
      "Keep native keyboard and value announcement behavior.",
      "Label the setting in surrounding copy and format meaningful units.",
      "Null onChanged disables input; reduced motion should skip springs.",
    ],
    limitations: [
      "Single value only; use DropletRangeSlider when two endpoints are needed.",
      "trackHeight must be greater than 0 and at most 26; there are no start/end icon props.",
    ],
  ),
  "switch_demo": CatalogReferenceContent(
    upstreamSlug: "switch",
    apiName: "DropletSwitch",
    description: "An on/off setting with an elastic knob that opens into clear glass as it crosses its track.",
    useFor: [
      "A binary setting applied immediately.",
      "Notification or preference toggles.",
    ],
    notFor: [
      "A choice saved later with a form: use Checkbox.",
      "More than two options: use Tabs or a segmented control.",
    ],
    notes: [
      CatalogReferenceSection(
        "Interaction",
        "Tap, press Space or Enter, or drag the knob horizontally to flip the switch. The knob is small and white at rest, swells into a clear lens while crossing the track and springs to rest as travel speed changes. trackHeight sets the size: 22, 28 (default) or 36 logical px match the reference sizes; travel and knob geometry scale with it.",
      ),
      CatalogReferenceSection(
        "Controlled state",
        "value and onChanged are required; the caller owns the bool and applies the new state, and null onChanged makes the setting unavailable. Dragging only previews until the gesture settles, so the widget never mutates state internally. activeColor and inactiveTrackColor tune the track, semanticLabel names the setting, and focusNode/autofocus/material/motion configure focus and feel.",
      ),
    ],
    usage: "DropletSwitch(\n  value: notifications,\n  onChanged: onNotificationsChanged,\n  semanticLabel: 'Notifications',\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "bool / ValueChanged<bool>?",
        "Required controlled state and callback; null disables the switch.",
      ),
      CatalogReferenceProperty(
        "activeColor / inactiveTrackColor",
        "Color?",
        "Track colours for on and off states.",
      ),
      CatalogReferenceProperty(
        "trackHeight",
        "double",
        "Track height (22, 28 default or 36 reference sizes); must be above 0 and at most 36.",
      ),
      CatalogReferenceProperty(
        "focusNode / autofocus",
        "FocusNode? / bool",
        "Optional native focus configuration.",
      ),
      CatalogReferenceProperty(
        "semanticLabel / material / motion",
        "String? / DropletMaterial? / DropletMotion?",
        "Accessible name and optional optics or motion overrides.",
      ),
    ],
    accessibility: [
      "Name the setting; the current on/off state must be announced.",
      "Preserve keyboard activation and direction-aware dragging.",
      "Reduced motion should move directly between states.",
    ],
    limitations: [
      "Controlled only: the caller owns the value; there is no uncontrolled checked prop.",
      "trackHeight is limited to 36 or less, keeping a 48 px touch target around the track.",
    ],
  ),
  "checkbox_demo": CatalogReferenceContent(
    upstreamSlug: "checkbox",
    apiName: "DropletCheckbox",
    description: "A checked or mixed mark beneath a cap of clear glass.",
    useFor: [
      "Independent choices or a set of items in a form.",
      "Agreement to be saved or submitted later.",
    ],
    notFor: [
      "An immediate binary setting: use Switch.",
      "One choice from several: use Tabs or a radio control.",
    ],
    notes: [
      CatalogReferenceSection(
        "The cap",
        "A clear optical cap is present at rest, not only while pressed. The mark draws beneath the cap and the checked colour belongs to the box. boxSize accepts 18, 22 (default) or 28 logical px while keeping a 48 px padded touch target; swell (default 1.18) controls how much the resting cap grows on press.",
      ),
      CatalogReferenceSection(
        "State, shape and colour",
        "value and onChanged are required; null onChanged disables the control. tristate: true permits null as the mixed value, while tristate: false requires a non-null bool. shape and side customise square or circular appearance; activeColor, checkColor and fillColor set states, and isError shows the error emphasis. Pair with Form for submission and validation.",
      ),
    ],
    usage: "DropletCheckbox(\n  value: agreed,\n  onChanged: onAgreementChanged,\n  semanticLabel: 'Accept terms',\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "bool? / ValueChanged<bool?>?",
        "Required state and callback; null onChanged disables input and null value requires tristate.",
      ),
      CatalogReferenceProperty(
        "tristate",
        "bool",
        "Defaults to false; when true, null represents the mixed state.",
      ),
      CatalogReferenceProperty(
        "shape / side",
        "OutlinedBorder / BorderSide?",
        "Box outline (rounded square by default) and optional border.",
      ),
      CatalogReferenceProperty(
        "activeColor / checkColor / fillColor",
        "Color? / Color? / WidgetStateProperty<Color?>?",
        "Checked box, mark and state-dependent fill colours.",
      ),
      CatalogReferenceProperty(
        "boxSize / swell",
        "double",
        "Box size 1–28 px (default 22) and press growth multiplier (default 1.18).",
      ),
      CatalogReferenceProperty(
        "isError / semanticLabel",
        "bool / String?",
        "Error state indicator and accessible name.",
      ),
      CatalogReferenceProperty(
        "focusNode / autofocus / material / motion",
        "Optional configuration",
        "Native focus, optical material and motion overrides.",
      ),
    ],
    accessibility: [
      "Give each independent item its own name.",
      "Expose mixed state to accessibility when using tristate.",
      "Keep the hit target large enough; the control reserves a 48 px target around the smaller visual box.",
    ],
    limitations: [
      "Box size is at most 28 px; the padded touch target remains 48 px.",
      "HTML colour attributes and form submission do not transfer directly; use Flutter Form state.",
    ],
  ),
  "select_demo": CatalogReferenceContent(
    upstreamSlug: "select",
    apiName: "DropletDropdownMenu<T>",
    description: "A typed dropdown field whose standard select-only menu can stretch out of its trigger as glass.",
    useFor: [
      "A short list of values kept out of the way until requested.",
      "A form choice or selected delivery method.",
    ],
    notFor: [
      "Two to five visible options: use Tabs or a segmented control.",
      "A binary setting or a list of action commands: use Switch or Dropdown Menu.",
    ],
    notes: [
      CatalogReferenceSection(
        "Opening and backdrop",
        "DropletDropdownMenu is a native editable/select-only field built on EditableText, Focus and RawMenuAnchor. In the standard selectOnly flow with a stadium shape, no built-in filter, custom callbacks, menuStyle, helperText or errorText, a suitable captured overlay lets the list stretch out on an optical neck, settle into frosted glass and reverse on close. Editable fields, custom filtering/search, styled menus, helper/error text or non-uniform shapes keep the native panel. Clear glass needs a visible scene or explicit source behind the field and menu.",
      ),
      CatalogReferenceSection(
        "Typed selection and search",
        "Supply DropletDropdownMenuEntry<T> values with a string label, optional labelWidget, leadingIcon, trailingIcon, enabled flag and style. Set selectOnly: true for a non-editable choice; enableFilter is false by default while enableSearch is true, and filterCallback/searchCallback replace the built-in matching. closeBehavior controls whether selecting closes the menu, the field or nothing. initialSelection is an initial value, not a controlled value; use controller and onSelected to track changes.",
      ),
      CatalogReferenceSection(
        "Long lists and alternatives",
        "Set width, menuHeight, label, hintText, helperText and errorText to keep a longer list bounded and understandable. Use this control for form fields, DropletPopupMenuButton for action menus and DropletMenuAnchor when you need submenus, checkable items or shortcuts. There is no group-header prop; order entries yourself or move structured choices to MenuAnchor.",
      ),
    ],
    usage: "DropletDropdownMenu<String>(\n  selectOnly: true,\n  label: const Text('Delivery'),\n  hintText: 'Choose a speed',\n  initialSelection: 'standard',\n  onSelected: onDeliverySelected,\n  dropdownMenuEntries: const [\n    DropletDropdownMenuEntry(value: 'standard', label: 'Standard'),\n    DropletDropdownMenuEntry(value: 'express', label: 'Express'),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "dropdownMenuEntries",
        "List<DropletDropdownMenuEntry<T>>",
        "Required typed entries, including disabled entries and optional icons.",
      ),
      CatalogReferenceProperty(
        "initialSelection / onSelected",
        "T? / ValueChanged<T?>?",
        "Initial displayed choice and selection callback.",
      ),
      CatalogReferenceProperty(
        "selectOnly / enabled",
        "bool / bool",
        "selectOnly defaults to false; enabled defaults to true.",
      ),
      CatalogReferenceProperty(
        "enableFilter / enableSearch / closeBehavior",
        "bool / bool / DropletDropdownMenuCloseBehavior",
        "Built-in matching and dismiss policy; filter is off, search is on, closeBehavior defaults to all.",
      ),
      CatalogReferenceProperty(
        "label / hintText / helperText / errorText",
        "Widget? / String? / String? / String?",
        "Field label, placeholder and supporting text.",
      ),
      CatalogReferenceProperty(
        "filterCallback / searchCallback",
        "Callbacks",
        "Replace built-in entry filtering or search index matching.",
      ),
      CatalogReferenceProperty(
        "width / menuHeight / expandedInsets",
        "double? / double? / EdgeInsetsGeometry?",
        "Optional bounded field and menu layout.",
      ),
      CatalogReferenceProperty(
        "controller / focusNode / menuController",
        "Optional controllers",
        "Text editing, focus and menu opening access.",
      ),
      CatalogReferenceProperty(
        "shape / menuStyle / material / source",
        "Optical and layout configuration",
        "Field outline, menu style, optical material and explicit image source.",
      ),
    ],
    accessibility: [
      "Name the field and allow native keyboard selection and dismissal.",
      "Disabled entries must be skipped and focus restored when appropriate.",
      "Keep the selection typed and expose it through native semantics.",
    ],
    limitations: [
      "Optical neck and stretch are used for the standard select-only flow; editable fields, custom callbacks/styles, helper/error text and non-uniform shapes intentionally keep the native panel.",
      "initialSelection is not a controlled value; read changes through onSelected or a controller.",
      "There is no built-in group-header prop; use ordered entries or DropletMenuAnchor for grouped structures.",
    ],
  ),
  "group_demo": CatalogReferenceContent(
    upstreamSlug: "button-group",
    apiName: "DropletButtonGroup",
    description:
        "A toolbar of related actions sharing one glass body and separators.",
    useFor: [
      "Two to five commands on the same object.",
      "A split action, transport controls or vertical map controls.",
    ],
    notFor: [
      "Persistent mutually exclusive options: use Tabs or a segmented control.",
      "Unrelated commands or one action.",
    ],
    notes: [
      CatalogReferenceSection(
        "Together and apart",
        "The group is the glass; its DropletButtonGroupItem children are transparent native actions inside it. Add separators for a split action and DropletButtonGroupText for passive labels such as units or counts; labels and separators add no focus stop. Nested groups each keep their own glass body and lay out with spacing instead of merging SDFs. A leaf group needs a surrounding DropletScene or explicit source to refract the backdrop, otherwise it keeps the single-body fallback.",
      ),
      CatalogReferenceSection(
        "Reveal and toolbar behavior",
        "Give an icon item reveal: 'Undo' and its word appears beside the icon on hover, focus or touch while the body expands; semanticLabel defaults to reveal and label is used for the accessible name. Enabled actions share one roving tab stop with arrows, Home/End and loop (default true); direction switches between horizontal and vertical, padding defaults to 4 and spacing to 8. Disabled items are skipped in Flutter traversal because disabled controls cannot request focus.",
      ),
      CatalogReferenceSection(
        "With a menu",
        "Use DropletPopupMenuButton.groupBuilder on one group so the shared body morphs into its overflow menu. The builder receives the group material and a callback for your native More item; it owns that item's label and tooltip. Only the over/round-pill configuration uses optical group transfer; other placements keep the native route.",
      ),
    ],
    usage: "DropletButtonGroup(\n  semanticLabel: 'Transport',\n  children: [\n    const DropletButtonGroupText('Audio'),\n    DropletButtonGroupItem(\n      onPressed: onPlay,\n      semanticLabel: 'Play',\n      child: const Text('▶'),\n    ),\n    const DropletButtonGroupSeparator(),\n    DropletButtonGroupItem(\n      onPressed: onPause,\n      semanticLabel: 'Pause',\n      child: const Text('Ⅱ'),\n    ),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "children / direction",
        "List<Widget> / Axis",
        "Actionable items, passive DropletButtonGroupText labels, separators and nested groups; horizontal by default.",
      ),
      CatalogReferenceProperty(
        "enabled / loop",
        "bool",
        "Group activation and roving-arrow wrap; both default true.",
      ),
      CatalogReferenceProperty(
        "padding / spacing",
        "EdgeInsetsGeometry / double",
        "Outer padding defaults to 4 on each side; spacing between nested groups defaults to 8.",
      ),
      CatalogReferenceProperty(
        "semanticLabel / material / motion / source",
        "Optional overrides",
        "Toolbar name, shared body optics, motion and explicit background source.",
      ),
      CatalogReferenceProperty(
        "DropletButtonGroupItem.onPressed / child",
        "VoidCallback? / Widget",
        "Individual action and content; null disables the item.",
      ),
      CatalogReferenceProperty(
        "DropletButtonGroupItem.reveal / semanticLabel / style",
        "String? / String? / DropletButtonStyle?",
        "Optional revealed word, accessible name and item style override.",
      ),
    ],
    accessibility: [
      "Name the toolbar and every icon-only action.",
      "Native group traversal uses arrow keys and orientation; preserve disabled behavior and passive labels.",
      "Do not place independent glass buttons inside a shared body merely for decoration.",
    ],
    limitations: [
      "Nested groups lay out separate bodies; they do not merge their SDFs.",
      "A leaf group's shared optical body needs a shared scene or explicit source; without one it keeps the fallback lens.",
      "Disabled Flutter controls are skipped by roving focus rather than remaining reachable with arrow keys.",
    ],
  ),
  "dropdown_demo": CatalogReferenceContent(
    upstreamSlug: "dropdown-menu",
    apiName: "DropletPopupMenuButton<T>",
    description: "A typed menu of commands opened from a trigger or a shared button group.",
    useFor: [
      "A few commands on one object: Rename, Duplicate or Delete.",
      "Overflow at the end of a toolbar.",
    ],
    notFor: [
      "Picking a value that remains selected: use Select.",
      "A handful of commands that can remain visible: use Button Group.",
      "Structured submenus: use Menu.",
    ],
    notes: [
      CatalogReferenceSection(
        "Opening, placement and backdrop",
        "position chooses over or under; alignment can align matching points on trigger and panel (center for over; horizontal center and below for under) and offset applies afterwards. preferredSide flips above or below when the viewport has no room, matchWidth gives the panel the trigger's width and opening picks morph, grow or stretch. With no opening override, under uses stretch and over uses morph. A source image or a surrounding DropletScene covering both trigger and overlay supplies refraction; the native route still owns placement, focus and dismissal.",
      ),
      CatalogReferenceSection(
        "Items and toolbar overflow",
        "itemBuilder returns DropletPopupMenuItem<T>, DropletCheckedPopupMenuItem<T> or DropletPopupMenuDivider entries. onSelected receives the typed value, onCanceled and onOpened report route lifecycle, and initialValue highlights the starting item. For an overflow menu inside DropletButtonGroup, use groupBuilder to build the complete horizontal leaf group with the supplied material and callback; only the over/round-pill configuration uses optical group transfer, while other configurations keep the ordinary native route. The builder owns the More item's label and tooltip.",
      ),
    ],
    usage: "DropletPopupMenuButton<String>(\n  tooltip: 'Options',\n  opening: DropletPopupOpening.morph,\n  preferredSide: DropletPopupSide.bottom,\n  onSelected: onAction,\n  itemBuilder: (context) => const [\n    DropletPopupMenuItem(value: 'rename', child: Text('Rename')),\n    DropletPopupMenuItem(value: 'duplicate', child: Text('Duplicate')),\n  ],\n  child: const Text('Options'),\n)",
    properties: [
      CatalogReferenceProperty(
        "itemBuilder / initialValue",
        "List<DropletPopupMenuEntry<T>> Function(BuildContext) / T?",
        "Required typed entry builder and optional highlighted value.",
      ),
      CatalogReferenceProperty(
        "onSelected / onCanceled / onOpened",
        "Callbacks",
        "Typed selection and route lifecycle callbacks.",
      ),
      CatalogReferenceProperty(
        "child / icon / tooltip",
        "Widget? / Widget? / String?",
        "Trigger child or icon plus optional accessible hint; supply one of child or icon.",
      ),
      CatalogReferenceProperty(
        "enabled / useRootNavigator",
        "bool",
        "Both default true / false respectively; root navigator chooses which overlay hosts the route.",
      ),
      CatalogReferenceProperty(
        "position / alignment / offset / constraints",
        "DropletPopupMenuPosition? / AlignmentGeometry? / Offset / BoxConstraints?",
        "Native route placement, point alignment, offset and panel limits.",
      ),
      CatalogReferenceProperty(
        "opening / preferredSide / matchWidth",
        "DropletPopupOpening? / DropletPopupSide? / bool",
        "Optical opening outline, preferred edge with viewport flip, and trigger-width matching.",
      ),
      CatalogReferenceProperty(
        "material / triggerShape / shape / style / source",
        "Optical and trigger configuration",
        "Menu material, trigger and panel outlines, native button style and explicit image source.",
      ),
      CatalogReferenceProperty(
        "groupBuilder",
        "Widget Function(BuildContext, VoidCallback?, DropletMaterial)?",
        "Build a complete horizontal leaf toolbar whose More item opens this menu.",
      ),
    ],
    accessibility: [
      "Use a name for an icon-only trigger.",
      "Keep native focus, keyboard selection and cancellation.",
      "Use descriptive command labels; mark unavailable actions disabled.",
    ],
    limitations: [
      "Selection, focus and placement stay on the native popup route; optical unfold needs a surrounding scene or source covering the overlay.",
      "For structured groups, checkable items, shortcuts or submenus use DropletMenuAnchor.",
      "React-style over/from string props are not exposed; use position, alignment, opening and preferredSide.",
    ],
  ),
  "popover_demo": CatalogReferenceContent(
    upstreamSlug: "popover",
    apiName: "DropletPopover",
    description:
        "A small contextual surface that unfolds from its own control.",
    useFor: [
      "Reminder time, a colour choice or a short contextual field.",
      "Content that belongs to a control and stays on the same screen.",
    ],
    notFor: [
      "A list of plain commands or a form selection.",
      "A modal task requiring a full-page pause: use Dialog.",
      "A hover-only tooltip.",
    ],
    notes: [
      CatalogReferenceSection(
        "Opening and placement",
        "builder receives a MenuController and opens or closes the panel; content holds any bounded widgets. opening selects morph (default), grow or stretch, preferredSide flips above or below when space runs out, alignmentOffset nudges placement and matchWidth matches the trigger width. constraints defaults to maxWidth 320 and padding to 16; give scrollable content a bounded height. Outside tap and Escape dismissal stay native; the panel is non-modal, so use DropletDialog when focus must be trapped or the keyboard must resize the task.",
      ),
      CatalogReferenceSection(
        "Backdrop and motion",
        "With a surrounding DropletScene whose capture covers the panel, or an explicit source mapped to the selected overlay, one cohesive optical body unfolds from the trigger and returns on close. Unsupported materials, transforms, source bounds or reduced motion keep the native anchored panel. The foreground is never captured as glass. Reserve room in the scene for the overlay and keep a trigger label meaningful after its content opens.",
      ),
    ],
    usage: "DropletPopover(\n  builder: (context, controller, child) => DropletButton(\n    onPressed: controller.open,\n    child: const Text('Remind me'),\n  ),\n  content: const Text('Tomorrow morning'),\n)",
    properties: [
      CatalogReferenceProperty(
        "builder / content",
        "Menu builder / Widget",
        "Required trigger builder receiving a MenuController and required panel content.",
      ),
      CatalogReferenceProperty(
        "child / controller / childFocusNode",
        "Widget? / MenuController? / FocusNode?",
        "Optional static trigger, external menu control and focus node.",
      ),
      CatalogReferenceProperty(
        "constraints / padding",
        "BoxConstraints / EdgeInsetsGeometry",
        "Panel size limits (maxWidth 320 by default) and inner padding (16 by default).",
      ),
      CatalogReferenceProperty(
        "alignmentOffset / opening / preferredSide / matchWidth",
        "Placement configuration",
        "Offset, optical opening family (morph default), preferred edge and trigger-width matching.",
      ),
      CatalogReferenceProperty(
        "onOpen / onClose / consumeOutsideTap / useRootOverlay",
        "Lifecycle and dismissal",
        "Open/close callbacks and native dismissal/overlay flags.",
      ),
      CatalogReferenceProperty(
        "material / source / semanticLabel",
        "Optional optical overrides",
        "Optical material, explicit backdrop image and accessible panel name.",
      ),
    ],
    accessibility: [
      "Name the trigger and provide a meaningful panel heading if needed.",
      "Provide a reachable way to close and preserve native outside-tap and keyboard dismissal.",
      "Do not treat a decorative overlay as the interactive content.",
    ],
    limitations: [
      "Non-modal only; use DropletDialog for modal focus trapping and keyboard-aware full-route layouts.",
      "Optical unfold needs a surrounding scene or explicit source covering the native panel; otherwise the native anchored panel remains.",
      "Requires a Navigator/Overlay host; content should be bounded or scrollable.",
    ],
  ),
  "menu_demo": CatalogReferenceContent(
    upstreamSlug: "menu",
    apiName: "DropletMenuAnchor",
    description: "A structured anchored menu for grouped commands, options and nested submenus.",
    useFor: [
      "A menu with checkable options, shortcuts or submenus.",
      "A menu that needs contextual placement near a control.",
    ],
    notFor: [
      "A few plain commands: use Dropdown Menu.",
      "A chosen form value: use Select.",
      "A contextual note or field: use Popover.",
    ],
    notes: [
      CatalogReferenceSection(
        "Growing surface and placement",
        "opening chooses how the optical panel grows: grow (default), morph or stretch; preferredSide flips above or below when space runs out, matchWidth matches the trigger and alignmentOffset nudges the panel. style (DropletMenuStyle) handles native directional alignment, panelAlignment, constraints, background, padding, shape and elevation; shape defaults to a 24 px rounded rectangle and padding to 6. menuChildren must support intrinsic width measurement, and a surrounding scene or explicit source must cover the trigger and overlay for refraction.",
      ),
      CatalogReferenceSection(
        "Options, groups and submenus",
        "Use DropletMenuItemButton for rows, with leadingIcon, trailingIcon, shortcut, checked, inMutuallyExclusiveGroup, closeOnActivate and style options; use DropletSubmenuButton(menuChildren: ...) for nested menus. RawMenuAnchor owns focus, typeahead, arrow traversal, Escape dismissal and focus return; callbacks such as onOpen/onClose observe the route while your app updates selection values.",
      ),
      CatalogReferenceSection(
        "From a toolbar group",
        "A menu may originate from a leaf group; the source must cover the actual nested panel. For a plain action menu with no submenus or checkable rows, DropletPopupMenuButton is lighter; use DropletPopover for arbitrary non-menu content.",
      ),
    ],
    usage: "DropletMenuAnchor(\n  preferredSide: DropletPopupSide.bottom,\n  opening: DropletPopupOpening.grow,\n  builder: (context, controller, child) => DropletButton(\n    onPressed: controller.open,\n    child: const Text('More'),\n  ),\n  menuChildren: [\n    DropletMenuItemButton(onPressed: onRename, child: const Text('Rename')),\n    DropletSubmenuButton(\n      menuChildren: [\n        DropletMenuItemButton(onPressed: onMove, child: const Text('Archive')),\n      ],\n      child: const Text('Move to'),\n    ),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "menuChildren",
        "List<Widget>",
        "Required native menu entries, typically DropletMenuItemButton and DropletSubmenuButton widgets.",
      ),
      CatalogReferenceProperty(
        "builder / child",
        "Menu builder / Widget?",
        "Trigger builder with MenuController, or an optional static child trigger.",
      ),
      CatalogReferenceProperty(
        "controller / childFocusNode",
        "MenuController? / FocusNode?",
        "Optional native opening and focus ownership.",
      ),
      CatalogReferenceProperty(
        "style / alignmentOffset",
        "DropletMenuStyle? / Offset",
        "Native alignment, constraints and styling plus a panel offset.",
      ),
      CatalogReferenceProperty(
        "onOpen / onClose / semanticLabel",
        "VoidCallback? / VoidCallback? / String?",
        "Lifecycle callbacks and accessible group name.",
      ),
      CatalogReferenceProperty(
        "opening / preferredSide / matchWidth",
        "DropletPopupOpening / DropletPopupSide / bool",
        "Optical opening family (grow default), preferred edge with viewport flip, and trigger-width matching.",
      ),
      CatalogReferenceProperty(
        "shape / padding / material / source",
        "Optical and layout configuration",
        "Panel shape (24 px rounded default), padding (6 default), optical material and explicit image source.",
      ),
      CatalogReferenceProperty(
        "consumeOutsideTap / useRootOverlay / crossAxisUnconstrained",
        "bool",
        "Native dismissal, root overlay and cross-axis layout flags.",
      ),
    ],
    accessibility: [
      "Name triggers and all actionable rows.",
      "Use native keyboard traversal and nested submenu navigation; Escape closes and restores focus.",
      "Expose checked state and shortcuts; avoid duplicate semantics.",
    ],
    limitations: [
      "Built on RawMenuAnchor; entries must support intrinsic width measurement, and submenus are independent overlays.",
      "There are no React-style side or align props; use preferredSide, style alignment/alignmentOffset and matchWidth.",
      "Clear optical panel needs surrounding scene coverage or source; otherwise the native panel remains functional.",
    ],
  ),
  "search_demo": CatalogReferenceContent(
    upstreamSlug: "search",
    apiName: "DropletSearchBar.layered",
    description: "A search field that searches named layers, buds layer droplets when idle and expands into results.",
    useFor: [
      "Apps, files, people and commands in one search.",
      "A command palette in the current screen, with local or remote layers.",
    ],
    notFor: [
      "A value for a form, a small fixed action list, or filtering one simple list.",
    ],
    notes: [
      CatalogReferenceSection(
        "Budding and melting",
        "The layered variant waits layersAfter (2 seconds by default) on an empty hovered or focused field, then buds up to four layer droplets from its end when there is room. Typing melts them back, completes matches and grows the inline results surface; clearing reverses the transition. Results are bounded by maxResultsHeight (default 320) and the overall default width is 640. Reduced motion snaps the state changes.",
      ),
      CatalogReferenceSection(
        "Layers and providers",
        "Each DropletSearchLayer has a unique value, label, icon and either static items or an async search(query, cancellation) provider. Providers receive a DropletSearchCancellation and stale responses are ignored when the query changes, but a provider must cooperate with cancellation to stop external work. onAction(item, layer) handles selected results, onSearchError/onActionError report failures, initialLayer/onLayerChanged track the layer filter, limit defaults to 50 (1–200), and empty customises the no-results view.",
      ),
      CatalogReferenceSection(
        "Source bounds and the plain anchor",
        "For layered glass, supply source mapped to the maximum laid-out viewport (width by 48 + maxResultsHeight) or rely on an enclosing DropletScene covering the field. No arbitrary ancestor capture occurs; unsupported optics still leave a native editor and results. For a single input without layers use DropletSearchBar; for a local full-screen suggestions route use DropletSearchAnchor.bar with a shared DropletSearchController. closeView(selectedText) fills the selection, closeView() cancels, selection-only edits reuse results and each new query invalidates pending suggestions.",
        code: "DropletSearchAnchor.bar(\n  suggestionsBuilder: (context, controller) => const <Widget>[],\n)",
      ),
    ],
    usage: "DropletSearchBar.layered(\n  layers: const [\n    DropletSearchLayer(\n      value: 'apps',\n      label: 'Apps',\n      icon: Text('▦'),\n      items: [DropletSearchItem(value: 'mail', label: 'Mail')],\n    ),\n  ],\n  onAction: (item, layer) => openResult(item.value),\n)",
    properties: [
      CatalogReferenceProperty(
        "layers",
        "List<DropletSearchLayer>",
        "Required named layers with unique values, labels, icons and static items or search providers.",
      ),
      CatalogReferenceProperty(
        "onAction",
        "FutureOr<void> Function(DropletSearchItem, DropletSearchLayer)?",
        "Runs when a result is selected.",
      ),
      CatalogReferenceProperty(
        "controller / focusNode",
        "TextEditingController? / FocusNode?",
        "Native editor ownership.",
      ),
      CatalogReferenceProperty(
        "initialLayer / onLayerChanged",
        "String? / ValueChanged<String?>?",
        "Starting layer filter and change callback.",
      ),
      CatalogReferenceProperty(
        "layersAfter / quick",
        "Duration / bool",
        "Idle delay before droplets appear (default 2 s) and faster content tempo.",
      ),
      CatalogReferenceProperty(
        "limit / maxResultsHeight / empty",
        "int / double / Widget?",
        "Maximum results (default 50, 1–200), result height (default 320, 48–640) and empty view.",
      ),
      CatalogReferenceProperty(
        "hintText / semanticLabel",
        "String / String",
        "Field placeholder and accessible name; both default to Search.",
      ),
      CatalogReferenceProperty(
        "onSearchError / onActionError",
        "Callbacks",
        "Observe provider and action failures.",
      ),
      CatalogReferenceProperty(
        "motion / source / enabled / autoFocus / readOnly",
        "Optional configuration",
        "Motion override, explicit background image, and native input flags.",
      ),
    ],
    accessibility: [
      "Name the field and layers; keep native editing and keyboard result navigation.",
      "Expose real result labels, including disabled results.",
      "Do not make a melted-away decorative droplet a focus target.",
    ],
    limitations: [
      "The plain DropletSearchBar is an input only; use DropletSearchBar.layered for inline results or DropletSearchAnchor.bar for a suggestions route.",
      "At most four idle droplets render, and only when width leaves room for the editor; all layers remain searchable through chips and results.",
      "Provider work stops only if it honours DropletSearchCancellation; ignoring cancellation cannot abort external work.",
    ],
  ),
  "input_demo": CatalogReferenceContent(
    upstreamSlug: "input",
    apiName: "DropletEditableText / DropletTextField / DropletTextFormField",
    description: "A frosted text field whose clear action appears with text and whose validation stays readable.",
    useFor: [
      "Short names, email addresses, reference codes and ordinary form fields.",
      "Inputs with a fixed prefix, suffix, unit or clear action.",
    ],
    notFor: [
      "Searching across multiple layers: use Search.",
      "Choosing a known value: use Select.",
      "Large multiline writing surfaces.",
    ],
    notes: [
      CatalogReferenceSection(
        "Native editing shell",
        "DropletTextField and DropletTextFormField wrap Flutter's EditableText with controllers, focus nodes, IME, selection, keyboard types, input formatters and DropletInputDecoration. Fields render labels, hints, helper/error text and counters outside the optical capsule; use leading/trailing or prefix/suffix for slots and shape/material to style the body. DropletEditableText wraps an existing EditableText with an optional hint, leading widget and clearable action when you already own editing state.",
      ),
      CatalogReferenceSection(
        "Clear action and validation",
        "clearable (default true) adds a clear action labelled clearLabel ('Clear'). Clearing returns focus and calls onChanged once. Use Form and DropletTextFormField.validator for validation; forceErrorText sets an external error and validationError overrides the displayed error on DropletTextField. Repeated failed validation replays a horizontal nudge and an accessible DropletInputErrorPill while the real error remains in layout and semantics; pass a rejections Listenable to replay feedback manually or use onDismissed to release reserved space.",
      ),
      CatalogReferenceSection(
        "Decoration and form helpers",
        "DropletTextFormField keeps its FormFieldState key (fieldKey) and uses the controller text at adoption as its reset baseline. initialValue and controller are mutually exclusive. DropletInputDecoration accepts label, hint, helper, error, counter, prefix, suffix, leading and trailing slots with their text/style variants, padding and enabled flag. Because this is a Widgets-only shell, supply a Navigator/Overlay host and use DropletInputErrorPill or your own status text for errors that outlive the field.",
      ),
    ],
    usage: "DropletTextFormField(\n  controller: emailController,\n  decoration: const DropletInputDecoration(labelText: 'Email'),\n  keyboardType: TextInputType.emailAddress,\n  clearable: true,\n  validator: validateEmail,\n)",
    properties: [
      CatalogReferenceProperty(
        "controller / focusNode / decoration",
        "TextEditingController? / FocusNode? / DropletInputDecoration?",
        "Native editor ownership and Droplet-style labels, hints, slots and supporting text.",
      ),
      CatalogReferenceProperty(
        "clearable / clearLabel",
        "bool / String",
        "Clear action visibility (default true) and accessible label (default Clear).",
      ),
      CatalogReferenceProperty(
        "keyboardType / textInputAction / inputFormatters",
        "TextInputType? / TextInputAction? / List<TextInputFormatter>?",
        "Native keyboard configuration and input filtering.",
      ),
      CatalogReferenceProperty(
        "onChanged / onSubmitted / onEditingComplete",
        "ValueChanged<String>? / ValueChanged<String>? / VoidCallback?",
        "Editing callbacks owned by the caller.",
      ),
      CatalogReferenceProperty(
        "DropletTextFormField.validator / onSaved / forceErrorText / autovalidateMode",
        "Form validation configuration",
        "Flutter Form validation, saved values, external errors and validation timing.",
      ),
      CatalogReferenceProperty(
        "DropletInputDecoration.leading / trailing / prefix / suffix",
        "Widget? / Widget? / Widget? / Widget?",
        "Slots inside or around the field; supporting rows render outside the optical body.",
      ),
      CatalogReferenceProperty(
        "material / shape / source",
        "Optical configuration",
        "Material, outline shape and explicit image source mapped to the full editor body.",
      ),
      CatalogReferenceProperty(
        "rejections / validationError",
        "Listenable? / String?",
        "Replay trigger for validation motion and an external current error override.",
      ),
    ],
    accessibility: [
      "Name the field through its label and make the clear action accessible.",
      "Keep validation errors available after visual feedback ends; the error pill is supplementary to real error text.",
      "Retain selection, input methods and readable error messages.",
    ],
    limitations: [
      "Widgets-only: provide a WidgetsApp/Navigator/Overlay host; Material InputDecoration and ScaffoldMessenger are not used.",
      "Validation uses Flutter Form validators and forceErrorText; HTML-specific attributes and error events are not available.",
      "The optical source maps to the full editor body excluding helper, error and counter rows.",
    ],
  ),
  "dialog_demo": CatalogReferenceContent(
    upstreamSlug: "dialog",
    apiName: "showDropletDialog<T> / DropletDialog / DropletAlertDialog",
    description: "A frosted pane that rises while the rest of the page waits, returning a typed result.",
    useFor: [
      "A short modal task: rename, confirm or complete a focused form.",
      "A question whose consequences require attention.",
    ],
    notFor: [
      "A contextual note: use Popover.",
      "Passive news: use Toast.",
      "Routine undoable actions that do not interrupt the page.",
    ],
    notes: [
      CatalogReferenceSection(
        "Inside the pane",
        "DropletDialog paints a content-sized optical pane with keyboard-aware insets; DropletAlertDialog adds a title, optional icon, scrollable content and an action row that wraps when needed. The show helper pushes a Widgets RawDialogRoute with a dimmed barrier, scale/fade entrance and a closed-loop focus traversal by default. Use DropletBottomSheet or showDropletModalBottomSheet for touch-first sheets.",
      ),
      CatalogReferenceSection(
        "Content, actions and dismissal",
        "Use DropletDialogAction with role quiet (default), solid or destructive for 48 px capsule actions, or place ordinary buttons in actions. Keep a clear title, concise message and concrete verbs, and offer Cancel; reserve destructive styling for real consequences. Long content should scroll (DropletAlertDialog(scrollable: true) or your own scroll view). barrierDismissible defaults to true; set it false when the decision must be explicit. barrierLabel comes from DropletOverlayLabels or the route parameter, and useSafeArea/useRootNavigator default true.",
      ),
      CatalogReferenceSection(
        "Forms and typed results",
        "Put a native Form and inputs inside the dialog and pop a typed value with Navigator.pop(context, result); the showFuture resolves to T?. animationStyle overrides the route motion (reduced motion uses noAnimation), requestFocus/traversalEdgeBehavior configure focus, and fullscreenDialog is available on the route. The pane paints its own shaped shadow; there are no elevation, surface tint or shadow parameters.",
      ),
    ],
    usage: "final confirmed = await showDropletDialog<bool>(\n  context: context,\n  barrierDismissible: false,\n  builder: (dialogContext) => DropletAlertDialog(\n    title: const Text('Delete draft?'),\n    content: const Text('This cannot be undone.'),\n    actions: [\n      DropletDialogAction(\n        onPressed: () => Navigator.pop(dialogContext, false),\n        child: const Text('Cancel'),\n      ),\n      DropletButton(\n        onPressed: () => Navigator.pop(dialogContext, true),\n        child: const Text('Delete'),\n      ),\n    ],\n  ),\n);",
    properties: [
      CatalogReferenceProperty(
        "showDropletDialog.context / builder",
        "BuildContext / WidgetBuilder",
        "Required route context and pane builder.",
      ),
      CatalogReferenceProperty(
        "barrierDismissible / barrierColor / barrierLabel",
        "bool / Color? / String?",
        "Outside dismissal (default true), scrim colour and accessible dismissal label.",
      ),
      CatalogReferenceProperty(
        "useSafeArea / useRootNavigator / fullscreenDialog",
        "bool / bool / bool",
        "Safe-area padding and navigator choice (both default true) plus full-screen route style.",
      ),
      CatalogReferenceProperty(
        "requestFocus / traversalEdgeBehavior / animationStyle",
        "bool? / TraversalEdgeBehavior? / AnimationStyle?",
        "Native focus policy, closed-loop traversal default and route animation override.",
      ),
      CatalogReferenceProperty(
        "DropletDialog.child / shape / constraints / insetPadding",
        "Widget? / ShapeBorder? / BoxConstraints? / EdgeInsets?",
        "Custom pane content, contour, size limits and inset spacing.",
      ),
      CatalogReferenceProperty(
        "DropletAlertDialog.title / content / actions",
        "Widget? / Widget? / List<Widget>?",
        "Alert layout header, message and action row.",
      ),
      CatalogReferenceProperty(
        "DropletAlertDialog.scrollable / actionsPadding / actionsAlignment / buttonPadding / semanticLabel",
        "Layout and semantics configuration",
        "Scrollable alert behavior, action spacing/alignment, button padding and accessible name.",
      ),
      CatalogReferenceProperty(
        "DropletDialogAction.role / autofocus",
        "DropletDialogActionRole / bool",
        "quiet, solid or destructive action styling and initial focus.",
      ),
      CatalogReferenceProperty(
        "material / source",
        "DropletMaterial? / DropletImageSource?",
        "Optional explicit pane optics and backdrop source.",
      ),
    ],
    accessibility: [
      "Give a dialog a meaningful title; keyboard focus stays inside the modal route.",
      "Use concrete action labels and a clear cancellation path.",
      "Return focus after dismissal and respect reduced motion.",
    ],
    limitations: [
      "showDropletDialog is route-based only; compose the passive DropletDialog widget directly for an inline pane inside your own layout.",
      "Requires a Navigator/Overlay host; use useRootNavigator deliberately when nested hosts exist.",
      "Elevation, surface tint and shadow parameters are not exposed; the pane paints one shaped shadow.",
    ],
  ),
  "accordion_demo": CatalogReferenceContent(
    upstreamSlug: "accordion",
    apiName: "DropletAccordion<T>",
    description: "A list of glass pills that grow into cards, or a block of expandable glass tiles.",
    useFor: [
      "A small set of features or sections to view one at a time.",
      "FAQs, settings and order details using the tiles variant.",
    ],
    notFor: [
      "Views where a selection must always stay visible: use Tabs or a segmented control.",
      "Commands, form choices or essential content everyone must read.",
    ],
    notes: [
      CatalogReferenceSection(
        "Pills and tiles",
        "pills (default) turns the selected label into a card while neighbouring pills make room and the content reveals; previous, next and close controls appear when showControls is true. tiles keep sections full-width as a touching block with separators; opening a tile separates it and rounds its corners while neighbours move and the answer fades in. maxCardWidth defaults to 400, bounce to true and quick to false; each open item uses a radial DropletSurface that samples an enclosing scene when available.",
      ),
      CatalogReferenceSection(
        "Open values and state",
        "Provide unique DropletAccordionItem<T> values. value (Set<T>?) makes the open set controlled and onValueChanged reports requested changes; otherwise initialValue initializes local state. multiple defaults false (single open section), collapsible defaults true (false keeps at least one enabled item open), and enabled controls the whole group while each item has its own enabled flag. Closing removes content after its animation unless maintainState: true keeps the subtree alive and offstage.",
      ),
      CatalogReferenceSection(
        "Sections vs expansion tiles",
        "For one disclosure row in a longer page, DropletExpansionTile is the simpler native-compatible control with an arrow, optional subtitle and one optical surface. For a set of sections with navigation, use DropletAccordion and give it a bounded width and a scrolling parent for long lists. Headers expose expanded state, hidden panels leave focus and semantics, and moving focus follows the newly opened panel.",
      ),
    ],
    usage: "DropletAccordion<String>(\n  variant: DropletAccordionVariant.tiles,\n  items: const [\n    DropletAccordionItem(\n      value: 'delivery',\n      title: Text('Delivery'),\n      content: Text('Ships tomorrow.'),\n    ),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "items",
        "List<DropletAccordionItem<T>>",
        "Required items with unique typed values, title, content, enabled flag and optional semantic label.",
      ),
      CatalogReferenceProperty(
        "value / initialValue",
        "Set<T>? / Set<T>",
        "Controlled open set or initial local open set (default empty).",
      ),
      CatalogReferenceProperty(
        "onValueChanged / enabled",
        "ValueChanged<Set<T>>? / bool",
        "Reports requested open sets; enabled defaults true and disables the whole group.",
      ),
      CatalogReferenceProperty(
        "variant / multiple / collapsible",
        "DropletAccordionVariant / bool / bool",
        "Pills (default) or tiles; multiple defaults false and collapsible defaults true.",
      ),
      CatalogReferenceProperty(
        "maintainState / showControls / bounce",
        "bool / bool / bool",
        "Defaults false / true / true; state retention, navigation controls and bounce motion.",
      ),
      CatalogReferenceProperty(
        "quick / maxCardWidth / motion",
        "bool / double / DropletMotion?",
        "Faster tempo, maximum card width (default 400) and motion override.",
      ),
      CatalogReferenceProperty(
        "material / semanticLabel",
        "DropletMaterial? / String?",
        "Glass material override and accessible group name.",
      ),
    ],
    accessibility: [
      "Expose meaningful header names and expanded/collapsed state.",
      "Keep closed content out of focus and semantics; maintainState keeps state only, not interaction.",
      "Ensure previous, next and close actions are accessible and respect disabled items.",
    ],
    limitations: [
      "Pills and tiles only; use DropletExpansionTile for a simpler single expandable row.",
      "Closed content is unmounted unless maintainState is true; no browser find-in-page or hiddenUntilFound behavior exists.",
      "Long lists need a scrolling parent, and maxCardWidth bounds the responsive card layout.",
    ],
  ),
  "toast_demo": CatalogReferenceContent(
    upstreamSlug: "toast",
    apiName: "DropletToastScope / DropletToastController / DropletToast",
    description: "Brief frosted notifications that gather into a stack and can be expanded or dismissed.",
    useFor: [
      "A saved, sent or copied result that needs no reply.",
      "A short update with Undo or a loading result replaced in place.",
      "An incoming notification.",
    ],
    notFor: [
      "A question requiring an answer: use Dialog.",
      "Field validation errors that must stay beside their field.",
      "Every frequent or low-value event.",
    ],
    notes: [
      CatalogReferenceSection(
        "Bounded stack and arrival",
        "Mount one DropletToastScope around a finite page child. The newest toast sits in front of the pile; pressing the stack expands it into a list with a header that shows less or clears it, and swiping dismisses an item. side defaults to top, align to end, offset to 16, width to 360 and maxVisible to 3; useOverlay pins the stack to the viewport edge and clears competing corners. gather defaults true and ripples the nearest DropletPageOpticsHost (or local child) as controlled by rippleTarget; set gather: false or rippleTarget: none for frequent notices.",
      ),
      CatalogReferenceSection(
        "Content, handles and lifetime",
        "DropletToast(title: ..., description: ..., icon: ..., action: DropletSnackBarAction(...), duration: 4 s, persist: ..., showCloseIcon: true) is shown with .show(context), .showScoped(context) or DropletToastScope.of(context).show(toast); each returns a DropletToastHandle. Use handle.replace(toast) to update a loading notification in place without adding another item, handle.close([reason]) to dismiss just that entry, and handle.closed to await its outcome. Toast actions and persist default to staying until dismissed (persist overrides); timeouts pause when the host leaves the foreground or its ticker is disabled.",
      ),
      CatalogReferenceSection(
        "Global notification host and page optics",
        "DropletToastScope owns an independent local queue. For notifications that should survive navigation, wrap the navigator with DropletNotificationHost via WidgetsApp.builder and call DropletToast(...).show(context), showDropletToast, or DropletSnackBar(...).show(context); the host provides one FIFO queue shared with snack bars. Keep DropletNotificationHost above the navigator and DropletPageOpticsHost inside each page route so a page ripple never paints over a live toast. Keep the content short and provide enough time or persist for actionable messages.",
      ),
    ],
    usage: "DropletToastScope(\n  child: Builder(\n    builder: (context) => DropletButton(\n      onPressed: () => DropletToastScope.of(context).show(\n        const DropletToast(title: Text('Saved')),\n      ),\n      child: const Text('Notify'),\n    ),\n  ),\n)",
    properties: [
      CatalogReferenceProperty(
        "DropletToastScope.child / controller",
        "Widget / DropletToastController?",
        "Required bounded content and optional stack controller.",
      ),
      CatalogReferenceProperty(
        "side / align / offset",
        "DropletToastSide / DropletToastAlign / double",
        "Placement defaults top / end / 16 logical px.",
      ),
      CatalogReferenceProperty(
        "maxVisible / width / expanded",
        "int / double / bool",
        "Visible stack limit (3), card width (360) and initial expanded state (false).",
      ),
      CatalogReferenceProperty(
        "gather / rippleTarget / useOverlay",
        "bool / DropletToastRippleTarget / bool",
        "Arrival gather (default true), ripple target and viewport-pinned overlay mode.",
      ),
      CatalogReferenceProperty(
        "title / showLessLabel / clearLabel / expandLabel",
        "Widget? / String / String / String",
        "Expanded list header and accessible control labels.",
      ),
      CatalogReferenceProperty(
        "DropletToast.title / description / icon",
        "Widget / Widget? / Widget?",
        "Notification content.",
      ),
      CatalogReferenceProperty(
        "DropletToast.action / duration / persist / showCloseIcon",
        "DropletSnackBarAction? / Duration / bool? / bool",
        "Optional action, duration (default 4 s), persistence override and close affordance.",
      ),
      CatalogReferenceProperty(
        "DropletToastHandle.replace / close / closed",
        "Methods / Future",
        "Update in place, dismiss one notification, or await its close reason.",
      ),
      CatalogReferenceProperty(
        "DropletToastController.show / clear",
        "Methods",
        "Imperatively show a toast in the scope or clear the stack.",
      ),
    ],
    accessibility: [
      "Use short messages without moving focus unnecessarily.",
      "Give actionable messages enough time or persist them until dismissed.",
      "Name notification controls and avoid frequent decorative movement.",
    ],
    limitations: [
      "Toasts render only inside a mounted DropletToastScope or a DropletNotificationHost queue; scope children must have finite dimensions.",
      "There is no global toast.success or toast.promise API; use the explicit scope/host, handle and caller-owned Future.",
      "Gather and ripple need a compatible page host or local scene; disable them for frequent notifications.",
    ],
  ),
  "date_reel_demo": CatalogReferenceContent(
    upstreamSlug: "date-reel",
    apiName: "DropletDateReel",
    description: "Date and time wheels that glide when flicked and settle onto a chosen entry.",
    useFor: [
      "A nearby date or time such as a reminder or appointment.",
      "Touch-first time selection with a useful minute interval.",
    ],
    notFor: [
      "A birth date or distant known date that is quicker to type.",
      "Choosing a date by its position in a week or month: use a calendar.",
    ],
    notes: [
      CatalogReferenceSection(
        "The drum",
        "Each wheel is a projected cylindrical drum that slows a flick by friction and settles without bounce; tapping a row, pressing arrow keys or using accessibility increments commits immediately. Hardware digits enter a segment, Enter confirms it and A/P selects AM/PM. The selection band is a flat fill, not an optical glass surface, and reduced motion skips decorative entrance and settling.",
      ),
      CatalogReferenceSection(
        "Locale, bounds and precision",
        "value and onChanged are required; null onChanged disables all input. mode selects date, time or dateAndTime (default). minuteInterval must divide 60; minimumDate/maximumDate inclusive bounds must share the value's UTC/local mode and precision. Date mode expects midnight, time mode stays on the value's day, and changing month/year clamps the day. Locale month and day-period names come from initialized intl data with en_US fallback; use24HourFormat, dateOrder and fieldLabels customise segments and accessible names. Provide bounded width and room for a roughly 6.72-row drum per band; the date and time reels share a band when they fit and split on narrow layouts.",
      ),
    ],
    usage: "DropletDateReel(\n  value: appointment,\n  onChanged: onAppointmentChanged,\n  mode: DropletDateReelMode.dateAndTime,\n  minuteInterval: 5,\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "DateTime / ValueChanged<DateTime>?",
        "Required controlled date/time and callback; null disables input.",
      ),
      CatalogReferenceProperty(
        "mode / minuteInterval",
        "DropletDateReelMode / int",
        "date, time or dateAndTime (default) and minute step dividing 60 (default 1).",
      ),
      CatalogReferenceProperty(
        "minimumDate / maximumDate",
        "DateTime?",
        "Optional inclusive bounds with matching calendar and precision.",
      ),
      CatalogReferenceProperty(
        "use24HourFormat / dateOrder",
        "bool? / DropletDateOrder?",
        "Clock format and mdy/dmy/ymd/ydm segment arrangement; locale-derived when null.",
      ),
      CatalogReferenceProperty(
        "itemExtent / selectionColor",
        "double / Color?",
        "Row extent (default 36) and optional flat selection-band colour.",
      ),
      CatalogReferenceProperty(
        "semanticsLabel / fieldLabels",
        "String? / Map<DropletDateReelField, String>",
        "Group name and localized segment labels for accessibility.",
      ),
    ],
    accessibility: [
      "Each wheel needs a unit name and current value; fieldLabels supplies localized segment names.",
      "Keep keyboard and touch selection available; arrow keys and accessibility actions adjust values.",
      "Respect reduced motion and initialize intl data for localized labels.",
    ],
    limitations: [
      "Requires initialized intl data for non-English month/period names; falls back to the language and then en_US.",
      "Value and bounds must share UTC/local mode and precision, and minuteInterval must divide 60.",
      "The selection band is a flat colour, not an optical glass surface.",
    ],
  ),
  "optical_page_demo": CatalogReferenceContent(
    upstreamSlug: "sweep",
    apiName: "DropletSweepSurface / PageSweepController",
    description: "A page turn under a wave of colour that bends and blurs old and new page pixels.",
    useFor: [
      "A rare transition after signing in, paying or completing a primary task.",
      "A page that waits on asynchronous work before changing.",
      "A deliberate confirmation that can lead into a page turn.",
    ],
    notFor: [
      "Every navigation action or tab change.",
      "A small panel change or passive notification.",
    ],
    notes: [
      CatalogReferenceSection(
        "The turn and coordinated page sweep",
        "During an action sweep the page gathers toward the wave source while work runs, receives a strike when it settles and changes under the moving front. DropletPageOpticsHost orchestrates 1500 ms Gather, 175 ms Strike, Turn and Wave and can be driven by DropletActionButton(sweep: ...). For direct rendering, DropletSweepSurface takes the PageWaveField, prepared PageSweepTextures, elapsed Duration and the live new page as child; oldGatherField/oldGatherFrame add the preparatory lean, and releaseOld ends use of old pixels. DropletActionSweep.onChange runs on the exact turn frame so your page state changes as the wave launches.",
      ),
      CatalogReferenceSection(
        "Direction and colours",
        "PageWaveField defines top, bottom, left, right or center geometry. DropletSweepSurface accepts referencePalette: true for its default palette, palette for four ordered colours (deep, vivid, light, pale in OKLab mapping), or bandColor for a single-tint band fallback. DropletAnimatedSweep colours default to four opaque sRGB stops and accept motion. Keep the wave origin and screen size consistent when you build the field.",
      ),
      CatalogReferenceSection(
        "Route and explicit-source motion",
        "For an ordinary route reveal use DropletAnimatedSweep in a PageRouteBuilder.transitionsBuilder; its default constructor is a non-distorting gradient band that reveals the live child without capturing or refracting pages, while DropletAnimatedSweep.optical uses prepared field/textures and the real wave. DropletAnimatedGather replays the reversible 1460 ms gather over an explicit DropletGatherTransitionSource, and DropletAnimatedMorph moves or merges 1–5 geometry slots over an explicit DropletImageSource. DropletAnimatedSweep.opticalDuration(field) reports the wave length and precache() warms programs before use.",
      ),
      CatalogReferenceSection(
        "Source ownership and fallback",
        "There is no automatic route capture. Prepare matching opaque old and new page snapshots yourself, keep the PageSweepTextures lease live until the transition is removed or released, and update the geometry and elapsed clock with the actual viewport. The new page is the live child; gate its input and focus while old pixels still cover it. When capture, shaders or motion are unavailable, continue navigation normally with a plain route or the non-optical band.",
      ),
    ],
    usage: "DropletSweepSurface(\n  field: waveField,\n  textures: preparedTextures,\n  elapsed: elapsed,\n  referencePalette: true,\n  child: nextPage,\n)",
    properties: [
      CatalogReferenceProperty(
        "field",
        "PageWaveField",
        "Required wave geometry and direction.",
      ),
      CatalogReferenceProperty(
        "textures",
        "PageSweepTextures?",
        "Required argument; prepared old/new snapshot lease or null for no optical overlay.",
      ),
      CatalogReferenceProperty(
        "elapsed",
        "Duration?",
        "Required argument; caller-owned clock or null.",
      ),
      CatalogReferenceProperty(
        "child",
        "Widget",
        "Required matching live new page.",
      ),
      CatalogReferenceProperty(
        "enabled / releaseOld",
        "bool / bool",
        "Defaults true / false; releaseOld ends old-page use.",
      ),
      CatalogReferenceProperty(
        "referencePalette / palette / bandColor",
        "bool / List<Color>? / Color?",
        "Reference colours, four caller colours, or a single-tint band fallback.",
      ),
      CatalogReferenceProperty(
        "oldGatherField / oldGatherFrame",
        "PageGatherField? / PageGatherFrame?",
        "Optional preparatory gather lean for the old page.",
      ),
      CatalogReferenceProperty(
        "motion",
        "DropletMotion?",
        "Optional motion override; reduced motion disables the effect.",
      ),
    ],
    accessibility: [
      "Keep the overlay passive in pointer, focus and semantics.",
      "Gate new-page input and focus while old pixels obscure it.",
      "Navigate normally for reduced motion or unsupported rendering.",
    ],
    limitations: [
      "No automatic route capture; you supply prepared field, snapshot lease and elapsed clock unless using DropletActionButton sweep under DropletPageOpticsHost.",
      "Keep the PageSweepTextures lease live until the effect is removed; releaseOld ends old-page use.",
      "The default DropletAnimatedSweep constructor is a non-distorting band fallback; the optical wave requires .optical with prepared textures.",
    ],
  ),
  "range_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletRangeSlider",
    description: "A Flutter range selection with two native thumbs and a shared sampled interval track.",
    useFor: [
      "Choosing a lower and upper bound, such as a price or time interval.",
      "Adjusting both endpoints of a controlled numeric interval.",
    ],
    notFor: [
      "A single value: use DropletSlider.",
      "Exact bounds that are more conveniently typed.",
    ],
    notes: [
      CatalogReferenceSection(
        "Two thumbs, one track",
        "Both thumbs operate over one shared interval track with a glass lens for each endpoint. Native thumb arbitration resolves overlap; pass thumbSelector(values, proposedValue, delta) returning DropletThumb.start or .end to steer which thumb takes a proposal, and keep accepting or rejecting proposals in your own onChanged handler. activeColor/inactiveColor style the interval and remaining track, overlayColor styles state feedback, trackHeight defaults to 12 and padding optionally insets the control.",
      ),
      CatalogReferenceSection(
        "Controlled interval",
        "Provide controlled DropletRangeValues(start, end) with min and max (default 0 / 1), optional divisions and DropletRangeLabels for endpoint labels. Update your values on every onChanged or null disables input; onChangeStart and onChangeEnd report gesture boundaries and semanticFormatterCallback formats each announced value. Keyboard, RTL and native thumb semantics stay on the underlying controls.",
      ),
    ],
    usage: "DropletRangeSlider(\n  values: priceRange,\n  min: 0,\n  max: 1000,\n  divisions: 20,\n  onChanged: onPriceRangeChanged,\n)",
    properties: [
      CatalogReferenceProperty(
        "values / onChanged",
        "DropletRangeValues / ValueChanged<DropletRangeValues>?",
        "Required controlled interval and callback; null onChanged disables input.",
      ),
      CatalogReferenceProperty(
        "min / max / divisions",
        "double / double / int?",
        "Range endpoints (default 0 / 1) and optional step count.",
      ),
      CatalogReferenceProperty(
        "labels / semanticFormatterCallback",
        "DropletRangeLabels? / String Function(double)?",
        "Visible endpoint labels and accessible value formatting.",
      ),
      CatalogReferenceProperty(
        "onChangeStart / onChangeEnd / thumbSelector",
        "Gesture and thumb arbitration callbacks",
        "Report gesture boundaries and choose start or end during overlap.",
      ),
      CatalogReferenceProperty(
        "activeColor / inactiveColor / overlayColor",
        "Color? / Color? / WidgetStateProperty<Color?>?",
        "Selected interval, remaining track and interaction overlay colours.",
      ),
      CatalogReferenceProperty(
        "trackHeight / padding / material / motion",
        "double / EdgeInsetsGeometry? / DropletMaterial? / DropletMotion?",
        "Track height (default 12), outer padding, optics and motion overrides.",
      ),
    ],
    accessibility: [
      "Retain native thumb selection, keyboard behavior, directionality and endpoint semantics.",
      "Provide meaningful unit formatting and labels.",
      "Disable with null onChanged.",
    ],
    limitations: [
      "Flutter-specific two-thumb control: both thumbs share one track and overlap is resolved by thumbSelector or native arbitration; use DropletSlider for a single value.",
    ],
  ),
};

const Map<String, CatalogReferenceGuide> catalogReferenceGuides = {
  "Introduction": CatalogReferenceGuide(
    upstreamSlug: "introduction",
    description:
        "Native Flutter glass surfaces, motion and familiar Widgets controls.",
    sections: [
      CatalogReferenceSection(
        "Library layers and page anatomy",
        "The catalog is grouped into five layers: Primitives (glass foundations and basic actions), Controls (inputs, choices and feedback), Navigation (tabs, carousels and overlays), Motion (content transitions) and Blocks (complete editable workflows). Every page follows the same anatomy: a live Preview with a Code tab containing exact bundled source, a copyable install command that adds editable widget source to your app, a short Usage snippet, dependency and customization notes, state and animation guidance, API properties, accessibility notes and current limitations.",
      ),
      CatalogReferenceSection(
        "How it works",
        "Droplets UI is a Widgets-only Flutter implementation of Liquid Glass controls. Each control has one job, such as press, merge, travel, slide, stretch, unfold, find, type or turn, and combines the shared optical model with native Flutter input, focus, text editing and semantics. The runtime depends only on Flutter and intl and is imported from package:droplets_ui/droplets_ui.dart; no Material or Cupertino UI package is required.",
      ),
      CatalogReferenceSection(
        "Render a scene",
        "Wrap the app in DropletTheme and put interactive glass inside a DropletScene so descendant surfaces can share one background. The scene captures or paints that background while controls stay normal Flutter widgets in front of it. You still need a Navigator/Overlay host such as WidgetsApp or an existing Material/Cupertino app; add DropletPageOpticsHost around a page for Gather/Sweep effects and DropletNotificationHost around the navigator for app-wide notifications.",
        code: "DropletTheme(\n  data: const DropletThemeData(),\n  child: DropletScene(\n    background: const DecoratedBox(\n      decoration: BoxDecoration(\n        gradient: LinearGradient(\n          colors: [Color(0xFFE0ECFF), Color(0xFFFFE4F2)],\n        ),\n      ),\n    ),\n    child: Center(\n      child: DropletButton(\n        onPressed: onPlay,\n        child: const Text('Play'),\n      ),\n    ),\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Materials and backdrops",
        "Use clear for refracting edges, frosted for milky blur, hybrid for a frosted body with a brighter directional rim (hybridFor(Brightness) resolves its dark-page variant), tinted(color) for own-colour glass and solid(color) for opaque surfaces without capture. Clear and frosted glass need visible content behind them; on a flat single colour use tinted or solid instead. Set a default with DropletThemeData.material and override a control with material:.",
      ),
      CatalogReferenceSection(
        "Quality and motion",
        "DropletThemeData carries the default material, motion and quality. DropletQuality.auto is the default and resolves to high unless a DropletAdaptiveQuality scope adapts it; explicit efficient, balanced, high or reference tiers bypass that policy. DropletMotion.elastic is the default spring set, standard is critically damped, quick shortens content transitions and none disables decorative motion. System reduced motion always snaps decorative effects.",
        code: "DropletTheme(\n  data: const DropletThemeData(\n    motion: DropletMotion.standard,\n    quality: DropletQuality.high,\n  ),\n  child: yourScreen,\n)",
      ),
      CatalogReferenceSection(
        "The one rule",
        "Customize through public material, motion, style, layout and source APIs. Keep the measured shader constants and motion curves intact unless you are deliberately changing the engine. Native Flutter controls keep their own focus, gestures and accessibility; let them own behavior and let the glass layers paint behind them.",
      ),
      CatalogReferenceSection(
        "Development preview",
        "This Gallery documents droplets_ui 0.2.0-dev.4, a development prerelease. Use the live previews and Source tabs to inspect real usage, test on your target platforms and keep a readable interactive fallback; reduced motion and high contrast intentionally change presentation.",
      ),
    ],
  ),
  "Installation": CatalogReferenceGuide(
    upstreamSlug: "installation",
    description: "Run the Gallery from the feature/droplet-0.2 checkout, add the package, or install editable Dart source.",
    sections: [
      CatalogReferenceSection("Requirements", catalogReferencePackageNote),
      CatalogReferenceSection(
        "Get the GitHub checkout",
        "Clone the feature/droplet-0.2 branch and run the remaining checkout commands from its root. The runtime package is in pkg/droplets_ui, the source installer is in pkg/droplets_ui_cli and the Gallery example is in pkg/droplets_ui/example.",
        language: CatalogCodeLanguage.shell,
        code: "git clone --branch feature/droplet-0.2 https://github.com/joedexdev/droplets_ui.git droplets_ui\ncd droplets_ui",
      ),
      CatalogReferenceSection(
        "Add the package",
        "Point a Flutter app at the package path in the checkout (or your copy) and run flutter pub get. The package declares its shader assets, so no separate renderer setup is needed.",
        language: CatalogCodeLanguage.yaml,
        code: catalogReferenceDependency,
      ),
      CatalogReferenceSection(
        "Use a control",
        "Import the public library into an app that has a Flutter Widgets Navigator/Overlay host. Controls render through Flutter Widgets; add DropletTheme and DropletScene when you want shared surface defaults and background sampling.",
        code:
            "$catalogReferenceInstall\n\nDropletButton(\n  onPressed: onStart,\n  child: const Text('Get started'),\n)",
      ),
      CatalogReferenceSection(
        "Set up a scene and quality",
        "DropletScene shares one background image among descendant surfaces; update a DropletSceneController with invalidate() when its pixels change or use DropletScene.painted for a CustomPainter background. regionalCapture: true is opt-in for small lenses over frequently changing widget backgrounds and falls back to full capture when coverage is too large. For quality, set explicit tiers through DropletThemeData or wrap the app in DropletAdaptiveQuality with a disposed controller; explicit quality bypasses adaptive policy.",
        code: "DropletTheme(\n  data: const DropletThemeData(\n    material: DropletMaterial.hybrid,\n    quality: DropletQuality.high,\n  ),\n  child: DropletScene(\n    background: const ColoredBox(color: Color(0xFFE0ECFF)),\n    child: yourScreen,\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Install the source CLI (optional)",
        "Prefer to edit a widget or workflow directly? Install the matching 0.2 source CLI once from the checkout root and follow Dart's PATH hint if needed. The CLI is an alternative to the package dependency, not a required step.",
        language: CatalogCodeLanguage.shell,
        code:
            r'dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"',
      ),
      CatalogReferenceSection(
        "Add editable widgets",
        "Run this in your Flutter app root. Each component page has a copyable droplet add command; the installer writes editable Dart source and any required shaders, updates pubspec entries, and prints the import for your app package. Existing local edits are preserved; use --dry-run to preview.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add button date-reel",
      ),
      CatalogReferenceSection(
        "Run an editable workflow",
        "Blocks are complete editable interactions. Install a demo entry point with --example, then run that target; your app remains responsible for persistence and state, and the installed block contains no simulated service or delay.",
        language: CatalogCodeLanguage.shell,
        code: "droplet list --type block\ndroplet add settings-card --example\nflutter run -t lib/ui/droplet/examples/settings_card.dart",
      ),
      CatalogReferenceSection(
        "Read and copy real source",
        "Open a component and choose Source to view the actual Dart demo behind the live preview; the Code tab provides light and dark syntax highlighting and Copy source copies the original file. The demo stage, layout, icons and fonts are Gallery-only artwork, not what the CLI installs.",
      ),
      CatalogReferenceSection(
        "Dark mode",
        "DropletTheme.brightnessOf(context) reads the nearest DropletBrightness and otherwise follows platform brightness. When forcing a theme, install DropletBrightness above the navigator so routes, dialogs and popups inherit it. Use hybridFor(brightness) or hybridDark for the dark-tuned hybrid surface, and give clear glass a visible owned backdrop.",
        code: "DropletBrightness(\n  brightness: Brightness.dark,\n  child: DropletTheme(\n    data: const DropletThemeData(\n      material: DropletMaterial.hybridDark,\n    ),\n    child: yourScreen,\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Run the documentation",
        "From the checkout root, launch the ordinary example on macOS; its starting screen is this documentation gallery. Use lib/docs_main.dart for the docs-only target and lib/diagnostics_main.dart for diagnostics, or replace -d macos with another device such as chrome.",
        language: CatalogCodeLanguage.shell,
        code: "cd pkg/droplets_ui/example\nflutter pub get\nflutter run -d macos -t lib/main.dart",
      ),
    ],
  ),
  "Source CLI": CatalogReferenceGuide(
    upstreamSlug: "source-cli",
    description: "Own editable Flutter widget and workflow source instead of importing the package.",
    sections: [
      CatalogReferenceSection(
        "Install once",
        "Run from the checkout root to install the compiled Dart executable for the matching 0.2 prerelease. It embeds the reviewed widget source and registry and requires no Node runtime. For a working-tree development build, use the local package descriptor instead of a hosted package.",
        language: CatalogCodeLanguage.shell,
        code:
            r'dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"',
      ),
      CatalogReferenceSection(
        "Browse components, motion and blocks",
        "Use the local registry to discover IDs. Every component, motion control and workflow page has a copyable droplet add command beside its Source preview; view describes an item without writing files.",
        language: CatalogCodeLanguage.shell,
        code: "droplet list --type component\ndroplet view settings-card",
      ),
      CatalogReferenceSection(
        "Add editable components",
        "Run from your Flutter app root, or pass --cwd DIR. The installer copies editable Dart and any imported shaders, merges required pubspec shader and dependency entries, and prints the import for your actual package name (for example package:my_app/ui/droplet/button.dart). Shared files are written once; use --dry-run to preview and --no-pub to skip resolution.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add button date-reel",
      ),
      CatalogReferenceSection(
        "Add motion and blocks",
        "Motion controls share supporting source, and blocks compose controls into complete editable interactions. Add --example for a runnable entry point; blocks include settings-card, media-toolbar, checkout-confirmation and gallery-carousel.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add animated-counter animated-swap animated-reveal animated-lens\ndroplet add carousel\ndroplet list --type block\ndroplet add settings-card --example\nflutter run -t lib/ui/droplet/examples/settings_card.dart",
      ),
      CatalogReferenceSection(
        "Preview, compare and update",
        "Inspect planned writes or compare installed sources before updating. diff reports new, changed and user-edited paths without editing anything; update and remove preview with --dry-run. Local customizations are kept, and conflicting edits or unknown files stop the plan rather than being overwritten.",
        language: CatalogCodeLanguage.shell,
        code: "droplet diff button\ndroplet update button --dry-run\ndroplet remove button --dry-run",
      ),
    ],
  ),
  "Credits": CatalogReferenceGuide(
    upstreamSlug: "credits",
    description: "The people, projects and licenses behind the Flutter port, its motion, the Gallery and editable-source tooling.",
    sections: [
      CatalogReferenceSection(
        "Original Liquid Glass — Bilal Abdullah Gürşen",
        "Primary reference and MIT-licensed upstream implementation. The Flutter optics, motion, controls and documentation are adapted from the pinned React source; our implementation is not an official upstream release.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/bilalgursen/liquid-glass/tree/54339a38f2c8df4fd52243ece1e813cc4eeeaa86\nhttps://liquidglass.onemorethink.dev",
      ),
      CatalogReferenceSection(
        "Glimm — Noman Ijaz",
        "MIT-licensed published library. Gather field/shader and Sweep timing are credited in the original source; Toast and Action Button use related page effects. Historical npm MIT notices were verified and retained; exact website-demo lineage remains under provenance review.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://glimm.dev\nhttps://glimm.dev/changelog\nhttps://www.npmjs.com/package/glimm/v/0.5.0",
      ),
      CatalogReferenceSection(
        "Distortion Waves — Jakub Antalik",
        "MIT-licensed wave implementation. Its distortion-wave model and renderer were adapted in page Sweep and decoration optics; the complete upstream notice is included. No paid Libraries.dev Pro content is claimed.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://libraries.dev/waves\nhttps://github.com/Jakubantalik/Libraries.dev",
      ),
      CatalogReferenceSection(
        "Glisse — Kelvin Zhang",
        "MIT-licensed visual-effects library cited by upstream for bezel refraction and Card tint, frost and saturation. Its full official license has been retained; the exact version originally consulted was not specified.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/0kzh/glisse/tree/91ea5e93786588b57c952ba28add1a4192caecc0",
      ),
      CatalogReferenceSection(
        "Apple Accordion — Chánh Đại",
        "MIT-licensed accordion motion reference, credited in the upstream pill/card transition and content timing. Our implementation uses Flutter's native drawing and animation; the original MIT notice is retained, not its site branding.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://chanhdai.com/components/apple-accordion\nhttps://github.com/ncdai/chanhdai.com/tree/b46d7fd7b97c5f8c7010560f2137ce2f2de9736f",
      ),
      CatalogReferenceSection(
        "Emil Kowalski — motion guidance",
        "Design reference for responsive quick motion, short UI transitions and easing. No article text or web implementation is represented as bundled code.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://emilkowal.ski/ui/great-animations",
      ),
      CatalogReferenceSection(
        "Lué Studio — validation motion reference",
        "The upstream input source credits the studio contact form for error shake and pill choreography. Current Flutter validation motion is an independent native nudge and readable error-pill transition; the contact site remains credited as a visual reference, not redistributed source.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://lue.studio/contact",
      ),
      CatalogReferenceSection(
        "Apple — Human Interface Guidelines",
        "Design context for glass hierarchy and interactions, not Apple code, branding, endorsement or a claim that this is an Apple product.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://developer.apple.com/design/human-interface-guidelines/",
      ),
      CatalogReferenceSection(
        "Geist and Geist Mono — The Geist Project Authors",
        "Gallery-only typefaces, SIL Open Font License 1.1. Complete font author and license files are included with the Gallery assets; these fonts are not shipped in the core runtime or source installer.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/vercel/geist-font",
      ),
      CatalogReferenceSection(
        "Cal Sans — The Cal Sans Project Authors",
        "Gallery-only typeface, SIL Open Font License 1.1. Its exact font and license bytes are retained in the Gallery, not the runtime package.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/calcom/sans",
      ),
      CatalogReferenceSection(
        "Hugeicons — free core icon authors",
        "MIT-licensed outline icon reference and Gallery-specific paths (free core icons 4.4.0). Full original notice retained; no icon pack dependency is imposed on the production runtime.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://hugeicons.com\nhttps://www.npmjs.com/package/@hugeicons/core-free-icons/v/4.4.0",
      ),
      CatalogReferenceSection(
        "NumberFlow — Maxwell Barvian",
        "MIT-licensed timing and digit-direction reference (0.6.2). The Gallery rolling-number example uses a native Flutter implementation, not a bundled JavaScript runtime.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/barvian/number-flow\nhttps://www.npmjs.com/package/number-flow/v/0.6.2",
      ),
      CatalogReferenceSection(
        "Shiki Flutter — Birju Vachhani and contributors",
        "MIT-licensed Gallery-only syntax tokenizer. Exact package licenses and publisher grammar/theme third-party notices are retained. No Shiki package or editor is installed by the runtime or source CLI.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://pub.dev/packages/shiki_flutter\nhttps://shiki.style",
      ),
      CatalogReferenceSection(
        "shadcn/ui — editable-source workflow",
        "Design inspiration for the separate droplet add CLI. The installer is our own Dart executable and embeds our reviewed widget source; it is not shadcn code or a Node runtime.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://ui.shadcn.com/docs/registry\nhttps://ui.shadcn.com/docs/cli",
      ),
      CatalogReferenceSection(
        "Flutter SDK and published dependencies",
        "Native Flutter Widgets are the implementation platform. Flutter and intl are runtime dependencies; the Dart CLI uses crypto, path, pub_semver, yaml and yaml_edit. Dev-only interoperability packages and the Shiki Gallery separately retain applicable notices. These dependencies are not presented as design references.",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://flutter.dev\nhttps://pub.dev/packages/intl",
      ),
      CatalogReferenceSection(
        "Research comparisons — renderer and widget libraries",
        "Reviewed as separate performance and architecture references only, not represented as bundled or authorized code reuse. The research manifest records Flutter Liquid Glass renderer (Apache-2.0), g1455, Liquid Glass Widgets, Liquidum and Liquid Glass Easy (MIT).",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/whynotmake-it/flutter_liquid_glass\nhttps://github.com/PlugFox/g1455\nhttps://github.com/sdegenaar/liquid_glass_widgets\nhttps://github.com/mohamedalsamrai/liquidum\nhttps://github.com/AhmeedGamil/liquid_glass_easy",
      ),
      CatalogReferenceSection(
        "Original code and distribution",
        "Original Droplets UI and CLI project code: MIT, copyright 2026 Youssef Dawoud. See LICENSE and NOTICE.md for full legal terms and original authors. Unverified provenance is explicitly marked; publication and affiliation are not implied.",
      ),
    ],
  ),
  "Building a screen": CatalogReferenceGuide(
    upstreamSlug: "layout",
    description: "Compose screens with the right surfaces, backdrops, quality, anchors, motion and native Flutter controls.",
    sections: [
      CatalogReferenceSection(
        "Choose surfaces and panels",
        "Buttons, toolbars, tabs, sliders, menus and inputs are glass. Use material presets to pick the glass: clear refracts with a light tint, frosted blurs and milks, hybrid adds a brighter directional rim (hybridFor(brightness) on dark pages), tinted(colour) gives own-colour glass and solid(colour) skips capture. Set an app default with DropletThemeData.material and override a control with material: when it needs a different surface. Sidebars, inspectors, timelines and layout grids should stay plain panels with your own background and border; DropletCard is a small content surface over colour, imagery or motion, not a layout box. Keep one DropletActionButton per screen for the action the screen exists for.",
      ),
      CatalogReferenceSection(
        "Give clear glass a backdrop",
        "Clear and frosted glass show what is behind them. Over a flat single-colour panel they read as a grey pill; use DropletMaterial.tinted(colour) or solid(colour) there. Supply an owned backdrop with a gradient, image, text, shapes, a DropletScene or an explicit DropletImageSource. The package paints only that owned background; it does not capture arbitrary ancestor pixels, shadows, filters or transformed layers.",
      ),
      CatalogReferenceSection(
        "Set up a shared scene",
        "Keep a DropletSceneController in your State and dispose it with the widget. A plain DropletScene retains one shared background capture for descendant surfaces; call controller.invalidate() when background pixels change and invalidateGeometry() when an ancestor moves without new pixels. DropletScene.painted(painter: ..., child: ...) paints a CustomPainter directly for the current frame with no widget capture or readback, and maxPixels caps retained RGBA resolution (4,000,000 by default). regionalCapture: true is opt-in for localized lens regions over frequently updating widget backgrounds; it uses 16 px alignment with 64 px buckets and falls back to full capture when coverage exceeds 75%. Use DropletImageSource(image, rect: ...) for a static owned image region and update rect when the lens or image moves.",
        code: "DropletScene(\n  background: const DecoratedBox(\n    decoration: BoxDecoration(\n      gradient: LinearGradient(\n        colors: [Color(0xFFE0ECFF), Color(0xFFFFE4F2)],\n      ),\n    ),\n  ),\n  child: Center(\n    child: DropletButton(\n      onPressed: onStart,\n      child: const Text('Get started'),\n    ),\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Pick quality",
        "DropletQuality.auto is the theme default and resolves to high unless a DropletAdaptiveQuality ancestor supplies a tier; explicit efficient, balanced, high and reference tiers bypass adaptive policy. For adaptive quality, create one DropletQualityController per adaptive view in State, dispose it, and wrap the subtree in DropletAdaptiveQuality(controller: ..., followDisplayRefreshRate: true). The controller watches p90 build/raster windows (30 samples by default) and moves down after sustained pressure and slowly back up. shedEffectsFirst: true sheds reflection, then press light, then frost taps (effectReduction 0..3) before lowering the tier. DropletSurface.precache(material, explicitSource: ...) can warm a shader profile when first-frame loading matters.",
        code: "DropletTheme(\n  data: const DropletThemeData(quality: DropletQuality.high),\n  child: yourScreen,\n)",
      ),
      CatalogReferenceSection(
        "One height and one spacing scale",
        "DropletButton sizes are 32 px (small), 48 px (medium default) and 56 px (large); use one DropletSize per row and never scale the glass or shrink hit targets. Group related commands in DropletButtonGroup, whose items are 48 px high inside a shared body with 4 px padding; its spacing (default 8) separates nested group bodies rather than items inside one leaf toolbar. For independent controls start with 8 logical px between controls, 12 between rows, 16 padding inside a panel and 12 between panels, then follow your app's spacing tokens. Capsule buttons separated by less than about 6 logical px can begin to share optics in a scene (roughly 2 px joins); keep independent buttons 8 px or more apart or put related ones in a group.",
      ),
      CatalogReferenceSection(
        "Icons for actions, words for choices",
        "Transport and editing actions such as play, undo, redo, split and zoom work as icons when each has a semanticLabel or tooltip; choices the user reads, such as tabs, options and the main call to action, stay words. DropletButton.icon and DropletIconButton size their own icons; avoid wrapping icons in a separate scale transform. A null callback marks an unavailable command. Keep a badge to one short word; use DropletBadge.count or plain status text for anything longer.",
      ),
      CatalogReferenceSection(
        "Sections and composition",
        "Use DropletAccordion for a small set of expandable sections (pills or tiles), DropletExpansionTile for one simple disclosure row, and Tabs or a segmented control when a selection must stay visible. For page sections, wrap DropletTabBar (or .secondary) and DropletTabView in DropletTabs; share one DropletTabController and dispose controllers you create. Keep headers on two edges of their panel, put essential information outside collapsible content, and let long panels scroll inside a bounded column instead of clipping.",
        code: "DropletTabs(\n  length: 2,\n  child: Column(\n    children: [\n      DropletTabBar(tabs: const [Text('One'), Text('Two')]),\n      Expanded(\n        child: DropletTabView(\n          children: const [Text('One'), Text('Two')],\n        ),\n      ),\n    ],\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Pick popups by what they hold",
        "Use DropletDropdownMenu for a form value, DropletPopupMenuButton for a few plain actions, DropletMenuAnchor for structured menus with submenus or checkable rows, DropletPopover for contextual content and DropletDialog for a modal task. DropletBottomSheet or showDropletModalBottomSheet fits touch-first sheets. Anchored panels keep native focus and dismissal, and clear glass popups need a scene or explicit source covering the trigger and panel.",
      ),
      CatalogReferenceSection(
        "Anchors and popup motion",
        "DropletMenuAnchor, DropletPopover and DropletPopupMenuButton choose an optical opening family with DropletPopupOpening.morph, grow or stretch, a preferred edge with DropletPopupSide.top or .bottom, optional matchWidth and alignmentOffset, and a source image or surrounding DropletScene for refraction. DropletSearchAnchor.bar shares a DropletSearchController with a local Widgets suggestions route; call closeView(selectedText) for a selection and closeView() for cancellation. Keep a MenuController in the builder to open or close, and provide a source that covers the actual native overlay.",
        code: "DropletMenuAnchor(\n  opening: DropletPopupOpening.grow,\n  preferredSide: DropletPopupSide.bottom,\n  builder: (context, controller, child) => DropletButton(\n    onPressed: controller.open,\n    child: const Text('More'),\n  ),\n  menuChildren: [\n    DropletMenuItemButton(onPressed: onRename, child: const Text('Rename')),\n    DropletSubmenuButton(\n      menuChildren: [\n        DropletMenuItemButton(onPressed: onMove, child: const Text('Archive')),\n      ],\n      child: const Text('Move to'),\n    ),\n  ],\n)",
      ),
      CatalogReferenceSection(
        "New motion and transitions",
        "Content motion uses DropletAnimatedCounter for numbers on ten-face drums (with optional follow direction), DropletAnimatedSwap for keyed children (letter-by-letter text or single-piece icons and widgets), DropletAnimatedReveal for detail disclosure, DropletAnimatedLens<T>.follow and DropletLensTarget<T> for a moving selection lens, and DropletCarousel.builder for lazy pages with optional autoplay and controller. Page and shape transitions use explicit sources: DropletAnimatedSweep (band fallback or .optical prepared wave), DropletAnimatedGather, DropletAnimatedMorph and DropletActionButton(sweep: ...) under DropletPageOpticsHost. Each respects reduced motion, DropletMotion.none and muted TickerMode; inspect Source and the component pages for the exact source-ownership and reset rules.",
        code: "DropletAnimatedSwap(\n  child: Text(\n    notifications ? 'On' : 'Off',\n    key: ValueKey(notifications),\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Editable workflows and shared state",
        "Install complete interactions as editable blocks: settings-card owns one normalized draft and save state, media-toolbar stays controlled by your player, checkout-confirmation formats an amount and resets on orderId/amount, and gallery-carousel builds lazy slides with captions and optional autoplay. Use DropletActionController as a ValueListenable when related inputs should disable during a save, and dispose any controller you create. Keep ownership clear: the package draws glass, Flutter controls own input and semantics, and your app owns persistence, routing and business state.",
      ),
      CatalogReferenceSection(
        "Fill the screen and pass the checklist",
        "Fill bounded columns and let long content scroll internally; stack or wrap panels on narrow screens and respect text scaling and RTL. Before shipping, check every item: one size per row, 8 px or more between independent buttons or use DropletButtonGroup, no clear glass on an empty flat panel, no glass card around a whole layout, disabled controls use null callbacks rather than opacity, all icon-only controls have labels, every value has text not colour alone, keyboard focus and dismissal work, reduced motion and high contrast work, and scene sources are invalidated when their pixels change.",
      ),
    ],
  ),
  "For AI agents": CatalogReferenceGuide(
    upstreamSlug: "ai",
    description: "Use machine-readable documentation, real Flutter demos and public exports.",
    sections: [
      CatalogReferenceSection(
        "Agent documentation",
        "Give your assistant the URL below. The plain-text index links to Markdown for all source-installable controls, with exact install commands and real Dart examples. No Flutter app or JavaScript is required to read it.",
        language: CatalogCodeLanguage.plain,
        code: "https://droplets.makerr.site/llms.txt",
        codeTitle: "Copy documentation URL",
      ),
      CatalogReferenceSection(
        "Sources of truth",
        "Start with the index, then inspect the actual Dart implementation and real Gallery demo for a component. This checkout also includes llms.txt and docs/public-api-snapshot.json. Use the Flutter API rather than guessed equivalents of React props; the package import and editable source installer are alternatives, so do not mix both for one control in the same app.",
      ),
      CatalogReferenceSection(
        "Run checks from the checkout",
        "From pkg/droplets_ui/example, run the snippet audit after editing displayed documentation. It validates every documented property name against the reviewed public API and analyzes every displayed Dart snippet; keep flutter analyze and flutter test green in the package and consuming app as well.",
        language: CatalogCodeLanguage.shell,
        code: "cd pkg/droplets_ui/example\ndart run tool/check_catalog_snippets.dart",
      ),
      CatalogReferenceSection(
        "A prompt that works",
        "Describe the intended action and which public control should own it; ask the agent to preserve native editing, focus and state and to check the real demo source.",
        language: CatalogCodeLanguage.plain,
        code: "Add a Deploy button using DropletActionButton from package:droplets_ui/droplets_ui.dart.\nShow Deploying and Deployed; retain the real async callback, accessible activation and reset semantics.\nPut it in a DropletScene if the button should refract the page background, and verify the behavior with the existing tests.",
      ),
      CatalogReferenceSection(
        "Customize through public APIs",
        "Adapt example labels, data and callbacks to the app. Use public material, motion, style, layout and source configuration; do not replace real refraction with a decorative blur or relax a test to obtain a pass. Respect the example's source ownership and dispose controllers and images you create.",
      ),
      CatalogReferenceSection(
        "Validation and scope",
        "Use flutter analyze and flutter test for package and example changes. Native shader and reference capture harnesses establish rendering evidence; docs/parity-matrix.md and docs/prd-gates.md record acceptance scope. Cross-renderer equivalence and target-device performance are not implied by a widget test or a single fallback frame.",
      ),
    ],
  ),
};
