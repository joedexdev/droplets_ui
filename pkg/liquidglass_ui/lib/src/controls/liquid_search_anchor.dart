import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

import '../physics/liquid_accessible_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_action_target.dart';
import 'liquid_glyph.dart';
import 'liquid_overlay_labels.dart';
import 'liquid_search_bar.dart';

typedef LiquidSuggestionsBuilder = FutureOr<Iterable<Widget>> Function(
  BuildContext context,
  LiquidSearchController controller,
);
typedef LiquidSearchAnchorBuilder = Widget Function(
  BuildContext context,
  LiquidSearchController controller,
);
typedef LiquidSearchViewBuilder = Widget Function(Iterable<Widget> suggestions);

/// Text and presentation controller for a single mounted search anchor.
class LiquidSearchController extends TextEditingController {
  LiquidSearchController({super.text});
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
class LiquidSearchAnchor extends StatefulWidget {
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

  /// Familiar search bar anchor, using the same LiquidSearchController as its view.
  factory LiquidSearchAnchor.bar({
    Key? key,
    required LiquidSuggestionsBuilder suggestionsBuilder,
    LiquidSearchController? searchController,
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
    builder: (context, controller) => _BarTrigger(
      bindings: {
        if (enabled)
          const SingleActivator(LogicalKeyboardKey.enter): controller.openView,
        if (enabled)
          const SingleActivator(LogicalKeyboardKey.space): controller.openView,
      },
      child: LiquidSearchBar(
        controller: controller,
        hintText: barHintText,
        material: material,
        leading: const LiquidSymbol(LiquidGlyph.search),
        readOnly: true,
        enabled: enabled,
        onTap: enabled ? controller.openView : null,
      ),
    ),
  );

  final LiquidSearchAnchorBuilder builder;
  final LiquidSuggestionsBuilder suggestionsBuilder;
  final LiquidSearchController? searchController;
  final bool? isFullScreen, shrinkWrap;
  final LiquidSearchViewBuilder? viewBuilder;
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
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  State<LiquidSearchAnchor> createState() => _AnchorState();
}

class _BarTrigger extends CallbackShortcuts {
  const _BarTrigger({required super.bindings, required super.child});
}

class _AnchorState extends State<LiquidSearchAnchor> {
  late LiquidSearchController _controller;
  RawDialogRoute<void>? _route;
  // A popped route can still be painting its reverse transition. A second
  // view can open before the first one's EditableText has left the tree.
  var _presentations = <Future<void>>{};
  void _attach() {
    _controller = widget.searchController ?? LiquidSearchController();
    if (_controller.isAttached) {
      throw FlutterError(
        'Each LiquidSearchController must have a single anchor.',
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
  void didUpdateWidget(LiquidSearchAnchor oldWidget) {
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
      barrierLabel: LiquidOverlayLabels.of(context).dismiss,
      barrierDismissible: true,
      barrierColor: const Color(0x26000000),
      traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
      transitionDuration: liquidReducedMotion(context)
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
    return LiquidControlSurface(
      material: widget.material,
      shape: widget.shape,
      child: widget.enabled && widget.enableTapHandling
          ? LiquidActionTarget(onPressed: _open, child: child)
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
  final LiquidSearchAnchor config;
  final LiquidSearchController controller;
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
            library: 'liquidglass_ui',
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
    final labels = LiquidOverlayLabels.of(context);
    final palette = LiquidPalette.of(context);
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
        LiquidSearchBar(
          controller: controller,
          autoFocus: true,
          hintText: config.viewHintText,
          textInputAction: config.textInputAction ?? TextInputAction.search,
          keyboardType: config.keyboardType,
          onChanged: config.viewOnChanged,
          onSubmitted: config.viewOnSubmitted,
          material: LiquidMaterial.solid(palette.surfaceContainerHigh),
          leading:
              config.viewLeading ??
              Semantics(
                label: labels.back,
                child: LiquidActionTarget(
                  onPressed: () => controller.closeView(),
                  child: LiquidSymbol(
                    rtl ? LiquidGlyph.right : LiquidGlyph.left,
                  ),
                ),
              ),
          trailing:
              config.viewTrailing ??
              [
                if (controller.text.isNotEmpty)
                  Semantics(
                    label: labels.clear,
                    child: LiquidActionTarget(
                      onPressed: () {
                        controller.clear();
                        config.viewOnChanged?.call('');
                      },
                      child: const LiquidSymbol(LiquidGlyph.close),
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
