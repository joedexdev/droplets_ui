import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import 'droplet_control_surface.dart';

import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_glyph.dart';
import 'droplet_overlay_labels.dart';
import 'droplet_search_bar.dart';

typedef DropletSuggestionsBuilder = FutureOr<Iterable<Widget>> Function(
  BuildContext context,
  DropletSearchController controller,
);
typedef DropletSearchAnchorBuilder = Widget Function(
  BuildContext context,
  DropletSearchController controller,
);
typedef DropletSearchViewBuilder = Widget Function(
  Iterable<Widget> suggestions,
);

/// Text and presentation controller for a single mounted search anchor.
class DropletSearchController extends TextEditingController {
  DropletSearchController({super.text});
  _AnchorState? _owner;
  bool get isAttached => _owner != null;
  bool get isOpen => _owner?._route?.isCurrent ?? false;
  void openView() => _owner?._open();
  void closeView([String? selectedText]) {
    final route = _owner?._route;
    if (route == null || !route.isCurrent) return;
    if (selectedText != null) {
      value = TextEditingValue(
        text: selectedText,
        selection: TextSelection.collapsed(offset: selectedText.length),
      );
    }
    if (route.isCurrent) route.navigator!.pop();
  }
}

/// A shape-backed trigger and a typed, navigator-local suggestions view.
class DropletSearchAnchor extends StatefulWidget {
  const DropletSearchAnchor({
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

  /// Familiar search bar anchor, using the same DropletSearchController as its view.
  factory DropletSearchAnchor.bar({
    Key? key,
    required DropletSuggestionsBuilder suggestionsBuilder,
    DropletSearchController? searchController,
    String? barHintText,
    String? viewHintText,
    bool? isFullScreen,
    BoxConstraints? viewConstraints,
    bool enabled = true,
    VoidCallback? viewOnOpen,
    VoidCallback? viewOnClose,
    ValueChanged<String>? viewOnSubmitted,
    DropletMaterial? material,
  }) => DropletSearchAnchor(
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
    builder: (context, controller) => _BarTrigger(
      bindings: {
        if (enabled)
          const SingleActivator(LogicalKeyboardKey.enter): controller.openView,
        if (enabled)
          const SingleActivator(LogicalKeyboardKey.space): controller.openView,
      },
      child: DropletSearchBar(
        controller: controller,
        hintText: barHintText,
        material: material,
        leading: const DropletSymbol(DropletGlyph.search),
        readOnly: true,
        enabled: enabled,
        onTap: enabled ? controller.openView : null,
      ),
    ),
  );

  final DropletSearchAnchorBuilder builder;
  final DropletSuggestionsBuilder suggestionsBuilder;
  final DropletSearchController? searchController;
  final bool? isFullScreen, shrinkWrap;
  final DropletSearchViewBuilder? viewBuilder;
  final Widget? viewLeading;
  final Iterable<Widget>? viewTrailing;
  final String? viewHintText;
  final Color? viewBackgroundColor;
  final OutlinedBorder? viewShape;
  final BoxConstraints? viewConstraints;
  final EdgeInsetsGeometry? viewPadding;
  final ValueChanged<String>? viewOnChanged, viewOnSubmitted;
  final VoidCallback? viewOnOpen, viewOnClose;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final bool enabled, enableTapHandling;
  final DropletMaterial? material;
  final ShapeBorder shape;

  @override
  State<DropletSearchAnchor> createState() => _AnchorState();
}

class _BarTrigger extends CallbackShortcuts {
  const _BarTrigger({required super.bindings, required super.child});
}

class _AnchorState extends State<DropletSearchAnchor> {
  late DropletSearchController _controller;
  RawDialogRoute<void>? _route;
  // A popped route can still be painting its reverse transition. A second
  // view can open before the first one's EditableText has left the tree.
  var _presentations = <Future<void>>{};
  void _attach() {
    _controller = widget.searchController ?? DropletSearchController();
    if (_controller.isAttached) {
      throw FlutterError(
        'Each DropletSearchController must have a single anchor.',
      );
    }
    _controller._owner = this;
  }

  void _detach(bool owns) {
    _controller._owner = null;
    final old = _controller;
    final route = _route;
    _route = null;
    final presentations = _presentations;
    _presentations = {};
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator!.removeRoute(route);
      });
    }
    if (owns) {
      if (presentations.isEmpty) {
        old.dispose();
      } else {
        Future.wait(presentations).then((_) => old.dispose());
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(DropletSearchAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchController != oldWidget.searchController) {
      _detach(oldWidget.searchController == null);
      _attach();
    } else if (!widget.enabled && oldWidget.enabled) {
      final route = _route;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route != null && route.isActive) {
          route.navigator!.removeRoute(route);
        }
      });
    }
  }

  @override
  void dispose() {
    _detach(widget.searchController == null);
    super.dispose();
  }

  void _open() {
    if (!mounted || !widget.enabled || _route != null) return;
    final navigator = Navigator.of(context);
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final trigger = context.findRenderObject()! as RenderBox;
    final rect = MatrixUtils.transformRect(
      trigger.getTransformTo(overlay),
      Offset.zero & trigger.size,
    );
    final themes = InheritedTheme.capture(from: context, to: navigator.context);
    final direction = Directionality.of(context);
    final config = widget;
    final controller = _controller;
    final route = RawDialogRoute<void>(
      barrierLabel: DropletOverlayLabels.of(context).dismiss,
      barrierDismissible: true,
      barrierColor: const Color(0x26000000),
      traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
      transitionDuration: dropletReducedMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 170),
      pageBuilder: (context, _, _) => themes.wrap(
        Directionality(
          textDirection: direction,
          child: _Suggestions(
            config: config,
            controller: controller,
            rect: rect,
          ),
        ),
      ),
    );
    _route = route;
    final presentations = _presentations;
    final completed = route.completed;
    presentations.add(completed);
    completed.then((_) => presentations.remove(completed));
    navigator.push(route).whenComplete(() {
      if (!mounted || _route != route) return;
      _route = null;
      config.viewOnClose?.call();
    });
    config.viewOnOpen?.call();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(context, _controller);
    if (child is _BarTrigger) return child;
    return DropletControlSurface(
      material: widget.material,
      shape: widget.shape,
      child: widget.enabled && widget.enableTapHandling
          ? DropletActionTarget(onPressed: _open, child: child)
          : child,
    );
  }
}

