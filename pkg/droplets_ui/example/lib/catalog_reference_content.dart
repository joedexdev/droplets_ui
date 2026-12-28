// Article content adapted from .research/original/src/docs/content.ts at
// 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 and audited against the public
// Flutter constructors. Reference motion describes the original design;
// limitations describe the scope of the port. Usage snippets assume ordinary
// app imports, caller-owned callbacks, state and controllers as applicable.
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

/// The ordinary import uses Flutter Widgets; legacy interoperability tests
/// have a Material dependency but consumers and gallery controls do not.
const catalogReferenceDependency =
    "dependencies:\n  droplets_ui:\n    path: /absolute/path/to/droplets_ui/pkg/droplets_ui";
const catalogReferenceInstall =
    "import 'package:flutter/widgets.dart';\nimport 'package:droplets_ui/droplets_ui.dart';";
const catalogReferencePackageNote =
    'The droplets_ui 0.2.0-dev.1 development prerelease requires '
    'Dart ^3.14.4 and Flutter >=3.50.4; its runtime dependencies are Flutter '
    'and intl. No Material UI package is required.';

const Map<String, CatalogReferenceContent> catalogReferenceContent = {
  "surface_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletMaterial",
    description: "Compare clear, frosted and hybrid glass.",
    useFor: [
      "Apply the same appearance across related controls with DropletThemeData.",
    ],
    notFor: ["Overriding renderer quality or enabling a GPU backend."],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Choose a visual preset independently of rendering quality.",
      ),
    ],
    usage: "DropletButton(material: DropletMaterial.hybrid, onPressed: onPlay, child: const Text(\"Hybrid\"))",
    properties: [
      CatalogReferenceProperty(
        "tint / blurSigma",
        "Inputs",
        "Choose a visual preset independently of rendering quality.",
      ),
    ],
    accessibility: [
      "Check text contrast over both bright and dark parts of the backdrop.",
    ],
    limitations: ["Colors and blur vary with the backdrop."],
  ),
  "animated_counter_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedCounter",
    description: "Roll a formatted number through each digit.",
    useFor: ["Show changing totals, quantities and scores."],
    notFor: ["Animating a paragraph or a complete form."],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Supply the number and an optional formatter.",
      ),
    ],
    usage: "DropletAnimatedCounter(value: 99)",
    properties: [
      CatalogReferenceProperty(
        "value / formatter",
        "Inputs",
        "Supply the number and an optional formatter.",
      ),
    ],
    accessibility: [
      "The formatted value is announced once. Avoid a live counter for a rapidly changing clock.",
    ],
    limitations: ["Use a localized formatter to display currency."],
  ),
  "animated_swap_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedSwap",
    description: "Transition between keyed children.",
    useFor: ["Exchange a keyed label, icon or custom child."],
    notFor: [
      "Changing continuously formatted numbers. Use Animated Counter for digits.",
    ],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Give each visual state a distinct key.",
      ),
    ],
    usage: "DropletAnimatedSwap(child: const Text(\"Play\"))",
    properties: [
      CatalogReferenceProperty(
        "child / duration",
        "Inputs",
        "Give each visual state a distinct key.",
      ),
    ],
    accessibility: [
      "The outgoing child cannot take focus or receive pointer events.",
    ],
    limitations: ["Keep the interactive target outside the swap."],
  ),
  "animated_reveal_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedReveal",
    description: "Reveal additional content inside a control.",
    useFor: ["Expand a label or disclose supporting information."],
    notFor: ["Keeping an invisible control in the focus order."],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Keep the parent button stable during the change.",
      ),
    ],
    usage:
        "DropletAnimatedReveal(visible: true, child: const Text(\"Library\"))",
    properties: [
      CatalogReferenceProperty(
        "visible / maintainState",
        "Inputs",
        "Keep the parent button stable during the change.",
      ),
    ],
    accessibility: [
      "Hidden children cannot take focus, even with maintainState enabled.",
    ],
    limitations: ["Retaining state keeps the hidden subtree allocated."],
  ),
  "animated_lens_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletAnimatedLens",
    description: "Follow a selected value across unequal targets.",
    useFor: ["Track an active filter in a row with uneven label widths."],
    notFor: [
      "Choosing a tab or handling gestures. Each target still needs an interactive control.",
    ],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Register each target once and update the selected value.",
      ),
    ],
    usage: "DropletAnimatedLens<int>.follow(value: 1, child: const DropletLensTarget<int>(value: 1, child: Text(\"One\")))",
    properties: [
      CatalogReferenceProperty(
        "value / child",
        "Inputs",
        "Register each target once and update the selected value.",
      ),
    ],
    accessibility: [
      "Expose selection on the underlying target and verify keyboard navigation in both directions.",
    ],
    limitations: [
      "Supply unique IDs and let the underlying controls handle input.",
    ],
  ),
  "settings_card_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletSettingsCard",
    description: "Edit a level, select a preset and save the draft.",
    useFor: ["Save one normalized setting and retry without losing edits."],
    notFor: [
      "Coordinating an entire multi-field form. Use a shared action controller for that.",
    ],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "The card owns the draft. Supply a save operation and listen to onCompleted.",
      ),
    ],
    usage: "DropletSettingsCard(onSave: (level) async => deploy())",
    properties: [
      CatalogReferenceProperty(
        "initialValue / onSave",
        "Inputs",
        "The card owns the draft. Supply a save operation and listen to onCompleted.",
      ),
    ],
    accessibility: [
      "Use Tab to reach the slider and arrow keys to adjust it. Saving temporarily locks both editors.",
    ],
    limitations: [
      "The preview simulates storage. Connect onSave to your own service.",
    ],
  ),
  "media_toolbar_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletMediaToolbar",
    description: "Group playback controls with an animated clock.",
    useFor: ["Control an existing player from a compact toolbar."],
    notFor: ["Loading media or managing audio sessions."],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Pass the current player position and handle seek requests.",
      ),
    ],
    usage: "DropletMediaToolbar(playing: false, position: Duration.zero, onPlayPause: onPlay, onSeek: (time) {})",
    properties: [
      CatalogReferenceProperty(
        "playing / position / onSeek",
        "Inputs",
        "Pass the current player position and handle seek requests.",
      ),
    ],
    accessibility: [
      "Use arrow keys in the button group. The play action announces the next command.",
    ],
    limitations: ["The example clock runs without audio."],
  ),
  "checkout_confirmation_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletCheckoutConfirmation",
    description: "Confirm a formatted total with a deliberate slide.",
    useFor: ["Collect deliberate confirmation before starting an order."],
    notFor: ["Processing a payment or validating an order total."],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Use minor currency units and provide a formatter and an order ID.",
      ),
    ],
    usage: "DropletCheckoutConfirmation(amount: 1250, formatter: (n) => n.toString(), onConfirm: (amount) async => deploy())",
    properties: [
      CatalogReferenceProperty(
        "amount / formatter / onConfirm",
        "Inputs",
        "Use minor currency units and provide a formatter and an order ID.",
      ),
    ],
    accessibility: [
      "Retain the accessible activation action for people who cannot drag.",
    ],
    limitations: [
      "The demo never charges a payment method. Validate the final amount on your server.",
    ],
  ),
  "gallery_carousel_demo": CatalogReferenceContent(
    upstreamSlug: null,
    apiName: "DropletGalleryCarousel",
    description: "Browse lazy slides with animated captions.",
    useFor: ["Browse lazy pages with captions and optional playback."],
    notFor: ["Automatically advancing mandatory steps in a form."],
    notes: [
      CatalogReferenceSection(
        "Composition",
        "Build slide content and its caption from the same index.",
      ),
    ],
    usage: "DropletGalleryCarousel(itemCount: 3, itemBuilder: (_, i) => Text(\"\$i\"), captionBuilder: (_, i) => Text(\"Slide \$i\"))",
    properties: [
      CatalogReferenceProperty(
        "itemCount / itemBuilder / captionBuilder",
        "Inputs",
        "Build slide content and its caption from the same index.",
      ),
    ],
    accessibility: [
      "Use Previous and Next to step through slides. Autoplay stays off under reduced motion.",
    ],
    limitations: ["Autoplay starts off. Keep captions useful without motion."],
  ),
  "press_demo": CatalogReferenceContent(
    upstreamSlug: "button",
    apiName: "DropletButton",
    description: "A clear or tinted glass button that swells under the pointer and bends a visible backdrop.",
    useFor: [
      "One immediate action, such as Play, Save, or a toolbar command.",
      "A navigation action or a clear button over imagery.",
    ],
    notFor: [
      "An asynchronous action whose result belongs on the button: use Action Button.",
      "Choosing a persistent option: use Tabs.",
      "Every action in a dense form.",
    ],
    notes: [
      CatalogReferenceSection(
        "Material and source",
        "The reference uses clear glass to bend surrounding color and tinted glass to carry a solid color. Put the Flutter control over a separately painted DropletScene when optical sampling is needed; use DropletMaterial.tinted for a flat background.",
      ),
      CatalogReferenceSection(
        "Shape, density and pull",
        "Use DropletButtonStyle to set the shape and minimum size. The reference heights are 32, 40, 48 and 64 px. Holding the reference button pulls it along a bounded rubber-band trajectory, then returns it; pull can be disabled.",
      ),
      CatalogReferenceSection(
        "Adjacent glass",
        "The upstream buttons begin to join when their gap is less than 6 px and form a bridge at closer distances. The shared-body toolbar is available through DropletButtonGroup.",
      ),
    ],
    usage: "DropletButton(\n  onPressed: onPlay,\n  size: DropletSize.large,\n  variant: DropletButtonVariant.prominent,\n  style: DropletButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24)),\n  child: const Text('Play'),\n)",
    properties: [
      CatalogReferenceProperty(
        "size / variant",
        "DropletSize? / DropletButtonVariant?",
        "Start with a preset. Use styleFrom for constant overrides and WidgetStateProperty for state-dependent fields. For a custom face, DropletActionTarget.builder passes the current states and a stable child to your builder.",
      ),
      CatalogReferenceProperty(
        "onPressed",
        "VoidCallback?",
        "Required; null disables the action.",
      ),
      CatalogReferenceProperty("child", "Widget", "Required visible content."),
      CatalogReferenceProperty(
        "style",
        "DropletButtonStyle?",
        "Shape, size and Flutter state styling.",
      ),
      CatalogReferenceProperty(
        "material / motion",
        "DropletMaterial? / DropletMotion?",
        "Optional optical and motion overrides.",
      ),
      CatalogReferenceProperty(
        "pull",
        "bool",
        "Defaults to true; allows bounded press-and-drag.",
      ),
      CatalogReferenceProperty(
        "onLongPress",
        "VoidCallback?",
        "Optional secondary gesture.",
      ),
      CatalogReferenceProperty(
        "semanticLabel",
        "String?",
        "Name the action, especially icon-only controls.",
      ),
    ],
    accessibility: [
      "Use a readable label or semanticLabel for icons.",
      "Native focus and keyboard activation remain available; do not duplicate the foreground in semantics.",
      "Respect reduced motion and provide sufficient contrast.",
    ],
    limitations: [
      "Use Navigator in onPressed for navigation; there is no React asChild prop. Ordinary callbacks do not expose the upstream promise pending contract. Exact neighboring independent-button cohesion is not established.",
    ],
  ),
  "action_demo": CatalogReferenceContent(
    upstreamSlug: "action-button",
    apiName: "DropletActionButton",
    description: "An asynchronous action whose separate arrow droplet joins the button and stays merged when the action succeeds.",
    useFor: [
      "A primary commit, such as deploy, publish or subscribe.",
      "An action whose pending and final result should be visible in the same control.",
    ],
    notFor: [
      "Instant commands or links: use Button.",
      "Reversible choices: use Tabs.",
      "Several competing primary actions on one screen.",
    ],
    notes: [
      CatalogReferenceSection(
        "The flow",
        "Idle: the icon is separate. Press: the neck joins the body. Pending: the merged control shows progress until work settles. Success: the check and result remain; failure restores the ability to retry.",
      ),
      CatalogReferenceSection(
        "Start over",
        "Change resetKey to reset the same instance or use resetAfter for a timed reset. Do not remount the button merely to reset it.",
      ),
      CatalogReferenceSection(
        "An action that turns the page",
        "The reference can gather the page while a request runs and release a wave on success. In Flutter, coordinate the explicit page source and Sweep separately; the callback alone does not activate Sweep.",
      ),
    ],
    usage: "DropletActionButton(\n  onPressed: deploy,\n  child: const Text('Deploy'),\n  onCompleted: showDeployed,\n  resetAfter: const Duration(seconds: 3),\n)",
    properties: [
      CatalogReferenceProperty(
        "onPressed",
        "Future<void> Function()?",
        "Required; asynchronous work, or null to disable.",
      ),
      CatalogReferenceProperty(
        "child / contentBuilder",
        "Widget / builder",
        "Content for each action phase.",
      ),
      CatalogReferenceProperty("icon", "Widget?", "Idle droplet content."),
      CatalogReferenceProperty(
        "resetKey / resetAfter",
        "Object? / Duration?",
        "Reset on changed token or after success.",
      ),
      CatalogReferenceProperty(
        "onStarted / onCompleted / onError",
        "Callbacks",
        "Observe work starting, completion or a failure with its original stack.",
      ),
      CatalogReferenceProperty(
        "material / motion / source / quality",
        "Optional optical configuration",
        "Set material, motion, explicit image source and quality.",
      ),
    ],
    accessibility: [
      "Name the action and keep pending and final text meaningful.",
      "Repeated activation is gated while pending or completed.",
      "Use text or a check as well as color to communicate success.",
    ],
    limitations: [
      "No sweep or onAction prop exists on this constructor; page coordination is explicit. Matched letter-by-letter transitions and full upstream motion are separate acceptance work.",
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
        "In the reference the flat selection lifts into clear glass, bends labels beneath it and settles flat again. Holding opens the lens and dragging previews a different option; releasing commits it.",
      ),
      CatalogReferenceSection(
        "Layout",
        "Use short labels, optionally icons with names. Keep a caller-owned value; disabled choices must remain unavailable.",
      ),
    ],
    usage: "DropletSlidingSegmentedControl<String>(\n  groupValue: period,\n  onValueChanged: onPeriodChanged,\n  children: const {\n    'day': Text('Day'),\n    'week': Text('Week'),\n    'month': Text('Month'),\n  },\n)",
    properties: [
      CatalogReferenceProperty(
        "children",
        "Map<T, Widget>",
        "Required mapping of typed values to content.",
      ),
      CatalogReferenceProperty(
        "groupValue",
        "T?",
        "Selected value, owned by the caller.",
      ),
      CatalogReferenceProperty(
        "onValueChanged",
        "ValueChanged<T?>?",
        "Required callback; null disables interaction.",
      ),
      CatalogReferenceProperty(
        "disabledChildren",
        "Set<T>",
        "Unavailable choices; defaults to empty.",
      ),
      CatalogReferenceProperty(
        "thumbColor / backgroundColor",
        "Color?",
        "Resting selection and track colors.",
      ),
      CatalogReferenceProperty(
        "padding",
        "EdgeInsetsGeometry",
        "Defaults to 4 on every side.",
      ),
      CatalogReferenceProperty(
        "material / motion / semanticLabel",
        "Optional overrides",
        "Lens material, motion and group name.",
      ),
    ],
    accessibility: [
      "Use the native radio traversal pattern and provide names for icon-only options.",
      "Selection should be perceivable independently of color.",
      "Reduced motion should avoid traveling lens animation.",
    ],
    limitations: [
      "Use this widget for the traveling segmented lens; DropletTabBar is a different public control. Exact phase and selected-text recoloring remain separate acceptance work.",
    ],
  ),
  "badge_demo": CatalogReferenceContent(
    upstreamSlug: "badge",
    apiName: "DropletBadge.marquee",
    description:
        "A compact glass badge with a short word moving under its lens.",
    useFor: [
      "One short word such as New or Beta.",
      "A small visual accent on a product, dock item or inline row.",
    ],
    notFor: [
      "Counts or important statuses that must be legible at a glance: use a static badge.",
      "Many animated badges in one view.",
    ],
    notes: [
      CatalogReferenceSection(
        "Behavior",
        "The reference scrolls a glyph strip beneath the rim and speeds it up while its anchor is hovered. Its 64 × 22 size fits a short word; leave longer status messages as plain text.",
      ),
      CatalogReferenceSection(
        "Tint, colors and placement",
        "Lower tint exposes more of a supplied backdrop; choose a contrasting text color and optional dot. A badge can sit in a line or on an anchored child.",
      ),
    ],
    usage: "const DropletBadge.marquee(\n  text: 'New',\n  width: 64,\n  height: 22,\n  tint: .82,\n)",
    properties: [
      CatalogReferenceProperty("text", "String", "Required short word."),
      CatalogReferenceProperty(
        "width / height",
        "double",
        "Defaults to 64 / 22 logical px.",
      ),
      CatalogReferenceProperty(
        "speed",
        "double",
        "Loops per second at rest; defaults to .4.",
      ),
      CatalogReferenceProperty("tint", "double", "0–1; defaults to .82."),
      CatalogReferenceProperty(
        "dotColor / backgroundColor / textColor",
        "Color?",
        "Optional palette.",
      ),
      CatalogReferenceProperty(
        "backdrop / backdropColor",
        "DropletImageSource? / Color?",
        "Local caller-supplied background or color.",
      ),
      CatalogReferenceProperty(
        "animate / hovered",
        "bool / bool?",
        "Animation enabled by default; optional hover override.",
      ),
      CatalogReferenceProperty(
        "child / semanticsLabel",
        "Widget? / String?",
        "Optional anchor and accessible name.",
      ),
    ],
    accessibility: [
      "The full string is announced once even if visually shortened.",
      "Reduced motion or animate: false gives centered static text.",
      "Use DropletBadge.count or static DropletBadge for important counts.",
    ],
    limitations: [
      "The marquee does not automatically capture arbitrary surrounding widgets. Exact low-tint rim and reflection parity are unestablished.",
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
      "Easily undone or immediate actions.",
      "A decision that needs an explanation before confirmation: use Dialog.",
    ],
    notes: [
      CatalogReferenceSection(
        "The flow",
        "The idle thumb is frosted; held glass bends the instruction and track, pulls a membrane and trails the fill. Releasing early returns it. A completed slide shows pending, then success or error; resetAfter can return it home.",
      ),
      CatalogReferenceSection(
        "Compact, bare and mirror",
        "The reference includes a compact track, a bare track where only the label bends, and a tall mirror variant where the held rim reflects nearby colors. Set height, fill and mirror explicitly for the corresponding Flutter configuration.",
      ),
      CatalogReferenceSection(
        "Confirmation policy",
        "The upstream confirms at the far end without waiting for release. Flutter makes endpoint and fast-flick behavior explicit opt-ins; keep the default threshold or choose the appropriate policy.",
      ),
    ],
    usage: "DropletSlideToConfirm(\n  onConfirm: stopAlarm,\n  child: const Text('Slide to stop'),\n  onCompleted: showStopped,\n  confirmOnReachEnd: true,\n  resetAfter: const Duration(seconds: 2),\n  height: 56,\n)",
    properties: [
      CatalogReferenceProperty(
        "onConfirm",
        "Future<void> Function()?",
        "Required deliberate action; null disables it.",
      ),
      CatalogReferenceProperty(
        "child / contentBuilder",
        "Widget / builder",
        "Instruction and async state content.",
      ),
      CatalogReferenceProperty(
        "threshold",
        "double",
        "Defaults to .9; release threshold.",
      ),
      CatalogReferenceProperty(
        "confirmOnReachEnd / confirmOnFastFlick",
        "bool",
        "Both default to false; opt into these confirmation gestures.",
      ),
      CatalogReferenceProperty(
        "height / fill / mirror",
        "double / bool / bool",
        "Defaults 56 / true / false.",
      ),
      CatalogReferenceProperty(
        "fillColor / trackColor / surfaceColor",
        "Color?",
        "Optional track, fill and surface colors.",
      ),
      CatalogReferenceProperty(
        "resetKey / resetAfter",
        "Object? / Duration?",
        "Reset the asynchronous control.",
      ),
      CatalogReferenceProperty(
        "material / motion / semanticLabel",
        "Optional overrides",
        "Optics, motion and accessible name.",
      ),
    ],
    accessibility: [
      "Provide an accessible instruction, keyboard operation and a non-gesture semantics action.",
      "Do not communicate confirmation by color alone.",
      "Keep vertical page scroll available and respect reduced motion.",
    ],
    limitations: [
      "Endpoint and fast-flick defaults differ from the upstream gesture; set them intentionally. Environmental mirror requires suitable sampled source and exact reference reflection is not established.",
    ],
  ),
  "card_demo": CatalogReferenceContent(
    upstreamSlug: "card",
    apiName: "DropletCard",
    description: "A stationary frosted surface for content, with a rim that bends the backdrop.",
    useFor: [
      "A small content surface, such as a weather widget, summary or now-playing card.",
      "One or two cards above visible color, imagery or movement.",
    ],
    notFor: [
      "Long text, forms or whole-page layout boxes.",
      "A flat empty backdrop or a single clickable action.",
    ],
    notes: [
      CatalogReferenceSection(
        "Radial glass",
        "The reference bends the image near its rim, then frosts and tints the picture; its face does not deform when pressed. The light and dark treatments differ, including the dark hairline.",
      ),
      CatalogReferenceSection(
        "Moving content",
        "Share a DropletScene and invalidate it when the background changes. DropletScene.painted lets a decorative painter update the background and all lenses together.",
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
        "shape",
        "ShapeBorder",
        "Rounded rectangle by default.",
      ),
      CatalogReferenceProperty(
        "margin",
        "EdgeInsetsGeometry?",
        "Outer spacing.",
      ),
      CatalogReferenceProperty(
        "material",
        "DropletMaterial?",
        "Override brightness-dependent reference material.",
      ),
      CatalogReferenceProperty(
        "source",
        "DropletImageSource?",
        "Explicit background image region.",
      ),
      CatalogReferenceProperty(
        "renderer / quality",
        "DropletRenderMode / DropletQuality?",
        "Renderer selection and quality override.",
      ),
      CatalogReferenceProperty("shadows", "bool", "Defaults to true."),
    ],
    accessibility: [
      "Keep foreground text readable in both themes.",
      "Use a Semantics label or heading when the content needs a name.",
      "Pause decorative moving backdrops for reduced motion.",
    ],
    limitations: [
      "No upstream live, blur or tint props exist directly on DropletCard. Configure the material and source; capture only owned background content.",
    ],
  ),
  "slider_demo": CatalogReferenceContent(
    upstreamSlug: "slider",
    apiName: "DropletSlider",
    description: "A single-value range control whose small thumb opens into a clear lens while held.",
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
        "The reference thumb is white at rest and expands to bend the filled and unfilled track under it while held. Release returns it to a smaller pill.",
      ),
      CatalogReferenceSection(
        "Controlled values",
        "Update value in onChanged; use divisions for discrete settings and native start/end callbacks for costly commits.",
      ),
    ],
    usage: "DropletSlider(\n  value: brightness,\n  onChanged: onBrightnessChanged,\n  min: 0,\n  max: 100,\n  divisions: 100,\n  label: '\$brightness%',\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "double / ValueChanged<double>?",
        "Required controlled value and callback.",
      ),
      CatalogReferenceProperty("min / max", "double", "Defaults 0 / 1."),
      CatalogReferenceProperty(
        "divisions / label",
        "int? / String?",
        "Optional steps and value label.",
      ),
      CatalogReferenceProperty(
        "onChangeStart / onChangeEnd",
        "ValueChanged<double>?",
        "Gesture lifecycle callbacks.",
      ),
      CatalogReferenceProperty(
        "activeColor / inactiveColor / thumbColor",
        "Color?",
        "Track and thumb colors.",
      ),
      CatalogReferenceProperty("trackHeight", "double", "Defaults to 12."),
      CatalogReferenceProperty(
        "semanticFormatterCallback",
        "SemanticFormatterCallback?",
        "Accessible formatting for the selected value.",
      ),
    ],
    accessibility: [
      "Keep native keyboard and value announcement behavior.",
      "Label the setting and use meaningful units.",
      "Null onChanged disables input.",
    ],
    limitations: [
      "The upstream export is named RangeSlider but has one thumb. Flutter's DropletRangeSlider is a separate two-thumb control. Matched trajectory and frost remain independent gates.",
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
      "More than two options: use Tabs.",
    ],
    notes: [
      CatalogReferenceSection(
        "Interaction",
        "Tap or drag to change the binary value. The reference knob is small and white at rest and widens while held; its on-track color can be customized.",
      ),
      CatalogReferenceSection(
        "Controlled state",
        "Update the value on the caller's side; keep null onChanged for an unavailable setting.",
      ),
    ],
    usage: "DropletSwitch(\n  value: notifications,\n  onChanged: onNotificationsChanged,\n  semanticLabel: 'Notifications',\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "bool / ValueChanged<bool>?",
        "Required controlled state and callback.",
      ),
      CatalogReferenceProperty(
        "activeColor / inactiveTrackColor",
        "Color?",
        "On and off track colors.",
      ),
      CatalogReferenceProperty("trackHeight", "double", "Defaults to 28."),
      CatalogReferenceProperty(
        "focusNode / autofocus",
        "FocusNode? / bool",
        "Optional native focus configuration.",
      ),
      CatalogReferenceProperty("semanticLabel", "String?", "Accessible name."),
      CatalogReferenceProperty(
        "material / motion",
        "DropletMaterial? / DropletMotion?",
        "Optional optics and motion.",
      ),
    ],
    accessibility: [
      "Name the setting; the current on/off state must be announced.",
      "Preserve keyboard activation and direction-aware dragging.",
      "Reduced motion should move directly between states.",
    ],
    limitations: [
      "There is no uncontrolled checked prop; the caller owns the value. Exact matched knob optics are a separate acceptance criterion.",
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
        "Unlike a held-only slider lens, the reference checkbox has a glass cap at rest. A drawn mark sits beneath the cap and the checked color belongs to the box.",
      ),
      CatalogReferenceSection(
        "Shape and mixed state",
        "Configure an OutlinedBorder for square or circular appearance. Flutter supports a controlled nullable value when tristate is true.",
      ),
    ],
    usage: "DropletCheckbox(\n  value: agreed,\n  onChanged: onAgreementChanged,\n  semanticLabel: 'Accept terms',\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "bool? / ValueChanged<bool?>?",
        "Required state and callback.",
      ),
      CatalogReferenceProperty(
        "tristate",
        "bool",
        "Defaults to false; permits null as mixed.",
      ),
      CatalogReferenceProperty(
        "shape / side",
        "OutlinedBorder / BorderSide?",
        "Box outline and optional border.",
      ),
      CatalogReferenceProperty(
        "activeColor / checkColor / fillColor",
        "Color? / Color? / WidgetStateProperty<Color?>?",
        "Checked, mark and state-dependent colors.",
      ),
      CatalogReferenceProperty(
        "boxSize / swell",
        "double",
        "Defaults to 22 / 1.18.",
      ),
      CatalogReferenceProperty(
        "isError / semanticLabel",
        "bool / String?",
        "Error indication and accessible name.",
      ),
      CatalogReferenceProperty(
        "material / motion",
        "DropletMaterial? / DropletMotion?",
        "Optional optical and motion overrides.",
      ),
    ],
    accessibility: [
      "Give each independent item its own name.",
      "Expose mixed state to accessibility when using tristate.",
      "Keep the hit target large enough even when the visual box is small.",
    ],
    limitations: [
      "Upstream color names and HTML form attributes do not transfer directly. Use Flutter Form state for submission.",
    ],
  ),
  "select_demo": CatalogReferenceContent(
    upstreamSlug: "select",
    apiName: "DropletDropdownMenu<T>",
    description: "A typed choice whose list stretches out of its trigger as a body of glass.",
    useFor: [
      "A short list of values that stays out of the way until requested.",
      "A form choice or a selected delivery method.",
    ],
    notFor: [
      "Two to five visible options: use Tabs.",
      "A binary setting or a list of commands.",
    ],
    notes: [
      CatalogReferenceSection(
        "Opening on a neck",
        "The reference list grows from the whole button, stretches a bridge, snaps and settles into frost while items arrive in order. The reference closes by reversing its recorded opening and can resume from an interrupted position.",
      ),
      CatalogReferenceSection(
        "Typed selection",
        "Use DropletDropdownMenuEntry<T> values, selectOnly: true for a choice without an editable field, and the onSelected callback. Keep source coverage around the actual menu bounds.",
      ),
    ],
    usage: "DropletDropdownMenu<String>(\n  selectOnly: true,\n  initialSelection: 'standard',\n  onSelected: onDeliverySelected,\n  dropdownMenuEntries: const [\n    DropletDropdownMenuEntry(value: 'standard', label: 'Standard'),\n    DropletDropdownMenuEntry(value: 'express', label: 'Express'),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "dropdownMenuEntries",
        "List<DropletDropdownMenuEntry<T>>",
        "Required typed choices, including disabled entries.",
      ),
      CatalogReferenceProperty(
        "initialSelection / onSelected",
        "T? / ValueChanged<T?>?",
        "Initial choice and native selection callback.",
      ),
      CatalogReferenceProperty(
        "selectOnly",
        "bool",
        "Defaults to false; true requests a non-editable choice.",
      ),
      CatalogReferenceProperty(
        "enabled / enableFilter / enableSearch",
        "bool",
        "Defaults true / false / true.",
      ),
      CatalogReferenceProperty(
        "label / hintText",
        "Widget? / String?",
        "Field name and placeholder.",
      ),
      CatalogReferenceProperty(
        "width / menuHeight",
        "double?",
        "Optional bounded layout.",
      ),
      CatalogReferenceProperty(
        "controller / focusNode / menuController",
        "Optional controllers",
        "Editing, focus and menu access.",
      ),
      CatalogReferenceProperty(
        "material / source",
        "DropletMaterial? / DropletImageSource?",
        "Optical styling and explicit backdrop.",
      ),
    ],
    accessibility: [
      "Name the control and allow native keyboard selection and dismissal.",
      "Disabled entries must be skipped and focus restored when appropriate.",
      "Keep the selection typed and expose it through native semantics.",
    ],
    limitations: [
      "initialSelection is not an upstream controlled value prop. Actual native placement and bounded source coverage determine optical availability; per-entry foreground exit parity is not claimed.",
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
      "Persistent mutually exclusive options: use Tabs.",
      "Unrelated commands or one action.",
    ],
    notes: [
      CatalogReferenceSection(
        "Together and apart",
        "The reference group itself is glass; its items are ordinary buttons within it. Nested groups keep separate bodies and lay them out with space.",
      ),
      CatalogReferenceSection(
        "An icon that reveals a word",
        "An item with a reveal label can grow on hover or keyboard focus. A separator distinguishes related actions; direction rotates the layout.",
      ),
      CatalogReferenceSection(
        "With a menu",
        "Use a menu trigger on one group item for overflow; the relevant leaf group supplies the optical anchor.",
      ),
    ],
    usage: "DropletButtonGroup(\n  semanticLabel: 'Transport',\n  children: [\n    const DropletButtonGroupText('Audio'),\n    DropletButtonGroupItem(\n      onPressed: onPlay,\n      semanticLabel: 'Play',\n      child: const Text('▶'),\n    ),\n    const DropletButtonGroupSeparator(),\n    DropletButtonGroupItem(\n      onPressed: onPause,\n      semanticLabel: 'Pause',\n      child: const Text('Ⅱ'),\n    ),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "children",
        "List<Widget>",
        "Combine actionable items, passive DropletButtonGroupText labels, separators and nested groups. Arrow keys skip passive labels.",
      ),
      CatalogReferenceProperty(
        "direction",
        "Axis",
        "Horizontal by default; vertical is supported.",
      ),
      CatalogReferenceProperty(
        "enabled / loop",
        "bool",
        "Both true by default; group activation and traversal.",
      ),
      CatalogReferenceProperty(
        "padding / spacing",
        "EdgeInsetsGeometry / double",
        "Defaults to 4 on each side and 8 logical px.",
      ),
      CatalogReferenceProperty("semanticLabel", "String?", "Toolbar name."),
      CatalogReferenceProperty(
        "DropletButtonGroupItem.onPressed / child",
        "VoidCallback? / Widget",
        "Individual command and content.",
      ),
      CatalogReferenceProperty(
        "DropletButtonGroupItem.reveal",
        "String?",
        "Optional revealed word.",
      ),
      CatalogReferenceProperty(
        "material / motion / source",
        "Optional overrides",
        "Shared body optics, motion and background.",
      ),
    ],
    accessibility: [
      "Name the toolbar and icon-only actions.",
      "Native group traversal uses arrow keys and orientation; preserve disabled behavior.",
      "Do not place separate glass buttons inside a shared body merely for decoration.",
    ],
    limitations: [
      "Nested independent groups do not merge their SDFs. Reference timing and all disabled-item focus parity need separate evidence.",
    ],
  ),
  "dropdown_demo": CatalogReferenceContent(
    upstreamSlug: "dropdown-menu",
    apiName: "DropletPopupMenuButton<T>",
    description: "A typed menu of commands which opens from a trigger or a shared button group.",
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
        "Opening",
        "The upstream supports a neck that stretches and snaps, or an unfolding surface over the trigger. The Flutter route owns native item selection and overlays; its optical path follows bounded source and route geometry.",
      ),
      CatalogReferenceSection(
        "Group transfer",
        "When the menu belongs to a leaf toolbar group, the shared body can supply its anchor. Keep other groups outside the transfer.",
      ),
    ],
    usage: "DropletPopupMenuButton<String>(\n  tooltip: 'Options',\n  onSelected: onAction,\n  itemBuilder: (context) => const [\n    DropletPopupMenuItem(value: 'rename', child: Text('Rename')),\n    DropletPopupMenuItem(value: 'duplicate', child: Text('Duplicate')),\n  ],\n  child: const Text('Options'),\n)",
    properties: [
      CatalogReferenceProperty(
        "itemBuilder",
        "List<DropletPopupMenuEntry<T>> Function(BuildContext)",
        "Required builder for native popup entries.",
      ),
      CatalogReferenceProperty(
        "onSelected / onCanceled / onOpened",
        "Callbacks",
        "Selection and route lifecycle.",
      ),
      CatalogReferenceProperty(
        "child / icon / tooltip",
        "Widget? / Widget? / String?",
        "Trigger content and accessible hint.",
      ),
      CatalogReferenceProperty(
        "initialValue",
        "T?",
        "Optional initially highlighted item.",
      ),
      CatalogReferenceProperty("enabled", "bool", "Defaults true."),
      CatalogReferenceProperty(
        "position / offset / constraints",
        "DropletPopupMenuPosition? / Offset / BoxConstraints?",
        "Native route placement.",
      ),
      CatalogReferenceProperty(
        "material / triggerShape / source",
        "Optical configuration",
        "Menu optics, trigger shape and supplied image.",
      ),
    ],
    accessibility: [
      "Use a name for an icon-only trigger.",
      "Keep native focus, keyboard selection and cancellation.",
      "Use descriptive command labels; mark unavailable actions disabled.",
    ],
    limitations: [
      "No public over/from React options exist; rely on native route placement. Exact per-entry translation, exit persistence and matched placement are not asserted.",
    ],
  ),
  "popover_demo": CatalogReferenceContent(
    upstreamSlug: "popover",
    apiName: "DropletPopover",
    description:
        "A small contextual surface that unfolds from its own control.",
    useFor: [
      "Reminder time, a color choice or a short contextual field.",
      "Content that belongs to a control and stays on the same screen.",
    ],
    notFor: [
      "A list of plain commands or a form selection.",
      "A modal task requiring a full-page pause.",
      "A hover-only tooltip.",
    ],
    notes: [
      CatalogReferenceSection(
        "Unfolding",
        "In the reference the label leaves, the surface grows out of the button and overshoots before corners settle; content moves with the glass and sharpens. Closing fades the content first and returns to the control.",
      ),
      CatalogReferenceSection(
        "Native surface",
        "Use a MenuController in the builder for opening and closing. Keep the panel bounded and the backdrop region large enough to cover the actual native placement.",
      ),
    ],
    usage: "DropletPopover(\n  builder: (context, controller, child) => DropletButton(\n    onPressed: controller.open,\n    child: const Text('Remind me'),\n  ),\n  content: const Text('Tomorrow morning'),\n)",
    properties: [
      CatalogReferenceProperty(
        "builder",
        "RawMenuAnchorChildBuilder",
        "Required trigger builder with native menu controller.",
      ),
      CatalogReferenceProperty("content", "Widget", "Required panel content."),
      CatalogReferenceProperty(
        "controller / childFocusNode",
        "MenuController? / FocusNode?",
        "Optional external control and focus.",
      ),
      CatalogReferenceProperty(
        "constraints / padding",
        "BoxConstraints / EdgeInsetsGeometry",
        "Defaults max width 320 and padding 16.",
      ),
      CatalogReferenceProperty("alignmentOffset", "Offset", "Defaults zero."),
      CatalogReferenceProperty(
        "onOpen / onClose",
        "VoidCallback?",
        "Lifecycle callbacks.",
      ),
      CatalogReferenceProperty(
        "material / source / semanticLabel",
        "Optional overrides",
        "Optical material, explicit backdrop and name.",
      ),
    ],
    accessibility: [
      "Name the trigger and provide a meaningful panel heading if needed.",
      "Provide a reachable way to close and preserve native outside-tap and keyboard dismissal.",
      "Do not treat a decorative overlay as the interactive content.",
    ],
    limitations: [
      "The Flutter anchored panel does not expose upstream modal, over or from props. Exact native placement, foreground motion and matched reference remain separate work.",
    ],
  ),
  "menu_demo": CatalogReferenceContent(
    upstreamSlug: "menu",
    apiName: "DropletMenuAnchor",
    description: "A structured anchored menu for grouped commands, options and nested submenus.",
    useFor: [
      "A menu with headings, checkable options, radio choices or submenus.",
      "A menu that needs contextual placement near a control.",
    ],
    notFor: [
      "A few plain commands: use Dropdown Menu.",
      "A chosen form value: use Select.",
      "A contextual note or field: use Popover.",
    ],
    notes: [
      CatalogReferenceSection(
        "Growing surface",
        "The reference button grows towards its panel, with the facing edge leading. Closing follows the same path and an interrupted close continues from the current geometry.",
      ),
      CatalogReferenceSection(
        "Options, groups and submenus",
        "Flutter uses Widgets-based DropletMenuItemButton and DropletSubmenuButton. Keep a caller-owned value for checkable settings, and use menu style for native alignment.",
      ),
      CatalogReferenceSection(
        "From a group",
        "A menu may originate from a leaf group; the source must cover the actual nested panel.",
      ),
    ],
    usage: "DropletMenuAnchor(\n  builder: (context, controller, child) => DropletButton(\n    onPressed: controller.open,\n    child: const Text('More'),\n  ),\n  menuChildren: [\n    DropletMenuItemButton(onPressed: onRename, child: const Text('Rename')),\n    DropletSubmenuButton(\n      menuChildren: [\n        DropletMenuItemButton(onPressed: onMove, child: const Text('Archive')),\n      ],\n      child: const Text('Move to'),\n    ),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "menuChildren",
        "List<Widget>",
        "Required native menu entries.",
      ),
      CatalogReferenceProperty(
        "builder / child",
        "RawMenuAnchorChildBuilder? / Widget?",
        "Trigger builder and optional child.",
      ),
      CatalogReferenceProperty(
        "controller / childFocusNode",
        "MenuController? / FocusNode?",
        "Native opening and focus.",
      ),
      CatalogReferenceProperty(
        "style / alignmentOffset",
        "DropletMenuStyle? / Offset",
        "Native layout and styling.",
      ),
      CatalogReferenceProperty(
        "onOpen / onClose",
        "VoidCallback?",
        "Lifecycle callbacks.",
      ),
      CatalogReferenceProperty(
        "shape / padding / material / source",
        "Optical and layout configuration",
        "Panel shape, padding, material and image source.",
      ),
      CatalogReferenceProperty(
        "semanticLabel",
        "String?",
        "Optional accessible name.",
      ),
    ],
    accessibility: [
      "Name triggers and all actionable items.",
      "Use native keyboard traversal and nested submenu navigation.",
      "Make checked state and shortcuts readable; avoid duplicate semantics.",
    ],
    limitations: [
      "React side, align and menu-item wrappers are not public Flutter props. Native route alignment and focus behavior remain authoritative; exact matched nested motion is not claimed.",
    ],
  ),
  "search_demo": CatalogReferenceContent(
    upstreamSlug: "search",
    apiName: "DropletSearchBar.layered",
    description: "A search field that looks through several kinds of content, buds into layer droplets and expands into results.",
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
        "The reference waits two seconds on an empty active field, then buds layer droplets from its end. Typing melts them back, completes a match and grows the results surface; clearing reverses the transition.",
      ),
      CatalogReferenceSection(
        "Layers",
        "Provide static items or an asynchronous provider per layer. Results from each provider arrive independently; a changed query cancels stale work. Selecting a droplet or chip narrows the search.",
      ),
      CatalogReferenceSection(
        "Source bounds",
        "The Flutter layered variant can sample an explicit image covering its maximum laid-out viewport or a published scene background; it retains native editing.",
      ),
    ],
    usage: "DropletSearchBar.layered(\n  layers: const [\n    DropletSearchLayer(\n      value: 'apps',\n      label: 'Apps',\n      icon: Text('▦'),\n      items: [DropletSearchItem(value: 'mail', label: 'Mail')],\n    ),\n  ],\n  onAction: (item, layer) => openResult(item.value),\n)",
    properties: [
      CatalogReferenceProperty(
        "layers",
        "List<DropletSearchLayer>",
        "Required named layers, each with value, label, icon and items or search.",
      ),
      CatalogReferenceProperty(
        "onAction",
        "FutureOr<void> Function(DropletSearchItem, DropletSearchLayer)?",
        "Run a selected result.",
      ),
      CatalogReferenceProperty(
        "controller / focusNode",
        "TextEditingController? / FocusNode?",
        "Native editor ownership.",
      ),
      CatalogReferenceProperty(
        "initialLayer / onLayerChanged",
        "String? / ValueChanged<String?>?",
        "Layer selection.",
      ),
      CatalogReferenceProperty(
        "layersAfter",
        "Duration",
        "Defaults to 2 seconds.",
      ),
      CatalogReferenceProperty(
        "limit / maxResultsHeight",
        "int / double",
        "Defaults 50 / 320.",
      ),
      CatalogReferenceProperty(
        "quick / motion / source",
        "bool / DropletMotion? / DropletImageSource?",
        "Optional pacing, motion and image source.",
      ),
      CatalogReferenceProperty(
        "onSearchError / onActionError",
        "Callbacks",
        "Observe provider or command errors.",
      ),
    ],
    accessibility: [
      "Name the field and layers; keep native editing and keyboard result navigation.",
      "Expose real result labels, including disabled results.",
      "Do not make a melted-away decorative droplet a focus target.",
    ],
    limitations: [
      "The ordinary DropletSearchBar is an editor, not the layered result surface. Only up to four droplets appear at idle when there is room; all layers remain searchable.",
    ],
  ),
  "input_demo": CatalogReferenceContent(
    upstreamSlug: "input",
    apiName: "DropletEditableText / DropletTextField / DropletTextFormField",
    description: "A frosted text field whose clear action buds out as text appears and returns when cleared.",
    useFor: [
      "Short names, email addresses, reference codes and ordinary form fields.",
      "Inputs with a fixed prefix, suffix or unit.",
    ],
    notFor: [
      "Searching across multiple layers: use Search.",
      "Choosing a known value: use Select.",
      "Large multiline writing surfaces.",
    ],
    notes: [
      CatalogReferenceSection(
        "Clear action",
        "The reference starts as one surface, then a clear droplet separates as text appears. Clearing retains the caret and lets the droplet melt back.",
      ),
      CatalogReferenceSection(
        "Validation",
        "The reference shakes a rejected field and lifts a temporary error pill while the real error remains accessible. Flutter uses its Form validator and native editing, with an optical feedback shell.",
      ),
      CatalogReferenceSection(
        "Editing and decorations",
        "DropletEditableText wraps a Flutter EditableText with a hint, leading widget and optional clear action. DropletTextField and DropletTextFormField accept DropletInputDecoration.",
      ),
    ],
    usage: "DropletTextFormField(\n  controller: emailController,\n  decoration: const DropletInputDecoration(labelText: 'Email'),\n  keyboardType: TextInputType.emailAddress,\n  clearable: true,\n  validator: validateEmail,\n)",
    properties: [
      CatalogReferenceProperty(
        "controller / focusNode",
        "TextEditingController? / FocusNode?",
        "Optional native editor and focus.",
      ),
      CatalogReferenceProperty(
        "decoration",
        "DropletInputDecoration?",
        "Labels, hints and other native decoration.",
      ),
      CatalogReferenceProperty(
        "clearable / clearLabel",
        "bool / String",
        "Enable and name the clear action.",
      ),
      CatalogReferenceProperty(
        "keyboardType / textInputAction",
        "TextInputType? / TextInputAction?",
        "Native keyboard configuration.",
      ),
      CatalogReferenceProperty(
        "onChanged",
        "ValueChanged<String>?",
        "Value callback.",
      ),
      CatalogReferenceProperty(
        "DropletTextFormField.validator / onSaved",
        "FormFieldValidator<String>? / FormFieldSetter<String>?",
        "Validation and form submission.",
      ),
      CatalogReferenceProperty(
        "DropletTextFormField.forceErrorText",
        "String?",
        "External error text.",
      ),
      CatalogReferenceProperty(
        "material / shape / source",
        "Optical configuration",
        "Material, outline and explicit image source.",
      ),
    ],
    accessibility: [
      "Name the field and make the clear action accessible.",
      "Keep validation errors available after visual feedback ends.",
      "Retain selection, input methods and readable error messages.",
    ],
    limitations: [
      "The upstream HTML validation and clear-press events are not Dart props. Use native Form validation; exact error-particle and timing parity is not asserted.",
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
      "Routine undoable actions that do not need interruption.",
    ],
    notes: [
      CatalogReferenceSection(
        "Inside the pane",
        "The reference rises from a slightly smaller size, overshoots and settles over a dim page. It uses stronger frost than a small Card.",
      ),
      CatalogReferenceSection(
        "Content and answers",
        "Use a clear title, brief message and concrete verbs for actions. Offer Cancel; reserve destructive prompts for meaningful consequences. Keep long content scrollable within the pane rather than clipping the optical rim.",
      ),
      CatalogReferenceSection(
        "Forms and typed results",
        "Use a native Form inside DropletDialog or DropletAlertDialog. Close via Navigator.pop with a typed result. For a question that should not dismiss outside, explicitly set barrierDismissible: false.",
      ),
    ],
    usage: "final confirmed = await showDropletDialog<bool>(\n  context: context,\n  barrierDismissible: false,\n  builder: (dialogContext) => DropletAlertDialog(\n    title: const Text('Delete draft?'),\n    content: const Text('This cannot be undone.'),\n    actions: [\n      DropletDialogAction(\n        onPressed: () => Navigator.pop(dialogContext, false),\n        child: const Text('Cancel'),\n      ),\n      DropletButton(\n        onPressed: () => Navigator.pop(dialogContext, true),\n        child: const Text('Delete'),\n      ),\n    ],\n  ),\n);",
    properties: [
      CatalogReferenceProperty(
        "showDropletDialog.context / builder",
        "BuildContext / WidgetBuilder",
        "Required native route context and pane builder.",
      ),
      CatalogReferenceProperty(
        "barrierDismissible / barrierColor",
        "bool / Color?",
        "Dismiss outside and optional dim color; dismissal defaults true.",
      ),
      CatalogReferenceProperty(
        "useSafeArea / useRootNavigator",
        "bool",
        "Both default true.",
      ),
      CatalogReferenceProperty(
        "requestFocus / traversalEdgeBehavior",
        "bool? / TraversalEdgeBehavior?",
        "Native focus and traversal policy.",
      ),
      CatalogReferenceProperty(
        "animationStyle",
        "AnimationStyle?",
        "Override native route animation.",
      ),
      CatalogReferenceProperty(
        "DropletDialog.child",
        "Widget?",
        "Custom pane content.",
      ),
      CatalogReferenceProperty(
        "DropletAlertDialog.title / content / actions",
        "Widget? / Widget? / List<Widget>?",
        "Alert-style layout.",
      ),
      CatalogReferenceProperty(
        "material / source",
        "DropletMaterial? / DropletImageSource?",
        "Optional explicit pane optics.",
      ),
    ],
    accessibility: [
      "Give a dialog a meaningful title; keep keyboard focus inside the modal route.",
      "Use concrete actions and a clear cancellation path.",
      "Return focus appropriately and respect reduced motion.",
    ],
    limitations: [
      "The upstream inline/frame and createConfirm APIs are not exposed by showDropletDialog. Use a native route or the appropriate bounded layout; no parity claim for inline or all alert motion.",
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
      "Views where a selection must always stay visible: use Tabs.",
      "Commands, form choices or essential content that everyone must read.",
    ],
    notes: [
      CatalogReferenceSection(
        "Pills",
        "The reference grows width and height together while neighboring pills make room, then reveals the content. Previous, next and close controls step through cards.",
      ),
      CatalogReferenceSection(
        "Tiles",
        "Closed tiles touch as a block; when one opens, it separates and its corners round. Neighbors make room and the answer fades into view.",
      ),
      CatalogReferenceSection(
        "Open values",
        "Use a Set<T> for controlled open items or initialValue for local state. multiple allows several; collapsible controls whether the last one can close.",
      ),
    ],
    usage: "DropletAccordion<String>(\n  variant: DropletAccordionVariant.tiles,\n  items: const [\n    DropletAccordionItem(\n      value: 'delivery',\n      title: Text('Delivery'),\n      content: Text('Ships tomorrow.'),\n    ),\n  ],\n)",
    properties: [
      CatalogReferenceProperty(
        "items",
        "List<DropletAccordionItem<T>>",
        "Required typed items with title, content and enabled state.",
      ),
      CatalogReferenceProperty(
        "value / initialValue",
        "Set<T>? / Set<T>",
        "Controlled open set or initial local open set.",
      ),
      CatalogReferenceProperty(
        "onValueChanged",
        "ValueChanged<Set<T>>?",
        "Reports changed open values.",
      ),
      CatalogReferenceProperty(
        "variant",
        "DropletAccordionVariant",
        "Defaults pills; tiles also available.",
      ),
      CatalogReferenceProperty(
        "multiple / collapsible",
        "bool",
        "Defaults false / true.",
      ),
      CatalogReferenceProperty(
        "maintainState / showControls",
        "bool",
        "Defaults false / true.",
      ),
      CatalogReferenceProperty(
        "bounce / quick / maxCardWidth",
        "bool / bool / double",
        "Defaults true / false / 400.",
      ),
      CatalogReferenceProperty(
        "material / motion / semanticLabel",
        "Optional overrides",
        "Glass, motion and group name.",
      ),
    ],
    accessibility: [
      "Expose meaningful header names and expanded/collapsed state.",
      "Keep closed content out of focus and semantics.",
      "Ensure previous, next and close actions are accessible and respect disabled items.",
    ],
    limitations: [
      "Browser find-in-page and hiddenUntilFound are not Flutter props. maintainState is a Flutter widget-state option, not an HTML crawler guarantee.",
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
        "Arrival and stack",
        "The reference gathers the page toward the arriving notification, then releases a ripple. The newest item stands in front and the stack can open into a list.",
      ),
      CatalogReferenceSection(
        "Types and promises",
        "Flutter callers choose a title, icon, description and action. Use the handle returned by show to replace a loading toast in place when a future completes.",
      ),
      CatalogReferenceSection(
        "Placement and scope",
        "Mount one scope around its actual finite page. Set side and align for placement; gather can be disabled for frequent notices.",
      ),
    ],
    usage: "DropletToastScope(\n  child: Builder(\n    builder: (context) => DropletButton(\n      onPressed: () => DropletToastScope.of(context).show(\n        const DropletToast(title: Text('Saved')),\n      ),\n      child: const Text('Notify'),\n    ),\n  ),\n)",
    properties: [
      CatalogReferenceProperty(
        "DropletToastScope.child / controller",
        "Widget / DropletToastController?",
        "Required bounded content; optional stack owner.",
      ),
      CatalogReferenceProperty(
        "side / align",
        "DropletToastSide / DropletToastAlign",
        "Defaults top / end.",
      ),
      CatalogReferenceProperty(
        "maxVisible / width / offset",
        "int / double / double",
        "Defaults 3 / 360 / 16.",
      ),
      CatalogReferenceProperty(
        "expanded / gather",
        "bool",
        "Defaults false / true.",
      ),
      CatalogReferenceProperty(
        "DropletToast.title / description / icon",
        "Widget / builder / Widget?",
        "Notification content.",
      ),
      CatalogReferenceProperty(
        "DropletToast.action / duration / persist",
        "SnackBarAction? / Duration / bool?",
        "Optional action; duration defaults 4 seconds; persistence override.",
      ),
      CatalogReferenceProperty(
        "DropletToastHandle.replace / close",
        "Methods",
        "Update in place or dismiss an existing notification.",
      ),
    ],
    accessibility: [
      "Use short messages without moving focus unnecessarily.",
      "Provide enough time or persist an actionable message.",
      "Name notification controls and avoid frequent decorative movement.",
    ],
    limitations: [
      "No global toast.success or toast.promise methods; use the explicit scope, handle and caller-owned future. Native notification behavior does not guarantee upstream screen-reader or stacking timing parity.",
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
        "The reference rotates rows around a drum, slows a flick by friction and settles without bounce. The band is a flat fill, not optical glass; a sharp copy of the selected row is visible.",
      ),
      CatalogReferenceSection(
        "Locale and bounds",
        "Use a DateTime value and caller-owned callback. Choose date, time or both, with minute intervals and minimum/maximum dates; configure the 24-hour format or let the inherited locale decide.",
      ),
    ],
    usage: "DropletDateReel(\n  value: appointment,\n  onChanged: onAppointmentChanged,\n  mode: DropletDateReelMode.dateAndTime,\n  minuteInterval: 5,\n)",
    properties: [
      CatalogReferenceProperty(
        "value / onChanged",
        "DateTime / ValueChanged<DateTime>?",
        "Required controlled date/time and callback.",
      ),
      CatalogReferenceProperty(
        "mode",
        "DropletDateReelMode",
        "Defaults dateAndTime; date and time also available.",
      ),
      CatalogReferenceProperty(
        "minimumDate / maximumDate",
        "DateTime?",
        "Optional inclusive bounds.",
      ),
      CatalogReferenceProperty(
        "minuteInterval",
        "int",
        "Defaults 1; use a supported interval.",
      ),
      CatalogReferenceProperty(
        "use24HourFormat / dateOrder",
        "bool? / DropletDateOrder?",
        "Clock and date segment arrangement.",
      ),
      CatalogReferenceProperty(
        "itemExtent / selectionColor",
        "double / Color?",
        "Defaults 36 logical px; optional flat-band color.",
      ),
      CatalogReferenceProperty(
        "semanticsLabel / fieldLabels",
        "String? / Map<DropletDateReelField, String>",
        "Group and segment labels.",
      ),
    ],
    accessibility: [
      "Each wheel needs a unit name and current value.",
      "Keep keyboard and touch selection available.",
      "Respect reduced motion and localized segment labels.",
    ],
    limitations: [
      "Flutter uses DateTime rather than upstream ISO strings. Exact digit-entry parity, cyclic trajectory and entrance motion are not claimed.",
    ],
  ),
  "optical_page_demo": CatalogReferenceContent(
    upstreamSlug: "sweep",
    apiName: "DropletSweepSurface / PageSweepController",
    description: "A page turn under a wave of color that bends and blurs old and new page pixels.",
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
        "The turn",
        "The reference page gathers toward the source of the wave while work runs, receives a strike when it settles and changes under the moving front. A side-to-side front or centered ring releases the page.",
      ),
      CatalogReferenceSection(
        "Direction and colors",
        "The reference supports top, bottom, left, right and center; four colors move from deep to pale through its front. Flutter PageWaveField defines the real geometry and DropletSweepSurface accepts referencePalette or four colors.",
      ),
      CatalogReferenceSection(
        "Explicit source ownership",
        "Prepare real matching old and new page snapshots, coordinate PageSweepController and elapsed time, and release the image lease when finished. The new page is the live child; gate input while old pixels still cover it.",
      ),
      CatalogReferenceSection(
        "A turn of its own",
        "Use a suitable caller-owned transition and motion configuration. If capture or shader rendering is unavailable, continue the navigation normally.",
      ),
    ],
    usage: "DropletSweepSurface(\n  field: waveField,\n  textures: preparedTextures,\n  elapsed: elapsed,\n  referencePalette: true,\n  child: nextPage,\n)",
    properties: [
      CatalogReferenceProperty(
        "field",
        "PageWaveField",
        "Required wave geometry.",
      ),
      CatalogReferenceProperty(
        "textures",
        "PageSweepTextures?",
        "Required argument; prepared old/new snapshot lease or null.",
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
        "bool",
        "Defaults true / false; releaseOld ends old-page use.",
      ),
      CatalogReferenceProperty(
        "referencePalette / palette",
        "bool / List<Color>?",
        "Reference colors or four caller colors.",
      ),
      CatalogReferenceProperty(
        "bandColor",
        "Color?",
        "Explicit single tint selects legacy band path.",
      ),
      CatalogReferenceProperty(
        "motion",
        "DropletMotion?",
        "Optional motion override.",
      ),
    ],
    accessibility: [
      "Keep the overlay passive in pointer, focus and semantics.",
      "Gate new-page input while old pixels obscure it.",
      "Navigate normally for reduced motion or unsupported rendering.",
    ],
    limitations: [
      "The upstream sweepPage and pullPage functions are not Dart exports. Flutter has no automatic route capture; the caller must prepare sources and coordinate navigation. The usage excerpt assumes prepared matching wave geometry, textures and elapsed state.",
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
      "A single value: use Slider.",
      "Exact bounds that are more conveniently typed.",
    ],
    notes: [
      CatalogReferenceSection(
        "Two lenses",
        "The Flutter control retains one interval texture with a lens for each thumb. Native thumb arbitration chooses the correct endpoint during overlap.",
      ),
      CatalogReferenceSection(
        "Controlled interval",
        "Use DropletRangeValues and update the caller state on each change. Optional divisions and DropletRangeLabels describe the two endpoints.",
      ),
    ],
    usage: "DropletRangeSlider(\n  values: priceRange,\n  min: 0,\n  max: 1000,\n  divisions: 20,\n  onChanged: onPriceRangeChanged,\n)",
    properties: [
      CatalogReferenceProperty(
        "values / onChanged",
        "DropletRangeValues / ValueChanged<DropletRangeValues>?",
        "Required controlled interval and callback.",
      ),
      CatalogReferenceProperty("min / max", "double", "Defaults 0 / 1."),
      CatalogReferenceProperty(
        "divisions / labels",
        "int? / DropletRangeLabels?",
        "Optional step count and endpoint labels.",
      ),
      CatalogReferenceProperty(
        "onChangeStart / onChangeEnd",
        "ValueChanged<DropletRangeValues>?",
        "Native gesture callbacks.",
      ),
      CatalogReferenceProperty(
        "activeColor / inactiveColor",
        "Color?",
        "Selected interval and surrounding track.",
      ),
      CatalogReferenceProperty(
        "trackHeight / padding",
        "double / EdgeInsetsGeometry?",
        "Defaults 12 and optional padding.",
      ),
      CatalogReferenceProperty(
        "semanticFormatterCallback",
        "SemanticFormatterCallback?",
        "Accessible value formatter.",
      ),
      CatalogReferenceProperty(
        "material / motion",
        "DropletMaterial? / DropletMotion?",
        "Optional optics and motion.",
      ),
    ],
    accessibility: [
      "Retain native thumb selection, keyboard behavior, directionality and endpoint semantics.",
      "Provide meaningful unit formatting and labels.",
      "Disable with null onChanged.",
    ],
    limitations: [
      "Flutter-specific addition: the upstream article named Slider describes a single-thumb control, so there is no separate canonical two-thumb reference page.",
    ],
  ),
};

