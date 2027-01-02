import 'dart:async';
import 'dart:collection';

import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_control_action.dart';
import 'droplet_glyph.dart';
import 'droplet_notice_ink.dart';
import 'droplet_overlay_labels.dart';

enum DropletSnackBarBehavior { fixed, floating }

enum DropletSnackBarClosedReason {
  action,
  dismiss,
  swipe,
  hide,
  remove,
  timeout,
}

class DropletSnackBarAction {
  const DropletSnackBarAction({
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

class DropletSnackBarHandle {
  const DropletSnackBarHandle._(this.closed, this.close);
  final Future<DropletSnackBarClosedReason> closed;
  final VoidCallback close;
}

/// Install around the navigator using WidgetsApp.builder. The nearest host
/// owns one queue shared by ordinary snack bars and toasts, across routes.
/// Scoped toast stacks remain independent.
class DropletNotificationHost extends StatefulWidget {
  const DropletNotificationHost({super.key, required this.child});
  final Widget child;

  @override
  State<DropletNotificationHost> createState() => _NotificationHostState();
}

class _Notice {
  _Notice(this.bar, this.themes, this.direction, this.style);
  final DropletSnackBar bar;
  final CapturedThemes themes;
  final TextDirection direction;
  final AnimationStyle? style;
  final closed = Completer<DropletSnackBarClosedReason>();
  DropletSnackBarClosedReason? reason;
}

class _NotificationHostState extends State<DropletNotificationHost>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _queue = Queue<_Notice>();
  late final _animation = AnimationController(vsync: this)
    ..addStatusListener(_status);
  CurvedAnimation? _curve;
  Timer? _timer;
  final _activeTime = WidgetsBinding.instance.samplingClock.stopwatch();
  bool _visible = false;
  bool _foreground = true;
  bool _tickerEnabled = true;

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

  DropletSnackBarHandle _enqueue(
    BuildContext source,
    DropletSnackBar bar,
    AnimationStyle? style,
  ) {
    final entry = _Notice(
      bar,
      InheritedTheme.capture(from: source, to: context),
      Directionality.of(source),
      dropletReducedMotion(source) ? AnimationStyle.noAnimation : style,
    );
    setState(() => _queue.add(entry));
    if (_queue.length == 1) _begin(entry);
    return DropletSnackBarHandle._(
      entry.closed.future,
      () => _close(entry, DropletSnackBarClosedReason.hide),
    );
  }

  void _begin(_Notice entry) {
    _stopTimer();
    _activeTime.reset();
    _visible = false;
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

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
    _activeTime.stop();
  }

  void _syncTimer() {
    final entry = _queue.isEmpty ? null : _queue.first;
    if (!_foreground ||
        !_tickerEnabled ||
        !_visible ||
        entry == null ||
        entry.reason != null ||
        (entry.bar.persist ?? entry.bar.action != null)) {
      _stopTimer();
      return;
    }
    if (_timer != null) return;
    _activeTime.start();
    _timer = Timer(entry.bar.duration - _activeTime.elapsed, () {
      _close(entry, DropletSnackBarClosedReason.timeout);
    });
  }

  bool _close(_Notice entry, DropletSnackBarClosedReason reason) {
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
    _stopTimer();
    if (reason == DropletSnackBarClosedReason.swipe || _animation.isDismissed) {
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
    _stopTimer();
    _curve?.dispose();
    _animation.dispose();
    for (final entry in _queue) {
      entry.closed.complete(entry.reason ?? DropletSnackBarClosedReason.remove);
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
  final bool Function(DropletSnackBarClosedReason) onClose;
  @override
  bool updateShouldNotify(_NoticeActions oldWidget) => false;
}

class DropletSnackBar extends StatelessWidget {
  const DropletSnackBar({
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
  final DropletMaterial? material;
  final Color? backgroundColor, textColor, closeIconColor;
  final double? elevation, width;
  final EdgeInsetsGeometry? margin, padding;
  final ShapeBorder? shape;
  final HitTestBehavior? hitTestBehavior;
  final DropletSnackBarBehavior? behavior;
  final DropletSnackBarAction? action;
  final bool? showCloseIcon, persist;
  final Duration duration;
  final VoidCallback? onVisible;
  final DismissDirection? dismissDirection;
  final Clip clipBehavior;

  DropletSnackBarHandle show(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) {
    final host = context.findAncestorStateOfType<_NotificationHostState>();
    if (host == null) {
      throw FlutterError(
        'Install DropletNotificationHost above the calling context.',
      );
    }
    return host._enqueue(context, this, animationStyle);
  }

  @override
  Widget build(BuildContext context) {
    final floating = behavior != DropletSnackBarBehavior.fixed;
    final palette = DropletPalette.of(context);
    final base =
        material ??
        DropletTheme.maybeOf(context)?.material ??
        DropletMaterial.frosted.copyWith(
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
    final labels = DropletOverlayLabels.of(context);
    final effectiveShape =
        shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(floating ? 22 : 0),
        );
    final act = action;
    final children = <Widget>[
      if (act != null)
        DropletControlAction(
          key: act.key,
          minHeight: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          background: act.backgroundColor,
          onPressed: () {
            if (close == null || close(DropletSnackBarClosedReason.action)) {
              act.onPressed();
            }
          },
          child: Text(act.label, style: TextStyle(color: act.textColor ?? ink)),
        ),
      if (showCloseIcon ?? false)
        DropletControlAction(
          label: labels.close,
          minHeight: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onPressed: close == null
              ? null
              : () => close(DropletSnackBarClosedReason.dismiss),
          child: DropletSymbol(
            DropletGlyph.close,
            color: closeIconColor ?? ink,
          ),
        ),
    ];
    Widget plate = DropletSurface(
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
        clipper: ShapeBorderClipper(
          shape: effectiveShape,
          textDirection: Directionality.of(context),
        ),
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
        onDismissed: (_) => close(DropletSnackBarClosedReason.swipe),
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
                : () => close(DropletSnackBarClosedReason.dismiss),
            child: plate,
          ),
        ),
      ),
    );
  }
}

DropletSnackBarHandle showDropletSnackBar(
  BuildContext context,
  DropletSnackBar snackBar, {
  AnimationStyle? animationStyle,
}) => snackBar.show(context, animationStyle: animationStyle);
