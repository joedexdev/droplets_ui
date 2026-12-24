import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../theme/liquid_theme.dart';
import '../physics/liquid_accessible_motion.dart';
import 'liquid_action_target.dart';
import 'liquid_control_surface.dart';

enum LiquidTabAlignment { start, center, fill }

enum LiquidTabIndicatorSize { tab, label }

enum LiquidTabAnimation { linear, elastic }

/// Owns a page position shared by a tab strip and its optional page view.
class LiquidTabController extends ChangeNotifier {
  LiquidTabController({required this.length, int initialIndex = 0})
    : assert(length > 0 && initialIndex >= 0 && initialIndex < length),
      _index = initialIndex;
  final int length;
  late final PageController _pages = PageController(
    initialPage: _index,
    keepPage: false,
    onAttach: (_) => _pages.jumpToPage(_index),
  );
  int _index;
  int get index => _index;
  int _serial = 0;
  bool _animating = false;

  void _select(int value) {
    if (value == _index) return;
    _index = value;
    notifyListeners();
  }

  void _fromView(int value) {
    if (!_animating) _select(value);
  }

  void animateTo(
    int value, {
    Duration duration = const Duration(milliseconds: 240),
  }) {
    RangeError.checkValidIndex(value, this, 'index', length);
    final serial = ++_serial;
    _select(value);
    if (serial != _serial) return;
    _animating = false;
    if (!_pages.hasClients) return;
    if (duration == Duration.zero) {
      _pages.jumpToPage(value);
      return;
    }
    _animating = true;
    _pages
        .animateToPage(value, duration: duration, curve: Curves.easeOutCubic)
        .whenComplete(() {
          if (serial != _serial) return;
          _animating = false;
          if (_pages.hasClients) {
            _select(
              (_pages.page ?? value.toDouble()).round().clamp(0, length - 1),
            );
          }
        });
  }

  @override
  void dispose() {
    _serial++;
    _pages.dispose();
    super.dispose();
  }
}

/// A shared tab controller scoped to this subtree.
class LiquidTabs extends StatefulWidget {
  const LiquidTabs({
    super.key,
    required this.length,
    required this.child,
    this.initialIndex = 0,
  });
  final int length, initialIndex;
  final Widget child;
  static LiquidTabController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_TabScope>();
    if (scope == null) {
      throw FlutterError(
        'Provide a LiquidTabController or a LiquidTabs ancestor.',
      );
    }
    return scope.controller;
  }

  @override
  State<LiquidTabs> createState() => _LiquidTabsState();
}

class _LiquidTabsState extends State<LiquidTabs> {
  late LiquidTabController controller = LiquidTabController(
    length: widget.length,
    initialIndex: widget.initialIndex,
  );
  @override
  void didUpdateWidget(LiquidTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.length != widget.length) {
      final old = controller;
      controller = LiquidTabController(
        length: widget.length,
        initialIndex: old.index.clamp(0, widget.length - 1),
      );
      old.dispose();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _TabScope(controller, child: widget.child);
}

class _TabScope extends InheritedWidget {
  const _TabScope(this.controller, {required super.child});
  final LiquidTabController controller;
  @override
  bool updateShouldNotify(_TabScope oldWidget) =>
      controller != oldWidget.controller;
}

class LiquidTabView extends StatelessWidget {
  const LiquidTabView({
    super.key,
    this.controller,
    required this.children,
    this.physics,
  });
  final List<Widget> children;
  final LiquidTabController? controller;
  final ScrollPhysics? physics;
  @override
  Widget build(BuildContext context) {
    final tabs = controller ?? LiquidTabs.of(context);
    assert(children.length == tabs.length);
    return PageView(
      key: ObjectKey(tabs),
      controller: tabs._pages,
      physics: physics,
      onPageChanged: tabs._fromView,
      children: children,
    );
  }
}

/// Text, icon, or any custom foreground can be supplied directly as a tab.
class LiquidTabBar extends StatefulWidget implements PreferredSizeWidget {
  const LiquidTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.isScrollable = false,
    this.padding,
    this.indicator,
    this.indicatorWeight = 2,
    this.indicatorPadding = EdgeInsets.zero,
    this.indicatorSize = LiquidTabIndicatorSize.tab,
    this.indicatorColor,
    this.labelColor,
    this.unselectedLabelColor,
    this.labelStyle,
    this.unselectedLabelStyle,
    this.labelPadding,
    this.onTap,
    this.tabAlignment,
    this.indicatorAnimation,
    this.material,
    this.shape = const StadiumBorder(),
  }) : _isSecondary = false;

  /// Compact typography for secondary navigation.
  const LiquidTabBar.secondary({
    super.key,
    required this.tabs,
    this.controller,
    this.isScrollable = false,
    this.padding,
    this.indicator,
    this.indicatorWeight = 2,
    this.indicatorPadding = EdgeInsets.zero,
    this.indicatorSize = LiquidTabIndicatorSize.tab,
    this.indicatorColor,
    this.labelColor,
    this.unselectedLabelColor,
    this.labelStyle,
    this.unselectedLabelStyle,
    this.labelPadding,
    this.onTap,
    this.tabAlignment,
    this.indicatorAnimation,
    this.material,
    this.shape = const StadiumBorder(),
  }) : _isSecondary = true;

  final bool _isSecondary;

  final List<Widget> tabs;
  final LiquidTabController? controller;
  final bool isScrollable;
  final EdgeInsetsGeometry? padding, labelPadding;
  final Decoration? indicator;
  final double indicatorWeight;
  final EdgeInsetsGeometry indicatorPadding;
  final LiquidTabIndicatorSize indicatorSize;
  final Color? indicatorColor, labelColor, unselectedLabelColor;
  final TextStyle? labelStyle, unselectedLabelStyle;
  final ValueChanged<int>? onTap;
  final LiquidTabAlignment? tabAlignment;
  final LiquidTabAnimation? indicatorAnimation;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Size get preferredSize {
    double height = 46;
    for (final tab in tabs) {
      if (tab is PreferredSizeWidget && tab.preferredSize.height > height) {
        height = tab.preferredSize.height;
      }
    }
    return Size.fromHeight(height + indicatorWeight + (padding?.vertical ?? 0));
  }

  @override
  State<LiquidTabBar> createState() => _StripState();
}

