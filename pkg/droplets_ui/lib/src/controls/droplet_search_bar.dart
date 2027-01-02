import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable, immutable;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_auto_merge.dart';
import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../physics/droplet_motion.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_field_optics.dart';
import 'droplet_control_action.dart';
import 'droplet_control_surface.dart';
import 'droplet_search_geometry.dart';
import 'droplet_search_rank.dart';
import 'droplet_selection.dart';

part 'droplet_layered_search.dart';
part 'droplet_search_editor.dart';

/// Glass-backed Flutter Widgets search field. Retains its editing controller, focus,
/// keyboard, leading/trailing actions and state overlays. This is a search
/// input. Use the layered constructor for inline results.
class DropletSearchBar extends StatelessWidget {
  const DropletSearchBar({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.leading,
    this.trailing,
    this.onTap,
    this.onTapOutside,
    this.onChanged,
    this.onSubmitted,
    this.constraints,
    this.overlayColor,
    this.side,
    this.shape = const StadiumBorder(),
    this.padding,
    this.textStyle,
    this.hintStyle,
    this.textCapitalization,
    this.enabled = true,
    this.autoFocus = false,
    this.textInputAction,
    this.keyboardType,
    this.scrollPadding = const EdgeInsets.all(20),
    this.readOnly = false,
    this.material,
    this.glassId,
  }) : _layered = null;

  /// Inline layered search with an idle budding field and spring-grown results.
  ///
  /// [source] is an optional real, caller-owned background image region
  /// mapping to the entire maximum local viewport: the laid-out width by
  /// 48 + [maxResultsHeight] logical pixels (or less when height constrained).
  /// Refresh the source when its background or viewport changes. If omitted,
  /// an enclosing DropletScene's published background can be sampled using
  /// the measured local bounds (translation-only and fully inside the scene).
  /// No arbitrary ancestor capture occurs. Unsupported or absent optics use a single
  /// non-refractive contour; the editor and typed search remain functional.
  ///
  /// Up to four layers bud out at idle when enough room remains for the
  /// editor. All layers remain searchable and appear as result chips.
  ///
  /// Treat the layer, item and keyword lists as immutable. While providers
  /// answer, the panel reuses local results for the current query. To refresh
  /// those results, rebuild with a new list containing the changed layer.
  const DropletSearchBar.layered({
    super.key,
    required List<DropletSearchLayer> layers,
    this.controller,
    this.focusNode,
    this.hintText = 'Search',
    this.leading,
    this.onTap,
    this.onTapOutside,
    this.onChanged,
    this.onSubmitted,
    this.constraints,
    this.enabled = true,
    this.autoFocus = false,
    this.textInputAction = TextInputAction.search,
    this.keyboardType,
    this.scrollPadding = const EdgeInsets.all(20),
    this.readOnly = false,
    this.material,
    String semanticLabel = 'Search',
    String? initialLayer,
    ValueChanged<String?>? onLayerChanged,
    FutureOr<void> Function(DropletSearchItem, DropletSearchLayer)? onAction,
    void Function(DropletSearchLayer, Object, StackTrace)? onSearchError,
    void Function(Object, StackTrace)? onActionError,
    Duration layersAfter = const Duration(seconds: 2),
    int limit = 50,
    double maxResultsHeight = 320,
    bool quick = false,
    DropletMotion? motion,
    DropletImageSource? source,
    Widget? empty,
  }) : assert(limit >= 1 && limit <= 200),
       assert(maxResultsHeight >= 48 && maxResultsHeight <= 640),
       trailing = null,
       overlayColor = null,
       side = null,
       shape = const StadiumBorder(),
       padding = null,
       textStyle = null,
       hintStyle = null,
       textCapitalization = null,
       glassId = null,
       _layered = (
         layers: layers,
         semanticLabel: semanticLabel,
         initialLayer: initialLayer,
         onLayerChanged: onLayerChanged,
         onAction: onAction,
         onSearchError: onSearchError,
         onActionError: onActionError,
         layersAfter: layersAfter,
         limit: limit,
         maxResultsHeight: maxResultsHeight,
         quick: quick,
         motion: motion,
         source: source,
         empty: empty,
       );

