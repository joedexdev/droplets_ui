import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_control_surface.dart';
import 'droplet_overlay_labels.dart';

/// Passive optical sheet content. The enclosing route owns drag gestures.
class DropletBottomSheet extends StatelessWidget {
  const DropletBottomSheet({
    super.key,
    required this.child,
    this.material,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
  });

  final Widget child;
  final DropletMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) =>
      DropletControlSurface(shape: shape, material: material, child: child);
}

/// Present a glass pane on the selected Navigator. Use isScrollControlled
/// and account for MediaQuery.viewInsetsOf(context).bottom for IME scrolling.
Future<T?> showDropletModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  DropletMaterial? material,
  String? barrierLabel,
  Color? barrierColor,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9 / 16,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool? requestFocus,
}) {
  assert(
    scrollControlDisabledMaxHeightRatio > 0 &&
        scrollControlDisabledMaxHeightRatio <= 1,
  );
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push<T>(
    DropletSheetRoute<T>._(
      builder: builder,
      themes: themes,
      material: material,
      shape:
          shape ??
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
      clipBehavior: clipBehavior ?? Clip.antiAlias,
      constraints: constraints,
      barrierLabel: barrierLabel ?? DropletOverlayLabels.of(context).dismiss,
      barrierColor: barrierColor ?? const Color(0x4d000000),
      barrierDismissible: isDismissible,
      isScrollControlled: isScrollControlled,
      heightRatio: scrollControlDisabledMaxHeightRatio,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle ?? false,
      useSafeArea: useSafeArea,
      settings: routeSettings,
      requestFocus: requestFocus,
      external: transitionAnimationController,
      anchorPoint: anchorPoint,
      style:
          sheetAnimationStyle ??
          (dropletReducedMotion(context)
              ? AnimationStyle.noAnimation
              : const AnimationStyle()),
    ),
  );
}

/// Read current sheet policy through ModalRoute.of in the sheet builder.
class DropletSheetRoute<T> extends PopupRoute<T> {
  DropletSheetRoute._({
    required this.builder,
    required this.themes,
    required this.shape,
    required this.clipBehavior,
    required this.material,
    required this.constraints,
    required this.barrierLabel,
    required this.barrierColor,
    required this.barrierDismissible,
    required this.isScrollControlled,
    required this.heightRatio,
    required this.enableDrag,
    required this.showDragHandle,
    required this.useSafeArea,
    required this.external,
    required this.anchorPoint,
    required this.style,
    super.settings,
    super.requestFocus,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  final WidgetBuilder builder;
  final CapturedThemes themes;
  final ShapeBorder shape;
  final Clip clipBehavior;
  final DropletMaterial? material;
  final BoxConstraints? constraints;
  @override
  final String barrierLabel;
  @override
  final Color barrierColor;
  @override
  final bool barrierDismissible;
  final bool isScrollControlled, enableDrag, showDragHandle, useSafeArea;
  final double heightRatio;
  final AnimationController? external;
  final Offset? anchorPoint;
  final AnimationStyle style;
  @override
  Duration get transitionDuration =>
      external?.duration ?? style.duration ?? const Duration(milliseconds: 280);
  @override
  Duration get reverseTransitionDuration =>
      external?.reverseDuration ??
      external?.duration ??
      style.reverseDuration ??
      const Duration(milliseconds: 200);

  @override
  AnimationController createAnimationController() {
    final supplied = external;
    if (supplied == null) return super.createAnimationController();
    willDisposeAnimationController = false;
    return supplied;
  }

  final _pane = GlobalKey();
  double get _height => _pane.currentContext?.size?.height ?? 0;
  bool _dragging = false;
  double _progress(double t) {
    if (_dragging) return t;
    final curve = controller!.status == AnimationStatus.reverse
        ? style.reverseCurve ?? style.curve
        : style.curve;
    return (curve ?? Curves.easeOutCubic).transform(t).clamp(0.0, 1.0);
  }

  void _start(DragStartDetails _) {
    if (!isCurrent || _height <= 0) return;
    final value = _progress(controller!.value);
    _dragging = true;
    controller!.value = value;
  }

  void _update(DragUpdateDetails details) {
    if (!_dragging || !isCurrent || _height <= 0) return;
    controller!.value = (controller!.value - details.delta.dy / _height).clamp(
      .001,
      1.0,
    );
  }

  Future<void> _finish(double velocity) async {
    if (!_dragging || !isCurrent) return;
    if (velocity > 700 || (velocity >= -700 && controller!.value < .5)) {
      await navigator!.maybePop();
      if (!isCurrent) return;
    }
    _restore();
  }

  void _restore() {
    controller!.forward().then((_) => _dragging = false);
  }

  double? _lastY;
  Widget _draggable(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: _start,
    onVerticalDragUpdate: _update,
    onVerticalDragEnd: (details) => _finish(details.primaryVelocity ?? 0),
    onVerticalDragCancel: () {
      if (_dragging && isCurrent) {
        _restore();
      }
    },
    child: child,
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    Widget sheet = Builder(
      builder: (context) {
        Widget content = Builder(builder: builder);
        if (showDragHandle) {
          final handle = Semantics(
            button: true,
            label: DropletOverlayLabels.of(context).dismiss,
            onTap: () => navigator!.maybePop(),
            child: GestureDetector(
              excludeFromSemantics: true,
              onTap: () => navigator!.maybePop(),
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                height: 44,
                width: 64,
                child: Center(
                  child: Container(
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: DropletPalette.of(context).outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          );
          content = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              enableDrag ? handle : _draggable(handle),
              Flexible(child: content),
            ],
          );
        }
        Widget body = DropletBottomSheet(
          shape: shape,
          material: material,
          child: content,
        );
        if (clipBehavior != Clip.none) {
          body = ClipPath(
            clipper: ShapeBorderClipper(
              shape: shape,
              textDirection: Directionality.of(context),
            ),
            clipBehavior: clipBehavior,
            child: body,
          );
        }
        return Semantics(
          key: _pane,
          container: true,
          scopesRoute: true,
          explicitChildNodes: true,
          child: enableDrag ? _draggable(body) : body,
        );
      },
    );
    sheet = LayoutBuilder(builder: _layout(sheet));
    return DisplayFeatureSubScreen(
      anchorPoint: anchorPoint,
      child: themes.wrap(
        useSafeArea
            ? SafeArea(bottom: false, child: sheet)
            : MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: sheet,
              ),
      ),
    );
  }

  LayoutWidgetBuilder _layout(Widget sheet) => (context, bounds) {
    final maxHeight = isScrollControlled
        ? bounds.maxHeight
        : bounds.maxHeight * heightRatio;
    final size = (constraints ?? const BoxConstraints(maxWidth: 640)).enforce(
      BoxConstraints(maxWidth: bounds.maxWidth, maxHeight: maxHeight),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedBuilder(
        animation: animation!,
        child: SizedBox(
          width: size.maxWidth,
          child: ConstrainedBox(constraints: size, child: sheet),
        ),
        builder: (context, child) {
          // Register as a scene consumer on every build, including when the
          // sheet settles at a constant y, so enabling regional capture later
          // cannot miss this legacy geometry consumer.
          final frame = DropletSceneFrame.maybeOf(context)?.value;
          final y = 1 - _progress(animation!.value);
          if (y != _lastY) {
            _lastY = y;
            frame?.invalidateGeometry();
          }
          return FractionalTranslation(translation: Offset(0, y), child: child);
        },
      ),
    );
  };
}