const Map<String, CatalogReferenceGuide> catalogReferenceGuides = {
  "Introduction": CatalogReferenceGuide(
    upstreamSlug: "introduction",
    description: "Flutter-first glass surfaces, motion and familiar controls.",
    sections: [
      CatalogReferenceSection(
        "How it works",
        "Each component has a distinct job: press, merge, travel, flow, drag, hold, share, slide, flip, tick, stretch, open, unfold, grow, find, type, rise, expand, arrive, spin or turn. The reference combines a common optical model with control-specific rendering and native input behavior. In Flutter, surfaces sample explicit images or published scene pixels, while controls retain their native behavior.",
      ),
      CatalogReferenceSection(
        "Render with the right source",
        "Use DropletImageSource for an image you own. Share a DropletScene for a widget background. The GitHub preview adds regionalCapture for small lenses over changing content. Keep full capture for a static background when lenses travel widely.",
        code: "DropletScene(\n  background: const ColoredBox(color: Color(0xffececee)),\n  child: Center(\n    child: DropletButton(\n      onPressed: onPlay,\n      child: const Text('Play'),\n    ),\n  ),\n)",
      ),
      CatalogReferenceSection(
        "Support and reduced motion",
        "Rendering depends on actual shader and source capabilities. A readable, interactive fallback must remain available if optical rendering cannot run. Respect MediaQuery motion preferences and pause decorative motion when unnecessary.",
      ),
      CatalogReferenceSection(
        "The one rule",
        "Customize through the public material, motion, style and source APIs. Keep the measured shader constants and motion curves intact unless evidence supports a deliberate engine change.",
      ),
      CatalogReferenceSection(
        "Source and release status",
        "This catalog documents the development prerelease and its local working-tree Gallery. The pinned reference and native test evidence establish scoped results; full RC1 parity and performance are not implied.",
      ),
    ],
  ),
  "Installation": CatalogReferenceGuide(
    upstreamSlug: "installation",
    description: "Import the package, or install selected widgets as editable Dart source.",
    sections: [
      CatalogReferenceSection("Requirements", catalogReferencePackageNote),
      CatalogReferenceSection(
        "Add the package",
        "For this source preview set the path to the local checkout and run flutter pub get.",
        language: CatalogCodeLanguage.yaml,
        code: catalogReferenceDependency,
      ),
      CatalogReferenceSection(
        "Use a control",
        "Import the public library. The runtime shader assets are declared by the package, so do not copy the original WebGL renderer.",
        code:
            "$catalogReferenceInstall\n\nDropletButton(\n  onPressed: onStart,\n  child: const Text('Get started'),\n)",
      ),
      CatalogReferenceSection(
        "Install the source CLI (optional)",
        "Prefer to edit a widget directly? Install the matching source CLI once and follow Dart’s PATH hint if needed. This is an alternative to the package import, not a required step.",
        language: CatalogCodeLanguage.shell,
        code:
            r'dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"',
      ),
      CatalogReferenceSection(
        "Add editable widgets",
        "Run this in your Flutter app. Each component page shows its own copyable droplet add command. The installer writes editable Dart source, sets up any required shaders or dependencies, and prints the import for your actual app name. Existing local edits are kept.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add button date-reel",
      ),
      CatalogReferenceSection(
        "Read and copy real source",
        "Open a component and choose Source. The Code tab highlights the actual demo file in light or dark mode; Copy source copies the original text. Syntax highlighting is part of the gallery, not your app’s controls.",
      ),
      CatalogReferenceSection(
        "Dark mode",
        "Use inherited DropletBrightness for foreground contrast and DropletThemeData for optical and motion overrides. Give clear surfaces a visible owned backdrop.",
        code: "DropletTheme(\n  data: const DropletThemeData(material: DropletMaterial.clear),\n  child: yourScreen,\n)",
      ),
      CatalogReferenceSection(
        "Run the documentation",
        "From the repository root, launch the ordinary example on macOS. Its starting screen is this documentation gallery.",
        language: CatalogCodeLanguage.shell,
        code:
            "cd pkg/droplets_ui/example\nflutter run -d macos -t lib/main.dart",
      ),
    ],
  ),
  "Source CLI": CatalogReferenceGuide(
    upstreamSlug: "source-cli",
    description: "Own a component’s editable Flutter source instead of importing the package.",
    sections: [
      CatalogReferenceSection(
        "Install once",
        "Install the matching development prerelease. For a working-tree development build, use a local package descriptor instead.",
        language: CatalogCodeLanguage.shell,
        code:
            r'dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"',
      ),
      CatalogReferenceSection(
        "Choose a component",
        "From your app, inspect the local registry. Every component and variant page has a copyable command beside Source. The demo’s Code tab displays the actual gallery file, not the contents of the installer.",
        language: CatalogCodeLanguage.shell,
        code: "droplet list",
      ),
      CatalogReferenceSection(
        "Install editable source",
        "The installer copies the editable controls and registers their shaders. Use the imports it prints for your app (for example, package:my_app/ui/droplet/button.dart). The Code tab shows the running example using normal package imports; its Gallery-only stage, layout and artwork are browsable there, not copied by the CLI. There is no manual shader step; running the same command again preserves your edits or reports a conflict.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add button date-reel",
      ),
      CatalogReferenceSection(
        "Run an editable block",
        "Install a settings workflow and a separate demo entry point. The app supplies persistence. A block shares its dependencies with other installed components.",
        language: CatalogCodeLanguage.shell,
        code: "droplet list --type block\ndroplet add settings-card --example\nflutter run -t lib/ui/droplet/examples/settings_card.dart",
      ),
      CatalogReferenceSection(
        "Preview or compare changes",
        "Inspect the planned writes or compare the installed sources before updating. These commands do not edit your component.",
        language: CatalogCodeLanguage.shell,
        code: "droplet add button --dry-run\ndroplet diff button",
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
        "MIT-licensed published library. Gather field/shader and Sweep timing are credited in the original source; Toast and Action Button use related page effects. Official historical npm MIT notices were verified and retained. Exact website-demo lineage is still under provenance review.",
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
        "The upstream input source credits the studio contact form for the error shake and pill choreography. The earlier private Flutter port followed that choreography; current validation motion was independently redesigned from functional requirements as a native Flutter nudge and readable error-pill transition. The contact site remains credited as a historical visual reference, not redistributed source.",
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
        "Gallery-only typeface, SIL Open Font License 1.1. Its exact font/license bytes are retained in the Gallery, not the runtime package.",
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
        "Reviewed as separate performance/architecture references only, not represented as bundled or authorized code reuse. Pinned research manifest records Flutter Liquid Glass renderer (Apache-2.0), g1455, Liquid Glass Widgets, Liquidum and Liquid Glass Easy (MIT).",
        language: CatalogCodeLanguage.plain,
        codeTitle: "Source links",
        code: "https://github.com/whynotmake-it/flutter_liquid_glass\nhttps://github.com/PlugFox/g1455\nhttps://github.com/sdegenaar/liquid_glass_widgets\nhttps://github.com/mohamedalsamrai/liquidum\nhttps://github.com/AhmeedGamil/liquid_glass_easy",
      ),
      CatalogReferenceSection(
        "Original code and distribution",
        "Original Droplets UI and CLI project code: MIT, copyright 2026 Youssef Dawoud. See LICENSE and NOTICE.md for full legal terms and exact original authors. Unverified provenance is explicitly marked; publication and affiliation are not implied.",
      ),
    ],
  ),
  "Building a screen": CatalogReferenceGuide(
    upstreamSlug: "layout",
    description: "Compose many controls using ordinary Flutter layout, density and caller-owned state.",
    sections: [
      CatalogReferenceSection(
        "Glass on the controls, plain panels",
        "Keep sidebars, inspectors and layout grids plain. DropletCard is a bounded content surface over color or imagery. Reserve one DropletActionButton for the screen's primary async commit.",
      ),
      CatalogReferenceSection(
        "Give glass something to bend",
        "Use an actual image, gradient, text or separately painted scene. Flat backgrounds may need tinted material. Keep backdrop pixels separate from the effect and use a stable scene controller.",
      ),
      CatalogReferenceSection(
        "One height per row",
        "The reference uses 40 or 48 px rows, with 32/40/48/64 button densities. Choose compatible Flutter constraints and ButtonStyle minimum sizes; do not scale rendered glass or shrink accessible hit targets.",
      ),
      CatalogReferenceSection(
        "Icons for actions, words for choices",
        "Name icon-only transport and editing actions. Use readable short words for tabs, choices and the main action. A null callback marks an unavailable command.",
      ),
      CatalogReferenceSection(
        "Group with space, on one scale",
        "Start with 8 logical px between independent controls, 12 between rows and 16 inside panels; use your app's spacing tokens. Place related commands inside one DropletButtonGroup.",
      ),
      CatalogReferenceSection(
        "Fill the screen",
        "Use Expanded in bounded Flex layouts and let long content scroll internally. Stack or wrap panels on narrow screens. Keep text legible.",
      ),
      CatalogReferenceSection(
        "One word in a badge",
        "A reference marquee is about 64 × 22; keep it to one short word. Use static text or DropletBadge.count for important counts.",
        code: "const DropletBadge.marquee(text: 'New', width: 64, height: 22)",
      ),
      CatalogReferenceSection(
        "Pick the surface by what it holds",
        "Use Select for typed choices, Dropdown Menu for plain commands, Menu for structure and submenus, Popover for contextual content and Dialog for modal tasks.",
      ),
      CatalogReferenceSection(
        "Share the backdrop carefully",
        "Keep the DropletSceneController stable and dispose it with the owning widget. Invalidate pixels on actual source changes or geometry alone on retained movement. Scope background pixels separately from the effect; do not capture arbitrary protected or externally composed content.",
      ),
      CatalogReferenceSection(
        "Check what you built",
        "Verify disabled controls, keyboard, focus, text scaling, RTL, reduced motion, source visibility and small-screen layout. Keep a native rendering witness before making optical claims.",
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
        "Choose the component from the index, then inspect its Dart implementation and real Gallery usage. Use the Flutter API, not guessed equivalents of React props. The public package import and editable source installer are alternatives.",
      ),
      CatalogReferenceSection(
        "A prompt that works",
        "Describe the intended action and which public control should be used; ask the agent to preserve native editing, focus and state.",
        language: CatalogCodeLanguage.plain,
        code: "Add a Deploy button using DropletActionButton from package:droplets_ui/droplets_ui.dart.\nShow Deploying and Deployed; retain the real async callback, accessible activation and reset semantics.\nVerify the behavior and the native optical path using the existing tests.",
      ),
      CatalogReferenceSection(
        "Customize through public APIs",
        "Adapt example labels, data and callbacks to the app. Use public material, motion and style configuration. Do not replace real refraction with a decorative blur or relax a gate to obtain a pass.",
      ),
      CatalogReferenceSection(
        "Validation",
        "Use flutter analyze and flutter test for appropriate package and example changes. Native shader and reference capture harnesses establish rendering evidence; docs/parity-matrix.md and docs/prd-gates.md record acceptance scope.",
      ),
    ],
  ),
};
