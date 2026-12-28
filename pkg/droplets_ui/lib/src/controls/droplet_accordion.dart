part of 'droplet_expansion_tile.dart';

/// The two reference accordion layouts. Pills exchange their label for a
/// card; tiles remain full width and part from their neighbors as they open.
enum DropletAccordionVariant { pills, tiles }

/// Typed item description. [content] can contain real native controls.
@immutable
class DropletAccordionItem<T> {
  const DropletAccordionItem({
    required this.value,
    required this.title,
    required this.content,
    this.enabled = true,
    this.semanticLabel,
  });

  final T value;
  final Widget title, content;
  final bool enabled;
  final String? semanticLabel;
}

/// Reference accordion, separate from the native-compatible
/// [DropletExpansionTile]. [value] is controlled when non-null: activation
/// requests a new immutable set and animation follows only the accepted
/// value. Otherwise [initialValue] initializes local state.
///
/// By default only one item opens. With [collapsible] false, the first
/// enabled item is selected if the supplied set is empty. A finite card
/// width bounds the actual responsive layout; place a long list inside a
/// scrolling parent. Inactive content is removed after its close animation
/// unless [maintainState] is true.
///
/// Each item uses an actual radial DropletSurface, sampling a surrounding
/// DropletScene when available. Sibling layout changes do not capture or
/// stretch screenshots of the foreground.
class DropletAccordion<T> extends StatefulWidget {
  const DropletAccordion({
    super.key,
    required this.items,
    this.value,
    this.initialValue = const {},
    this.onValueChanged,
    this.variant = DropletAccordionVariant.pills,
    this.multiple = false,
    this.collapsible = true,
    this.enabled = true,
    this.maintainState = false,
    this.bounce = true,
    this.quick = false,
    this.showControls = true,
    this.maxCardWidth = 400,
    this.material,
    this.motion,
    this.semanticLabel,
  }) : assert(maxCardWidth > 0 && maxCardWidth < double.infinity);

  final List<DropletAccordionItem<T>> items;
  final Set<T>? value;
  final Set<T> initialValue;
  final ValueChanged<Set<T>>? onValueChanged;
  final DropletAccordionVariant variant;
  final bool multiple, collapsible, enabled, maintainState;
  final bool bounce, quick, showControls;
  final double maxCardWidth;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final String? semanticLabel;

  @override
  State<DropletAccordion<T>> createState() => _DropletAccordionState<T>();
}

