import 'dart:async';
import 'dart:collection';

import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_accessible_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_control_action.dart';
import 'liquid_glyph.dart';
import 'liquid_notice_ink.dart';
import 'liquid_overlay_labels.dart';

enum LiquidSnackBarBehavior { fixed, floating }

enum LiquidSnackBarClosedReason {
  action,
  dismiss,
  swipe,
  hide,
  remove,
  timeout,
}

class LiquidSnackBarAction {
  const LiquidSnackBarAction({
    this.key,
    required this.label,
    required this.onPressed,
    this.textColor,
    this.disabledTextColor,
    this.backgroundColor,
    this.disabledBackgroundColor,
  });
  final Key? key;
  final String label;
  final VoidCallback onPressed;
  final Color? textColor,
      disabledTextColor,
      backgroundColor,
      disabledBackgroundColor;
}

class LiquidSnackBarHandle {
  const LiquidSnackBarHandle._(this.closed, this.close);
  final Future<LiquidSnackBarClosedReason> closed;
  final VoidCallback close;
}

/// Install around the navigator using WidgetsApp.builder. The nearest host
/// owns one queue shared by ordinary snack bars and toasts, across routes.
/// Scoped toast stacks remain independent.
class LiquidNotificationHost extends StatefulWidget {
  const LiquidNotificationHost({super.key, required this.child});
  final Widget child;

  @override
  State<LiquidNotificationHost> createState() => _NotificationHostState();
}

class _Notice {
  _Notice(this.bar, this.themes, this.direction, this.style);
  final LiquidSnackBar bar;
  final CapturedThemes themes;
  final TextDirection direction;
  final AnimationStyle? style;
  final closed = Completer<LiquidSnackBarClosedReason>();
  LiquidSnackBarClosedReason? reason;
}