class _StripState extends State<LiquidTabBar> {
  final _strip = GlobalKey();
  final _keys = <GlobalKey>[];
  LiquidTabController? _controller;
  Rect? _rect;
  bool _queued = false;
  bool _reveal = true;
  void _measure() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      final index = _controller!.index;
      if (index >= _keys.length) return;
      final box = _keys[index].currentContext?.findRenderObject();
      final root = _strip.currentContext?.findRenderObject();
      if (box is! RenderBox ||
          root is! RenderBox ||
          !box.hasSize ||
          !root.hasSize) {
        return;
      }
      if (_reveal &&
          widget.isScrollable &&
          widget.tabAlignment != LiquidTabAlignment.fill) {
        _reveal = false;
        final entry = _keys[index].currentContext!;
        Scrollable.of(entry, axis: Axis.horizontal).position.ensureVisible(
          box,
          alignment: .5,
          duration: _rect == null ? Duration.zero : _duration,
        );
      }
      final next = box.localToGlobal(Offset.zero, ancestor: root) & box.size;
      if (next.isFinite && _rect != next) setState(() => _rect = next);
    });
  }

  void _changed() {
    if (!mounted) return;
    setState(() => _reveal = true);
  }

  Duration get _duration => liquidReducedMotion(context)
      ? Duration.zero
      : const Duration(milliseconds: 240);

  @override
  void dispose() {
    _controller?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.controller ?? LiquidTabs.of(context);
    assert(tabs.length == widget.tabs.length);
    if (tabs != _controller) {
      _controller?.removeListener(_changed);
      _reveal = true;
      _controller = tabs..addListener(_changed);
    }
    while (_keys.length < widget.tabs.length) {
      _keys.add(GlobalKey());
    }
    if (_keys.length > widget.tabs.length) _keys.length = widget.tabs.length;
    _measure();
    final colors = LiquidPalette.of(context);
    final duration = _duration;
    final whole = widget.indicatorSize == LiquidTabIndicatorSize.tab;
    final fill =
        widget.tabAlignment == LiquidTabAlignment.fill ||
        (widget.tabAlignment == null && !widget.isScrollable);
    Widget action(int i) {
      final selected = i == tabs.index;
      final label = widget.tabs[i];
      final item = LiquidActionTarget(
        key: whole ? _keys[i] : null,
        selected: selected,
        onPressed: () {
          tabs.animateTo(i, duration: duration);
          widget.onTap?.call(i);
        },
        style: LiquidButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 0)),
          padding: WidgetStatePropertyAll(
            widget.labelPadding ?? const EdgeInsets.symmetric(horizontal: 12),
          ),
          foregroundColor: WidgetStatePropertyAll(
            selected
                ? widget.labelColor ?? colors.onSecondaryContainer
                : widget.unselectedLabelColor ?? colors.onSurface,
          ),
          textStyle: WidgetStatePropertyAll(
            (selected ? widget.labelStyle : widget.unselectedLabelStyle) ??
                TextStyle(
                  fontSize: widget._isSecondary ? 13 : 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ),
        child: Semantics(
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: whole ? label : KeyedSubtree(key: _keys[i], child: label),
        ),
      );
      return fill ? Expanded(child: item) : item;
    }

    final indicator =
        widget.indicator ??
        ShapeDecoration(
          shape: const StadiumBorder(),
          color:
              widget.indicatorColor ??
              colors.secondaryContainer.withValues(alpha: .85),
        );
    Widget strip = NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _measure();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: Stack(
          key: _strip,
          children: [
            if (_rect case final rect?)
              AnimatedPositioned.fromRect(
                rect: Rect.fromLTRB(
                  rect.left,
                  0,
                  rect.right,
                  widget.preferredSize.height - (widget.padding?.vertical ?? 0),
                ),
                duration: duration,
                curve: widget.indicatorAnimation == LiquidTabAnimation.linear
                    ? Curves.linear
                    : Curves.easeOutBack,
                child: IgnorePointer(
                  child: Padding(
                    padding: widget.indicatorPadding,
                    child: DecoratedBox(decoration: indicator),
                  ),
                ),
              ),
            Row(
              mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.tabs.length; i++) action(i),
              ],
            ),
          ],
        ),
      ),
    );
    if (widget.isScrollable && !fill) {
      strip = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: strip,
      );
    }
    return LiquidControlSurface(
      shape: widget.shape,
      material: widget.material,
      child: SizedBox(
        height: widget.preferredSize.height,
        child: Padding(
          padding: widget.padding ?? EdgeInsets.zero,
          child: Align(
            alignment: widget.tabAlignment == LiquidTabAlignment.center
                ? Alignment.center
                : AlignmentDirectional.centerStart,
            child: strip,
          ),
        ),
      ),
    );
  }
}