class _DropletAccordionState<T> extends State<DropletAccordion<T>>
    with SingleTickerProviderStateMixin {
  final _tracks = <T, _AccordionTrack>{};
  final _headers = <T, FocusNode>{};
  final _panels = <T, FocusNode>{};
  late final Ticker _ticker;
  late Set<T> _local;
  Set<T> _target = {};
  Duration _last = Duration.zero;
  bool _initialized = false, _reduced = false;
  T? _pendingFocus;
  bool _hasPendingFocus = false;
  int _focusGeneration = 0;

  bool get _tiles => widget.variant == DropletAccordionVariant.tiles;
  bool get _interactive =>
      widget.enabled && (widget.value == null || widget.onValueChanged != null);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _local = Set.of(widget.initialValue);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
    _sync();
  }

  @override
  void didUpdateWidget(DropletAccordion<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != null && widget.value == null) {
      _local = Set.of(_target);
    }
    _configure();
    _sync(forceSnap: oldWidget.variant != widget.variant);
  }

  void _configure() {
    _reduced =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        !(widget.motion ?? DropletTheme.of(context).motion).enabled ||
        !TickerMode.valuesOf(context).enabled;
  }

  Set<T> _normalized(Set<T> requested) {
    final result = <T>{};
    for (final item in widget.items) {
      if (requested.contains(item.value)) {
        result.add(item.value);
        if (!widget.multiple) break;
      }
    }
    if (result.isEmpty && !widget.collapsible) {
      for (final item in widget.items) {
        if (item.enabled) {
          result.add(item.value);
          break;
        }
      }
    }
    return result;
  }

  void _sync({bool forceSnap = false}) {
    assert(
      widget.items.map((item) => item.value).toSet().length ==
          widget.items.length,
      'Accordion item values must be unique.',
    );
    final next = _normalized(widget.value ?? _local);
    final values = widget.items.map((item) => item.value).toSet();
    final previous = _target;
    final snap = !_initialized || _reduced || forceSnap;
    for (final value in _tracks.keys.toList()) {
      if (!values.contains(value)) {
        _tracks.remove(value);
        _headers.remove(value)?.dispose();
        _panels.remove(value)?.dispose();
      }
    }
    for (var i = 0; i < widget.items.length; i++) {
      final value = widget.items[i].value;
      final open = next.contains(value);
      final above = i > 0 && next.contains(widget.items[i - 1].value);
      final below =
          i + 1 < widget.items.length &&
          next.contains(widget.items[i + 1].value);
      final edges = _AccordionEdges(
        before: open
            ? 10
            : i == 0 || above
            ? 0
            : -1,
        after: open ? 10 : 0,
        top: open || i == 0 || above ? 18 : 0,
        bottom: open || i == widget.items.length - 1 || below ? 18 : 0,
      );
      _headers.putIfAbsent(
        value,
        () => FocusNode(debugLabel: 'Accordion heading'),
      );
      _panels.putIfAbsent(
        value,
        () => FocusNode(debugLabel: 'Accordion panel'),
      );
      final track = _tracks.putIfAbsent(
        value,
        () => _AccordionTrack(open, edges),
      );
      track.aim(open, edges, tiles: _tiles, snap: snap, quick: widget.quick);
    }
    _target = next;
    if (widget.value == null) _local = Set.of(next);
    if (_initialized && !forceSnap) _handoffFocus(previous, next);
    _initialized = true;
    _hasPendingFocus = false;
    if (_tracks.values.any((track) => track.moving)) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      _ticker.stop();
    }
  }

  void _handoffFocus(Set<T> previous, Set<T> next) {
    if (_tiles || setEquals(previous, next)) return;
    final opened = next.difference(previous);
    final closed = previous.difference(next);
    final generation = ++_focusGeneration;
    FocusNode? to;
    if (_hasPendingFocus && opened.contains(_pendingFocus)) {
      to = _panels[_pendingFocus];
    } else if (_hasPendingFocus && closed.contains(_pendingFocus)) {
      to = _headers[_pendingFocus];
    } else {
      final fromHeading = _headers.entries.any(
        (entry) => entry.value.hasFocus && opened.contains(entry.key),
      );
      final fromPanel = _panels.entries.any(
        (entry) => entry.value.hasFocus && closed.contains(entry.key),
      );
      if (fromHeading || fromPanel) {
        if (opened.isNotEmpty) {
          to = _panels[opened.first];
        } else if (closed.isNotEmpty) {
          to = _headers[closed.first];
        }
      }
    }
    if (to == null) return;
    final destination = to;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          generation == _focusGeneration &&
          destination.context != null &&
          destination.canRequestFocus) {
        destination.requestFocus();
      }
    });
  }

  void _request(Set<T> requested, {T? focus, bool moveFocus = false}) {
    if (!_interactive) return;
    final next = _normalized(requested);
    if (setEquals(next, _target)) return;
    _pendingFocus = focus;
    _hasPendingFocus = moveFocus;
    if (widget.value == null) {
      setState(() {
        _local = next;
        _sync();
      });
    } else {
      // A rejected controlled request may not move focus or animate.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _hasPendingFocus = false;
      });
    }
    widget.onValueChanged?.call(Set<T>.unmodifiable(next));
  }

  void _toggle(DropletAccordionItem<T> item) {
    if (!_interactive || !item.enabled) return;
    final next = Set<T>.of(_target);
    if (next.contains(item.value)) {
      if (!widget.collapsible && next.length == 1) return;
      next.remove(item.value);
    } else {
      if (!widget.multiple) next.clear();
      next.add(item.value);
    }
    _request(next, focus: item.value, moveFocus: !_tiles);
  }

  DropletAccordionItem<T>? _neighbor(int direction) {
    final i = widget.items.indexWhere((item) => _target.contains(item.value));
    if (i < 0) return null;
    for (
      var j = i + direction;
      j >= 0 && j < widget.items.length;
      j += direction
    ) {
      if (widget.items[j].enabled) return widget.items[j];
    }
    return null;
  }

  void _step(int direction) {
    final item = _neighbor(direction);
    if (item != null) _request({item.value});
  }

  void _close() {
    if (!widget.collapsible || _target.isEmpty) return;
    final focused = _target.where((value) => _panels[value]?.hasFocus ?? false);
    _request({}, focus: focused.firstOrNull ?? _target.first, moveFocus: true);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_interactive) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (!_tiles &&
        key == LogicalKeyboardKey.escape &&
        widget.collapsible &&
        _target.isNotEmpty) {
      _close();
      return KeyEventResult.handled;
    }
    final candidates = widget.items
        .where(
          (item) => item.enabled && (_tiles || !_target.contains(item.value)),
        )
        .toList();
    final current = candidates.indexWhere(
      (item) => _headers[item.value]!.hasFocus,
    );
    // Do not intercept editing arrows/Home/End inside an expanded panel.
    if (current < 0 || candidates.isEmpty) return KeyEventResult.ignored;
    int? next;
    if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = candidates.length - 1;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      next = (current - 1) % candidates.length;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      next = (current + 1) % candidates.length;
    }
    if (next == null) return KeyEventResult.ignored;
    _headers[candidates[next].value]!.requestFocus();
    return KeyEventResult.handled;
  }

  void _tick(Duration elapsed) {
    final dt = math.min(.05, (elapsed - _last).inMicroseconds / 1000000);
    _last = elapsed;
    var moving = false;
    for (final track in _tracks.values) {
      final active = track.step(
        dt,
        tiles: _tiles,
        bounce: widget.bounce,
        quick: widget.quick,
      );
      moving = moving || active;
    }
    if (!moving) _ticker.stop();
    setState(() {});
  }

  DropletMaterial _material(BuildContext context) =>
      widget.material ??
      DropletMaterial(
        tint:
            (DropletTheme.brightnessOf(context) == Brightness.dark
                    ? const Color(0xff000000)
                    : const Color(0xffffffff))
                .withValues(alpha: .6),
        blurSigma: 10.25,
        optics: const DropletOptics(
          bendMode: DropletBendMode.radial,
          frostMix: .89,
          frostEdge: 1.15,
          saturation: 1.5,
          refraction: 1,
          bendDepth: .7,
          bendCurve: 12,
          dispersion: 0,
          magnify: 0,
          light: 0,
        ),
      );

  Widget _item(
    BuildContext context,
    DropletAccordionItem<T> item,
    _AccordionTrack track,
    DropletMaterial material,
    double width,
  ) {
    final open = _target.contains(item.value);
    final progress = track.progress.x;
    final visibleHeading = _tiles || !open;
    final bodyVisible = open || progress != 0 || track.content > 0;
    final mountContent = bodyVisible || widget.maintainState;
    final compact = width < 100;
    // The desktop source reserves a 1px CSS border around its 44px trigger.
    // On phone platforms keep the full 48px native touch target instead.
    final desktopTile =
        _tiles &&
        switch (defaultTargetPlatform) {
          TargetPlatform.macOS ||
          TargetPlatform.windows ||
          TargetPlatform.linux => true,
          _ => false,
        };
    final titleStyle = TextStyle(
      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
      height: 1.5,
      letterSpacing: 0,
      fontSize: 16,
      fontWeight: _tiles ? FontWeight.w600 : FontWeight.w500,
    );
    final color = DropletPalette.of(context).onSurface;
    final header = ExcludeSemantics(
      excluding: !visibleHeading,
      child: ExcludeFocus(
        excluding: !visibleHeading,
        child: IgnorePointer(
          ignoring: !visibleHeading,
          child: Opacity(
            opacity: _tiles ? 1 : track.label,
            alwaysIncludeSemantics: true,
            child: Transform.scale(
              scale: _tiles || _reduced ? 1 : .9 + .1 * track.label,
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                expanded: open,
                label: item.semanticLabel,
                child: DropletActionTarget(
                  focusNode: _headers[item.value],
                  onPressed: _interactive && item.enabled
                      ? () => _toggle(item)
                      : null,
                  style: DropletButtonStyle(
                    overlayColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.focused)
                          ? null
                          : const Color(0x00000000),
                    ),
                    foregroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.disabled)
                          ? color.withValues(alpha: .4)
                          : color,
                    ),
                    minimumSize: WidgetStatePropertyAll(
                      Size(
                        0,
                        desktopTile
                            ? 44
                            : _tiles
                            ? 48
                            : 56,
                      ),
                    ),
                    padding: WidgetStatePropertyAll(
                      compact
                          ? const EdgeInsets.symmetric(horizontal: 4)
                          : _tiles
                          ? const EdgeInsetsDirectional.fromSTEB(24, 10, 24, 10)
                          : const EdgeInsetsDirectional.fromSTEB(14, 0, 32, 0),
                    ),
                    alignment: AlignmentDirectional.centerStart,
                    shape: const WidgetStatePropertyAll(StadiumBorder()),
                    textStyle: WidgetStatePropertyAll(titleStyle),
                  ),
                  child: compact
                      ? item.title
                      : _tiles
                      ? Row(
                          children: [
                            Expanded(child: item.title),
                            const SizedBox(width: 16),
                            Transform.rotate(
                              angle: math.pi * progress.clamp(0.0, 1.0),
                              child: const DropletSymbol(
                                DropletGlyph.down,
                                size: 18,
                                color: Color(0xFF737373),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const DropletSymbol(
                              DropletGlyph.plusCircle,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Flexible(child: item.title),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Widget body = const SizedBox.shrink();
    if (mountContent) {
      body = Offstage(
        offstage: !bodyVisible,
        child: TickerMode(
          enabled: bodyVisible,
          child: ExcludeSemantics(
            excluding: !open,
            child: ExcludeFocus(
              excluding: !open,
              child: IgnorePointer(
                ignoring: !open,
                child: Focus(
                  focusNode: _panels[item.value],
                  skipTraversal: true,
                  child: Padding(
                    padding: _tiles
                        ? const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 10)
                        : const EdgeInsets.all(28),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: _tiles ? color.withValues(alpha: .7) : color,
                        fontSize: 16,
                        height: _tiles ? 1.625 : 1.5,
                        letterSpacing: 0,
                      ),
                      child: item.content,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final opacity = track.content;
      final blurSigma = 2 * (1 - opacity);
      body = ImageFiltered(
        enabled: !_reduced && blurSigma > 0.05 && opacity > 0 && opacity < 1,
        imageFilter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: body,
      );
      if (!_tiles) {
        body = Transform.translate(
          offset: Offset(0, _reduced ? 0 : 16 * (1 - opacity)),
          child: body,
        );
      }
      body = Opacity(
        opacity: opacity,
        alwaysIncludeSemantics: true,
        child: body,
      );
    }
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final corners = _tiles
        ? BorderRadius.vertical(
            top: Radius.circular(math.max(0.0, track.top.x)),
            bottom: Radius.circular(math.max(0.0, track.bottom.x)),
          )
        : BorderRadius.circular(28);
    final face = _AccordionFaceLayout(
      tiles: _tiles,
      progress: progress,
      direction: Directionality.of(context),
      maxCardWidth: width,
      children: [header, body],
    );
    return DropletSurface(
      key: ValueKey(item.value),
      shape: RoundedRectangleBorder(
        borderRadius: corners,
        side: highContrast || material.isSolid
            ? BorderSide.none
            : BorderSide(
                // The source tiles use a .3px transmitted rim, 79% white
                // on dark glass or 8% black on light. Keep the pill treatment
                // separate until its moving geometry is also compared.
                color: !dark
                    ? const Color(0x14000000)
                    : _tiles
                    ? const Color(0xC9FFFFFF)
                    : const Color(0x47FFFFFF),
                width: 0.3,
              ),
      ),
      material: material,
      child: desktopTile
          ? Padding(padding: const EdgeInsets.all(1), child: face)
          : face,
    );
  }

  Widget _control(String label, DropletGlyph icon, VoidCallback? onPressed) {
    return SizedBox.square(
      dimension: 36,
      child: DropletButton(
        semanticLabel: label,
        motion: widget.motion,
        pull: false,
        onPressed: _interactive ? onPressed : null,
        style: const DropletButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.zero),
          minimumSize: WidgetStatePropertyAll(Size(36, 36)),
        ),
        child: DropletSymbol(icon, size: 20),
      ),
    );
  }

  Widget _controls({required bool horizontal}) {
    final buttons = [
      _control(
        'Previous',
        DropletGlyph.up,
        _neighbor(-1) == null ? null : () => _step(-1),
      ),
      _control(
        'Next',
        DropletGlyph.down,
        _neighbor(1) == null ? null : () => _step(1),
      ),
      _control('Close', DropletGlyph.close, widget.collapsible ? _close : null),
    ];
    return Visibility(
      visible: _target.isNotEmpty,
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: Flex(
        direction: horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0)
              SizedBox(width: horizontal ? 12 : 0, height: horizontal ? 0 : 12),
            buttons[i],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final material = _material(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final controls = !_tiles && widget.showControls;
            final available = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : widget.maxCardWidth + (controls ? 52 : 0);
            final inline = controls && available >= 280;
            final width = math.max(
              0.0,
              math.min(widget.maxCardWidth, available - (inline ? 52 : 0)),
            );
            final list = SizedBox(
              width: width,
              child: _AccordionListLayout(
                tiles: _tiles,
                direction: Directionality.of(context),
                before: [
                  for (final item in widget.items)
                    _tracks[item.value]!.before.x,
                ],
                after: [
                  for (final item in widget.items) _tracks[item.value]!.after.x,
                ],
                children: [
                  for (final item in widget.items)
                    _item(context, item, _tracks[item.value]!, material, width),
                ],
              ),
            );
            if (!controls) return list;
            if (inline) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _controls(horizontal: false),
                  const SizedBox(width: 16),
                  list,
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _controls(horizontal: true),
                const SizedBox(height: 12),
                list,
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    for (final node in [..._headers.values, ..._panels.values]) {
      node.dispose();
    }
    super.dispose();
  }
}

@immutable
class _AccordionEdges {
  const _AccordionEdges({
    required this.before,
    required this.after,
    required this.top,
    required this.bottom,
  });
  final double before, after, top, bottom;
}

/// Pinned glass-accordion.tsx:83–120, 299–335, 452–595.
/// Pill reversal starts from the actual visible progress and shortens the
/// remaining tween; tiles retain spring velocity on rapid retargets.
class _AccordionTrack {
  _AccordionTrack(bool open, _AccordionEdges edges)
    : open = open,
      progress = DropletSpringState(open ? 1 : 0),
      before = DropletSpringState(edges.before),
      after = DropletSpringState(edges.after),
      top = DropletSpringState(edges.top),
      bottom = DropletSpringState(edges.bottom),
      _edges = edges,
      label = open ? 0 : 1,
      content = open ? 1 : 0;

  static const _ease = Cubic(.645, .045, .355, 1);
  bool open, moving = false;
  final DropletSpringState progress, before, after, top, bottom;
  _AccordionEdges _edges;
  double label, content;
  double _time = 0, _duration = 0, _from = 0;
  double _labelFrom = 1, _contentFrom = 0;
  bool _faceMoving = false;

  void aim(
    bool next,
    _AccordionEdges edges, {
    required bool tiles,
    required bool snap,
    required bool quick,
  }) {
    final changed = open != next;
    open = next;
    final goal = open ? 1.0 : 0.0;
    final edgeChanged =
        edges.before != _edges.before ||
        edges.after != _edges.after ||
        edges.top != _edges.top ||
        edges.bottom != _edges.bottom;
    _edges = edges;
    if (snap) {
      progress.snap(goal);
      before.snap(edges.before);
      after.snap(edges.after);
      top.snap(edges.top);
      bottom.snap(edges.bottom);
      label = open ? 0 : 1;
      content = open ? 1 : 0;
      _faceMoving = moving = false;
      return;
    }
    if (changed) {
      _time = 0;
      _from = progress.x;
      _duration =
          (quick ? (open ? .3 : .25) : .45) *
          (goal - _from).abs().clamp(.08, 1.0);
      _labelFrom = label;
      _contentFrom = content;
      _faceMoving = true;
      moving = true;
    }
    if (tiles && edgeChanged) moving = true;
  }

  double _mix(double a, double b, double p) => a + (b - a) * p;
  double _unit(double t, double duration) => (t / duration).clamp(0.0, 1.0);

  bool step(
    double dt, {
    required bool tiles,
    required bool bounce,
    required bool quick,
  }) {
    if (!moving) return false;
    _time += dt;
    final goal = open ? 1.0 : 0.0;
    var geometryMoving = false;
    if (tiles) {
      final k = quick ? 545.0 : 300.0;
      final damping = quick ? (bounce ? 35.0 : 47.0) : (bounce ? 20.0 : 35.0);
      final spec = DropletSpringSpec(
        omega: math.sqrt(k),
        zeta: damping / (2 * math.sqrt(k)),
      );
      final a = progress.step(goal, spec, dt, absoluteVelocityThreshold: true);
      final b = before.step(_edges.before, spec, dt);
      final c = after.step(_edges.after, spec, dt);
      final d = top.step(_edges.top, spec, dt);
      final e = bottom.step(_edges.bottom, spec, dt);
      geometryMoving = a || b || c || d || e;
    } else {
      final p = _duration == 0 ? 1.0 : _unit(_time, _duration);
      progress.snap(_mix(_from, goal, _ease.transform(p)));
      geometryMoving = p < 1;
    }
    if (_faceMoving) {
      if (tiles) {
        final t = _unit(_time, .3);
        content = _mix(_contentFrom, goal, Curves.easeOutCubic.transform(t));
        _faceMoving = t < 1;
      } else if (open) {
        final labelTime = _unit(_time, .15);
        final contentTime = _unit(
          math.max(0.0, _time - (quick ? .1 : .15)),
          quick ? .2 : .4,
        );
        label = _mix(_labelFrom, 0, Curves.easeOut.transform(labelTime));
        content = _mix(_contentFrom, 1, Curves.easeOut.transform(contentTime));
        _faceMoving = labelTime < 1 || contentTime < 1;
      } else {
        final labelTime = _unit(
          math.max(0.0, _time - (quick ? .15 : .2)),
          quick ? .15 : .3,
        );
        final contentTime = _unit(_time, quick ? .12 : .15);
        label = _mix(_labelFrom, 1, Curves.easeOut.transform(labelTime));
        content = _mix(_contentFrom, 0, Curves.easeOut.transform(contentTime));
        _faceMoving = labelTime < 1 || contentTime < 1;
      }
    }
    moving = geometryMoving || _faceMoving;
    return moving;
  }
}