class _Suggestions extends StatefulWidget {
  const _Suggestions({
    required this.config,
    required this.controller,
    required this.rect,
  });
  final DropletSearchAnchor config;
  final DropletSearchController controller;
  final Rect rect;
  @override
  State<_Suggestions> createState() => _SuggestionsState();
}

class _SuggestionsState extends State<_Suggestions> {
  int _sequence = 0;
  String? _query;
  List<Widget> _items = const [];
  bool _loading = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      widget.controller.addListener(_refresh);
      _refresh();
    }
  }

  @override
  void dispose() {
    _sequence++;
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    final controller = widget.controller;
    if (_query == controller.text) return;
    _query = controller.text;
    final request = ++_sequence;
    // Coalesce text changes and avoid starting a new request while popping.
    scheduleMicrotask(() async {
      if (!mounted ||
          request != _sequence ||
          ModalRoute.of(context)?.isActive != true) {
        return;
      }
      try {
        final result = widget.config.suggestionsBuilder(context, controller);
        Iterable<Widget> rows;
        if (result is Future<Iterable<Widget>>) {
          setState(() {
            _items = const [];
            _loading = true;
          });
          rows = await result;
        } else {
          rows = result;
        }
        if (!mounted ||
            request != _sequence ||
            ModalRoute.of(context)?.isActive != true) {
          return;
        }
        final items = rows.toList(growable: false);
        setState(() {
          _items = items;
          _loading = false;
        });
      } catch (error, stack) {
        if (!mounted ||
            request != _sequence ||
            ModalRoute.of(context)?.isActive != true) {
          return;
        }
        setState(() {
          _items = const [];
          _loading = false;
        });
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'droplets_ui',
            context: ErrorDescription('building search suggestions'),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final controller = widget.controller;
    final labels = DropletOverlayLabels.of(context);
    final palette = DropletPalette.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final shrink = config.shrinkWrap ?? false;
    final safePadding = MediaQuery.paddingOf(context);
    final results =
        config.viewBuilder?.call(_items) ??
        ListView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: shrink,
          itemCount: _items.length,
          itemBuilder: (context, i) => _items[i],
        );
    final body = Column(
      mainAxisSize: shrink ? MainAxisSize.min : MainAxisSize.max,
      children: [
        DropletSearchBar(
          controller: controller,
          autoFocus: true,
          hintText: config.viewHintText,
          textInputAction: config.textInputAction ?? TextInputAction.search,
          keyboardType: config.keyboardType,
          onChanged: config.viewOnChanged,
          onSubmitted: config.viewOnSubmitted,
          material: DropletMaterial.solid(palette.surfaceContainerHigh),
          leading:
              config.viewLeading ??
              Semantics(
                label: labels.back,
                child: DropletActionTarget(
                  onPressed: () => controller.closeView(),
                  child: DropletSymbol(
                    rtl ? DropletGlyph.right : DropletGlyph.left,
                  ),
                ),
              ),
          trailing:
              config.viewTrailing ??
              [
                if (controller.text.isNotEmpty)
                  Semantics(
                    label: labels.clear,
                    child: DropletActionTarget(
                      onPressed: () {
                        controller.clear();
                        config.viewOnChanged?.call('');
                      },
                      child: const DropletSymbol(DropletGlyph.close),
                    ),
                  ),
              ],
        ),
        if (_loading)
          const SizedBox(
            height: 2,
            child: FractionallySizedBox(
              widthFactor: .4,
              child: ColoredBox(color: Color(0xff0088ff)),
            ),
          ),
        Flexible(fit: shrink ? FlexFit.loose : FlexFit.tight, child: results),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (controller.value.composing.isCollapsed) controller.closeView();
        },
      },
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final full = config.isFullScreen ?? bounds.maxWidth < 600;
              final maxWidth = bounds.maxWidth, maxHeight = bounds.maxHeight;
              final limits =
                  (config.viewConstraints ??
                          BoxConstraints(
                            minWidth: math.max(widget.rect.width, 360),
                            maxWidth: math.max(widget.rect.width, 720),
                            maxHeight: maxHeight * .7,
                          ))
                      .enforce(
                        BoxConstraints(
                          maxWidth: maxWidth,
                          maxHeight: maxHeight,
                        ),
                      );
              final width = full
                  ? maxWidth
                  : limits.constrainWidth(widget.rect.width);
              final height = full ? maxHeight : limits.maxHeight;
              final left = full
                  ? 0.0
                  : ((rtl ? widget.rect.right - width : widget.rect.left) -
                            safePadding.left)
                        .clamp(0.0, maxWidth - width);
              final top = full
                  ? 0.0
                  : (widget.rect.top - safePadding.top).clamp(
                      0.0,
                      maxHeight - height,
                    );
              final shape =
                  config.viewShape ??
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(full ? 0 : 24),
                  );
              return Stack(
                children: [
                  Positioned(
                    top: top,
                    left: left,
                    width: width,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: full || !shrink ? height : limits.minHeight,
                        maxHeight: height,
                      ),
                      child: ClipPath(
                        clipper: ShapeBorderClipper(
                          shape: shape,
                          textDirection: Directionality.of(context),
                        ),
                        child: ColoredBox(
                          color: config.viewBackgroundColor ?? palette.surface,
                          child: DefaultTextStyle(
                            style: TextStyle(
                              fontSize: 16,
                              color: palette.onSurface,
                            ),
                            child: Padding(
                              padding:
                                  config.viewPadding ?? const EdgeInsets.all(8),
                              child: body,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