class _NotificationHostState extends State<LiquidNotificationHost>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _queue = Queue<_Notice>();
  late final _animation = AnimationController(vsync: this)
    ..addStatusListener(_status);
  CurvedAnimation? _curve;
  Timer? _timer;
  bool _visible = false;
  bool _foreground = true;
  bool _tickerEnabled = true;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTimer();
  }

  LiquidSnackBarHandle _enqueue(
    BuildContext source,
    LiquidSnackBar bar,
    AnimationStyle? style,
  ) {
    final entry = _Notice(
      bar,
      InheritedTheme.capture(from: source, to: context),
      Directionality.of(source),
      liquidReducedMotion(source) ? AnimationStyle.noAnimation : style,
    );
    setState(() => _queue.add(entry));
    if (_queue.length == 1) _begin(entry);
    return LiquidSnackBarHandle._(
      entry.closed.future,
      () => _close(entry, LiquidSnackBarClosedReason.hide),
    );
  }

  void _begin(_Notice entry) {
    _visible = false;
    _remaining = entry.bar.duration;
    _animation.duration =
        entry.style?.duration ?? const Duration(milliseconds: 250);
    _animation.reverseDuration =
        entry.style?.reverseDuration ?? _animation.duration;
    _curve?.dispose();
    _curve = CurvedAnimation(
      parent: _animation,
      curve: entry.style?.curve ?? Curves.easeOut,
      reverseCurve: entry.style?.reverseCurve,
    );
    _animation.forward(from: 0);
  }

  void _status(AnimationStatus status) {
    if (_queue.isEmpty) return;
    final entry = _queue.first;
    if (status == AnimationStatus.completed &&
        !_visible &&
        entry.reason == null) {
      _visible = true;
      // onVisible is a user callback: it runs after the first painted frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _queue.isEmpty ||
            _queue.first != entry ||
            entry.reason != null) {
          return;
        }
        entry.bar.onVisible?.call();
        _syncTimer();
      });
    } else if (status == AnimationStatus.dismissed && entry.reason != null) {
      _finish(entry);
    }
  }

  void _syncTimer() {
    if (!_foreground ||
        !_tickerEnabled ||
        !_visible ||
        _queue.isEmpty ||
        _queue.first.reason != null ||
        (_queue.first.bar.persist ?? _queue.first.bar.action != null)) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    final entry = _queue.first;
    const quantum = Duration(milliseconds: 50);
    var last = 0;
    _timer = Timer.periodic(quantum, (timer) {
      _remaining -= quantum * (timer.tick - last);
      last = timer.tick;
      if (_remaining <= Duration.zero) {
        _close(entry, LiquidSnackBarClosedReason.timeout);
      }
    });
  }

  bool _close(_Notice entry, LiquidSnackBarClosedReason reason) {
    if (!mounted ||
        entry.closed.isCompleted ||
        entry.reason != null ||
        _queue.isEmpty) {
      return false;
    }
    entry.reason = reason;
    if (!identical(_queue.first, entry)) {
      _queue.remove(entry);
      entry.closed.complete(reason);
      return true;
    }
    _timer?.cancel();
    _timer = null;
    if (reason == LiquidSnackBarClosedReason.swipe || _animation.isDismissed) {
      _finish(entry);
    } else {
      _animation.reverse();
    }
    return true;
  }

  void _finish(_Notice entry) {
    setState(() => _queue.removeFirst());
    _visible = false;
    entry.closed.complete(entry.reason);
    if (_queue.isNotEmpty) _begin(_queue.first);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _curve?.dispose();
    _animation.dispose();
    for (final entry in _queue) {
      entry.closed.complete(entry.reason ?? LiquidSnackBarClosedReason.remove);
    }
    _queue.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = _queue.isEmpty ? null : _queue.first;
    return Overlay.wrap(
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (entry != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0,
              child: entry.themes.wrap(
                Directionality(
                  textDirection: entry.direction,
                  child: SafeArea(
                    top: false,
                    child: SlideTransition(
                      position: _curve!.drive(
                        Tween(begin: const Offset(0, 1), end: Offset.zero),
                      ),
                      child: _NoticeActions(
                        key: ObjectKey(entry),
                        onClose: (reason) => _close(entry, reason),
                        child: entry.bar,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeActions extends InheritedWidget {
  const _NoticeActions({
    super.key,
    required this.onClose,
    required super.child,
  });
  final bool Function(LiquidSnackBarClosedReason) onClose;
  @override
  bool updateShouldNotify(_NoticeActions oldWidget) => false;
}

class LiquidSnackBar extends StatelessWidget {
  const LiquidSnackBar({
    super.key,
    required this.content,
    this.material,
    this.backgroundColor,
    this.textColor,
    this.elevation,
    this.margin,
    this.padding,
    this.width,
    this.shape,
    this.hitTestBehavior,
    this.behavior,
    this.action,
    this.showCloseIcon,
    this.closeIconColor,
    this.duration = const Duration(seconds: 4),
    this.persist,
    this.onVisible,
    this.dismissDirection,
    this.clipBehavior = Clip.hardEdge,
  }) : assert(width == null || margin == null),
       assert(elevation == null || elevation >= 0);

  final Widget content;
  final LiquidMaterial? material;
  final Color? backgroundColor, textColor, closeIconColor;
  final double? elevation, width;
  final EdgeInsetsGeometry? margin, padding;
  final ShapeBorder? shape;
  final HitTestBehavior? hitTestBehavior;
  final LiquidSnackBarBehavior? behavior;
  final LiquidSnackBarAction? action;
  final bool? showCloseIcon, persist;
  final Duration duration;
  final VoidCallback? onVisible;
  final DismissDirection? dismissDirection;
  final Clip clipBehavior;

  LiquidSnackBarHandle show(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) {
    final host = context.findAncestorStateOfType<_NotificationHostState>();
    if (host == null) {
      throw FlutterError(
        'Install LiquidNotificationHost above the calling context.',
      );
    }
    return host._enqueue(context, this, animationStyle);
  }

  @override
  Widget build(BuildContext context) {
    final floating = behavior != LiquidSnackBarBehavior.fixed;
    final palette = LiquidPalette.of(context);
    final base =
        material ??
        LiquidTheme.maybeOf(context)?.material ??
        LiquidMaterial.frosted.copyWith(
          tint: palette.onSurface.withValues(alpha: .9),
        );
    final tint =
        backgroundColor ??
        (material == null && base.tint.a < .9
            ? base.tint.withValues(alpha: .9)
            : base.tint);
    final ink =
        textColor ??
        (noticeUsesLightInk(tint, palette.surface)
            ? const Color(0xffffffff)
            : const Color(0xff000000));
    final close = context
        .dependOnInheritedWidgetOfExactType<_NoticeActions>()
        ?.onClose;
    final labels = LiquidOverlayLabels.of(context);
    final effectiveShape =
        shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(floating ? 22 : 0),
        );
    final act = action;
    final children = <Widget>[
      if (act != null)
        LiquidControlAction(
          key: act.key,
          minHeight: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          background: act.backgroundColor,
          onPressed: () {
            if (close == null || close(LiquidSnackBarClosedReason.action)) {
              act.onPressed();
            }
          },
          child: Text(act.label, style: TextStyle(color: act.textColor ?? ink)),
        ),
      if (showCloseIcon ?? false)
        LiquidControlAction(
          label: labels.close,
          minHeight: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onPressed: close == null
              ? null
              : () => close(LiquidSnackBarClosedReason.dismiss),
          child: LiquidSymbol(LiquidGlyph.close, color: closeIconColor ?? ink),
        ),
    ];
    Widget plate = LiquidSurface(
      material: base.copyWith(tint: tint),
      shape: effectiveShape,
      clipBehavior: clipBehavior,
      padding:
          padding ??
          EdgeInsets.symmetric(horizontal: floating ? 16 : 24, vertical: 12),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink, fontSize: 14, height: 1.3),
        child: IconTheme.merge(
          data: IconThemeData(color: ink),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              content,
              if (children.isNotEmpty)
                Wrap(alignment: WrapAlignment.end, children: children),
            ],
          ),
        ),
      ),
    );
    if ((elevation ?? 0) > 0) {
      plate = PhysicalShape(
        clipper: ShapeBorderClipper(shape: effectiveShape),
        elevation: elevation!,
        color: const Color(0x00000000),
        child: plate,
      );
    }
    if (close != null) {
      plate = Dismissible(
        key: const ValueKey('liquid-notice-dismiss'),
        direction: dismissDirection ?? DismissDirection.down,
        behavior: hitTestBehavior ?? HitTestBehavior.opaque,
        resizeDuration: null,
        onDismissed: (_) => close(LiquidSnackBarClosedReason.swipe),
        child: plate,
      );
    }
    return Padding(
      padding:
          margin ?? (floating ? const EdgeInsets.all(12) : EdgeInsets.zero),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: SizedBox(
          width: width ?? double.infinity,
          child: Semantics(
            container: true,
            liveRegion: true,
            onDismiss: close == null
                ? null
                : () => close(LiquidSnackBarClosedReason.dismiss),
            child: plate,
          ),
        ),
      ),
    );
  }
}

LiquidSnackBarHandle showLiquidSnackBar(
  BuildContext context,
  LiquidSnackBar snackBar, {
  AnimationStyle? animationStyle,
}) => snackBar.show(context, animationStyle: animationStyle);