  final _LayeredSearchConfig? _layered;

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final Widget? leading;
  final Iterable<Widget>? trailing;
  final VoidCallback? onTap;
  final TapRegionCallback? onTapOutside;
  final ValueChanged<String>? onChanged, onSubmitted;
  final BoxConstraints? constraints;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<BorderSide?>? side;
  final OutlinedBorder shape;
  final WidgetStateProperty<EdgeInsetsGeometry?>? padding;
  final WidgetStateProperty<TextStyle?>? textStyle, hintStyle;
  final TextCapitalization? textCapitalization;
  final bool enabled, autoFocus, readOnly;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final EdgeInsets scrollPadding;
  final DropletMaterial? material;

  /// Visual identity for a compatible, idle plain search field in a retained
  /// DropletGroup. Does not transfer editor or focus ownership.
  final Object? glassId;

  @override
  Widget build(BuildContext context) {
    if (_layered != null) {
      return ConstrainedBox(
        constraints: constraints ?? const BoxConstraints(maxWidth: 640),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final width = math.min(
              640.0,
              bounds.hasBoundedWidth ? bounds.maxWidth : 320.0,
            );
            final maxBody = math.max(
              0.0,
              math.min(
                _layered.maxResultsHeight,
                bounds.hasBoundedHeight
                    ? bounds.maxHeight - 48
                    : double.infinity,
              ),
            );
            if (width < 48 || bounds.maxHeight < 48) {
              return const SizedBox.shrink();
            }
            return Align(
              alignment: Alignment.topCenter,
              widthFactor: 1,
              heightFactor: 1,
              child: _LayeredSearchPanel(
                owner: this,
                config: _layered,
                width: width,
                maxBody: maxBody,
              ),
            );
          },
        ),
      );
    }
    final native = _PlainSearch(owner: this);
    final focus = focusNode;
    if (glassId == null || focus == null) {
      return DropletControlSurface(
        material: material,
        shape: shape,
        child: native,
      );
    }
    final registration = DropletAutoMergeScope.registrationOf(context, this);
    // Keep the caller-owned native editor and its focus node in their
    // original element slot. Focused editing restores independent optics.
    final compatible =
        enabled &&
        !autoFocus &&
        !readOnly &&
        leading == null &&
        trailing == null &&
        side == null &&
        overlayColor == null &&
        shape.runtimeType == StadiumBorder &&
        shape.side == BorderSide.none &&
        padding == null &&
        textStyle == null &&
        hintStyle == null;
    return _SearchMergeBoundary(
      focus: focus,
      registration: registration,
      glassId: glassId!,
      material: material,
      shape: shape,
      compatible: compatible,
      child: native,
    );
  }
}

/// Observe the pointer and editor without replacing their overlay,
/// gesture or focus ownership. Keep this element slot when a group becomes
/// ineligible so its EditableText retains the same editing state.
class _SearchMergeBoundary extends StatefulWidget {
  const _SearchMergeBoundary({
    required this.focus,
    required this.registration,
    required this.glassId,
    required this.material,
    required this.shape,
    required this.compatible,
    required this.child,
  });

  final FocusNode focus;
  final DropletAutoMergeRegistration? registration;
  final Object glassId;
  final DropletMaterial? material;
  final OutlinedBorder shape;
  final bool compatible;
  final Widget child;

  @override
  State<_SearchMergeBoundary> createState() => _SearchMergeBoundaryState();
}

class _SearchMergeBoundaryState extends State<_SearchMergeBoundary> {
  final _hoverDevices = <int>{};
  final _pointers = <int>{};
  bool _descendantFocused = false;

  void _track(Set<int> ids, int id, bool active) {
    final changed = active ? ids.add(id) : ids.remove(id);
    if (changed && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.focus,
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (value) {
        if (_descendantFocused != value && mounted) {
          setState(() => _descendantFocused = value);
        }
      },
      child: MouseRegion(
        opaque: false,
        onEnter: (event) => _track(_hoverDevices, event.device, true),
        onExit: (event) => _track(_hoverDevices, event.device, false),
        child: Listener(
          onPointerDown: (event) => _track(_pointers, event.pointer, true),
          onPointerUp: (event) => _track(_pointers, event.pointer, false),
          onPointerCancel: (event) => _track(_pointers, event.pointer, false),
          child: widget.child,
        ),
      ),
    ),
    builder: (context, child) => DropletControlSurface(
      material: widget.material,
      shape: widget.shape,
      mergeRegistration: widget.registration,
      mergeGlassId: widget.glassId,
      mergeEligible:
          widget.compatible &&
          !widget.focus.hasFocus &&
          !_descendantFocused &&
          _hoverDevices.isEmpty &&
          _pointers.isEmpty,
      child: child!,
    ),
  );
}
