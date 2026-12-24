import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// SearchController, route lifecycle and async suggestions are provided by
/// native SearchAnchor. A passive liquid surface backs the anchor, while
/// the native search route retains its own readable Material background.
/// This does not claim identity-continuous optical morphing into that route.
class LiquidSearchAnchor extends StatelessWidget {
  const LiquidSearchAnchor({
    super.key,
    required this.builder,
    required this.suggestionsBuilder,
    this.searchController,
    this.isFullScreen,
    this.viewBuilder,
    this.viewLeading,
    this.viewTrailing,
    this.viewHintText,
    this.viewBackgroundColor,
    this.viewElevation,
    this.viewShape,
    this.viewConstraints,
    this.viewPadding,
    this.shrinkWrap,
    this.viewOnChanged,
    this.viewOnSubmitted,
    this.viewOnOpen,
    this.viewOnClose,
    this.textInputAction,
    this.keyboardType,
    this.enabled = true,
    this.enableTapHandling = true,
    this.material,
    this.shape = const StadiumBorder(),
  });

  /// Familiar search bar anchor, using the same SearchController as its view.
  factory LiquidSearchAnchor.bar({
    Key? key,
    required SuggestionsBuilder suggestionsBuilder,
    SearchController? searchController,
    String? barHintText,
    String? viewHintText,
    bool? isFullScreen,
    BoxConstraints? viewConstraints,
    bool enabled = true,
    VoidCallback? viewOnOpen,
    VoidCallback? viewOnClose,
    ValueChanged<String>? viewOnSubmitted,
    LiquidMaterial? material,
  }) => LiquidSearchAnchor(
    key: key,
    suggestionsBuilder: suggestionsBuilder,
    searchController: searchController,
    isFullScreen: isFullScreen,
    viewHintText: viewHintText ?? barHintText,
    viewConstraints: viewConstraints,
    enabled: enabled,
    enableTapHandling: false,
    viewOnOpen: viewOnOpen,
    viewOnClose: viewOnClose,
    viewOnSubmitted: viewOnSubmitted,
    material: material,
    builder: (context, controller) => SearchBar(
      controller: controller,
      hintText: barHintText,
      leading: const Icon(Icons.search),
      enabled: enabled,
      readOnly: true,
      onTap: enabled ? controller.openView : null,
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
    ),
  );

  final SearchAnchorChildBuilder builder;
  final SuggestionsBuilder suggestionsBuilder;
  final SearchController? searchController;
  final bool? isFullScreen, shrinkWrap;
  final ViewBuilder? viewBuilder;
  final Widget? viewLeading;
  final Iterable<Widget>? viewTrailing;
  final String? viewHintText;
  final Color? viewBackgroundColor;
  final double? viewElevation;
  final OutlinedBorder? viewShape;
  final BoxConstraints? viewConstraints;
  final EdgeInsetsGeometry? viewPadding;
  final ValueChanged<String>? viewOnChanged, viewOnSubmitted;
  final VoidCallback? viewOnOpen, viewOnClose;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final bool enabled, enableTapHandling;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) => SearchAnchor(
    searchController: searchController,
    isFullScreen: isFullScreen,
    viewBuilder: viewBuilder,
    viewLeading: viewLeading,
    viewTrailing: viewTrailing,
    viewHintText: viewHintText,
    viewBackgroundColor: viewBackgroundColor,
    viewElevation: viewElevation,
    viewShape: viewShape,
    viewConstraints: viewConstraints,
    viewPadding: viewPadding,
    shrinkWrap: shrinkWrap,
    viewOnChanged: viewOnChanged,
    viewOnSubmitted: viewOnSubmitted,
    viewOnOpen: viewOnOpen,
    viewOnClose: viewOnClose,
    textInputAction: textInputAction,
    keyboardType: keyboardType,
    enabled: enabled,
    enableTapHandling: enableTapHandling,
    suggestionsBuilder: suggestionsBuilder,
    builder: (context, controller) => LiquidControlSurface(
      material: material,
      shape: shape,
      child: builder(context, controller),
    ),
  );
}
