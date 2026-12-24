import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Local, explicit-snapshot example of the real Gather and Sweep effects.
///
/// Use `gather: true, sweep: false` for the Gather-only hero, or choose
/// `from: .right` / `from: .center` for two Sweep variants. Set
/// `gather: false` for a sweep without the preparatory lean. Width and height
/// describe the desired local viewport, not the surrounding controls.
///
/// Two real opaque pages are laid out and painted, one behind the other.
/// The demo captures their RepaintBoundaries explicitly and never captures
/// the effect itself. It owns one preparation at a time. This is not a
/// Navigator transition, arbitrary live-page capture, or exact upstream
/// palette/mip-blur parity. The waiting interval is illustrative, not an
/// actual asynchronous application operation.
class OpticalPageDemo extends StatelessWidget {
  const OpticalPageDemo({
    super.key,
    this.from = PageWaveFrom.right,
    this.gather = true,
    this.sweep = true,
    this.width = 420,
    this.height = 232,
    this.compact = false,
  }) : assert(gather || sweep),
       assert(width > 0 && width <= 640),
       assert(height > 0 && height <= 360);

  final PageWaveFrom from;
  final bool gather, sweep, compact;
  final double width, height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Cap both capture dimensions even when embedded in a wide hero.
      final w = math.min(width, constraints.maxWidth).floorToDouble();
      // Compact cards in bounded parents need room for the control row.
      final h = math
          .min(
            height,
            constraints.hasBoundedHeight
                ? math.max(0.0, constraints.maxHeight - (compact ? 80 : 112))
                : height,
          )
          .floorToDouble();
      if (w < 180 || h < 120) {
        return const Center(child: Text('More space needed for preview'));
      }
      return _OpticalPagePanel(
        size: Size(w, h),
        from: from,
        gather: gather,
        sweep: sweep,
        compact: compact,
      );
    },
  );
}

enum _Phase { idle, preparing, gather, armed, wave }

class _OpticalPagePanel extends StatefulWidget {
  const _OpticalPagePanel({
    required this.size,
    required this.from,
    required this.gather,
    required this.sweep,
    required this.compact,
  });

  final Size size;
  final PageWaveFrom from;
  final bool gather, sweep, compact;

  @override
  State<_OpticalPagePanel> createState() => _OpticalPagePanelState();
}

class _OpticalPagePanelState extends State<_OpticalPagePanel>
    with SingleTickerProviderStateMixin {
  final _boundaries = [GlobalKey(), GlobalKey()];
  final _saved = [false, false];
  late final Ticker _ticker;
  int _page = 0, _target = 1, _epoch = 0;
  int _armedTicks = 0;
  bool _preparing = false, _reduced = false;
  _Phase _phase = _Phase.idle;
  Duration _elapsed = Duration.zero;
  String? _notice;
  PageSweepPreparation? _preparation;
  PageSweepTextures? _textures;
  ui.Image? _gatherImage;
  PageGatherFrame? _gatherFrame;

  bool get _busy => _phase != _Phase.idle || _preparing;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  PagePoint get _origin =>
      (x: widget.size.width * .53, y: widget.size.height * .54);

  PageGatherField get _gatherField => PageGatherField(
    viewportWidth: widget.size.width,
    viewportHeight: widget.size.height,
    origin: _origin,
    span: math.max(140.0, widget.size.width * .72),
  );

  PageWaveField get _waveField => PageWaveField(
    width: widget.size.width,
    height: widget.size.height,
    origin: _origin,
    from: widget.from,
  );

  bool get _currentMotionEnabled {
    final media = MediaQuery.maybeOf(context);
    return LiquidTheme.of(context).motion.enabled &&
        !(media?.disableAnimations ?? false) &&
        !(media?.accessibleNavigation ?? false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = !_currentMotionEnabled;
    if (reduced && !_reduced && _busy) {
      _end(
        commit: widget.sweep,
        notice: 'Motion reduced · page changed directly',
      );
    }
    _reduced = reduced;
  }

  @override
  void didUpdateWidget(_OpticalPagePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.size != widget.size ||
        oldWidget.from != widget.from ||
        oldWidget.gather != widget.gather ||
        oldWidget.sweep != widget.sweep ||
        oldWidget.compact != widget.compact) {
      if (_busy) _end(notice: 'Preview changed · ready to replay');
    }
  }

  bool _valid(int epoch) => mounted && epoch == _epoch;

  void _dropGather() {
    _gatherFrame = null;
    _gatherImage?.dispose();
    _gatherImage = null;
  }

  // Invalidate the outstanding task before releasing any of its published
  // resources. Pending engine operations settle in their own finally blocks.
  void _end({bool commit = false, String? notice}) {
    ++_epoch;
    _ticker.stop();
    _preparation?.cancel();
    _dropGather();
    _textures?.dispose();
    _textures = null;
    if (commit) _page = _target;
    _phase = _Phase.idle;
    _elapsed = Duration.zero;
    _notice = notice;
    // _preparing stays true until the async operation actually settles.
  }

  @override
  void dispose() {
    _end();
    _ticker.dispose();
    super.dispose();
  }

  Future<ui.Image> _capture(int page, Size expected, double ratio) async {
    final boundary =
        _boundaries[page].currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null || !boundary.attached || boundary.size != expected) {
      throw StateError('Local page is not ready for capture.');
    }
    final image = await boundary.toImage(pixelRatio: ratio);
    if (image.width * image.height > 520000) {
      image.dispose();
      throw StateError('Local page exceeds snapshot budget.');
    }
    return image;
  }

  Future<void> _start() async {
    if (_busy) return;
    _target = 1 - _page;
    if (_reduced) {
      setState(() {
        if (widget.sweep) _page = _target;
        _notice = widget.sweep
            ? 'Motion reduced · page changed directly'
            : 'Motion reduced · effect skipped';
      });
      return;
    }
    final epoch = ++_epoch;
    final size = widget.size;
    final ratio = MediaQuery.devicePixelRatioOf(context) >= 1.5 ? 1.5 : 1.0;
    final gather = widget.gather, sweep = widget.sweep;
    final field = _waveField;
    final token = PageSweepPreparation();
    _preparation = token;
    setState(() {
      _preparing = true;
      _phase = _Phase.preparing;
      _notice = null;
    });
    ui.Image? old, next;
    PageSweepTextures? prepared;
    try {
      // Capture after the input gate has been painted. No offstage widget
      // or synthetic replacement for an actual rendered local page.
      await WidgetsBinding.instance.endOfFrame;
      if (!_valid(epoch)) return;
      old = await _capture(_page, size, ratio);
      if (!_valid(epoch)) return;
      if (gather) {
        await LiquidGatherSurface.precache();
        if (!_valid(epoch)) return;
        setState(() {
          _gatherImage = old!.clone();
          _gatherFrame = PageGatherFrame(gather: 0, haze: 0);
          _phase = _Phase.gather;
          _elapsed = Duration.zero;
        });
        _ticker.start();
      }
      if (sweep) {
        // The other page is painted under the opaque current page, with
        // stable keys. The capture boundary excludes Gather and Sweep.
        await WidgetsBinding.instance.endOfFrame;
        if (!_valid(epoch)) return;
        next = await _capture(_target, size, ratio);
        if (!_valid(epoch)) return;
        await LiquidSweepSurface.precache();
        if (!_valid(epoch)) return;
        prepared = await PageSweepTextures.prepare(
          field: field,
          oldPage: old,
          newPage: next,
          cancellation: token,
          maxTrackedPixels: 3000000,
        );
        if (!_valid(epoch)) return;
        if (prepared == null) {
          throw StateError('Texture preparation cancelled.');
        }
        setState(() {
          _textures = prepared;
          prepared = null;
          // The ticker waits for both actual preparation and the minimum
          // illustrative lean. Sweep-only starts immediately.
          if (!gather) _beginWave();
        });
      }
    } catch (error, stack) {
      if (_valid(epoch)) {
        debugPrint('OpticalPageDemo unavailable: $error\n$stack');
        setState(
          () => _end(
            commit: sweep,
            notice: sweep
                ? 'Optics unavailable · page changed directly'
                : 'Optics unavailable · try again',
          ),
        );
      }
    } finally {
      prepared?.dispose();
      old?.dispose();
      next?.dispose();
      if (identical(_preparation, token)) _preparation = null;
      if (mounted) setState(() => _preparing = false);
    }
  }

  void _beginWave() {
    // Arm at zero while the old live page is still visible. This avoids
    // exposing the new page for a frame while FutureBuilder receives the
    // already-prepared shader program. Both sources are immutable.
    _ticker.stop();
    _dropGather();
    _phase = _Phase.armed;
    _armedTicks = 0;
    _elapsed = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    if (!mounted) return;
    if (_phase == _Phase.gather) {
      if (!widget.sweep) {
        final frame = PageGatherFrame.at(elapsed, _gatherField.reach);
        setState(() {
          if (frame == null) {
            _end(notice: 'Gather complete');
          } else {
            _gatherFrame = frame;
          }
        });
      } else {
        // A bounded illustrative hold/strike on the caller's real clock.
        // No claim that the demo reproduces the original async route turn.
        final t = (elapsed.inMicroseconds / 650000).clamp(0.0, 1.0);
        final eased = t * t * (3 - 2 * t);
        setState(() {
          _gatherFrame = PageGatherFrame(gather: 1.5 * eased, haze: .8 * eased);
          if (_textures != null && t >= 1) _beginWave();
        });
      }
    } else if (_phase == _Phase.armed) {
      if (++_armedTicks >= 2) {
        setState(() {
          _ticker.stop();
          _page = _target;
          _phase = _Phase.wave;
          _elapsed = Duration.zero;
          _ticker.start();
        });
      }
    } else if (_phase == _Phase.wave) {
      setState(() {
        if (_waveField.at(elapsed).done) {
          _end(notice: 'Sweep complete');
        } else {
          _elapsed = elapsed;
        }
      });
    }
  }

  String get _status {
    if (_phase == _Phase.armed) return 'Ready · opening wave';
    if (_phase == _Phase.wave) return 'Sweeping · live destination';
    if (_phase == _Phase.gather) {
      return widget.sweep
          ? 'Gathering · preparing the next page'
          : 'Gathering · releasing ripple';
    }
    if (_preparing) return 'Preparing local snapshots';
    return _notice ??
        (_reduced
            ? 'Reduced motion · direct change'
            : 'Explicit local snapshots');
  }

  Widget _pageStack() => Stack(
    fit: StackFit.expand,
    children: [
      for (final i in [1 - _page, _page])
        Positioned.fill(
          key: ValueKey(i),
          child: IgnorePointer(
            ignoring: _busy || i != _page,
            child: ExcludeFocus(
              excluding: _busy || i != _page,
              child: ExcludeSemantics(
                excluding: _busy || i != _page,
                child: RepaintBoundary(
                  key: _boundaries[i],
                  child: _LocalPage(
                    index: i,
                    saved: _saved[i],
                    compact: widget.compact,
                    onSave: () {
                      if (!_busy && i == _page) {
                        setState(() => _saved[i] = !_saved[i]);
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final gatherImage = _gatherImage;
    final status = _status;
    return SizedBox(
      width: widget.size.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox.fromSize(
              size: widget.size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Keep the page stack in one element slot even while
                  // activating or releasing a Sweep lease.
                  LiquidSweepSurface(
                    field: _waveField,
                    textures: _textures,
                    elapsed: _phase == _Phase.wave || _phase == _Phase.armed
                        ? _elapsed
                        : null,
                    bandColor: widget.from == PageWaveFrom.center
                        ? const Color(0xB8F4B5FF)
                        : const Color(0xB880DFFF),
                    child: _pageStack(),
                  ),
                  if (gatherImage != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: LiquidGatherSurface(
                            field: _gatherField,
                            frame: _gatherFrame,
                            source: LiquidImageSource(gatherImage),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              LiquidButton(
                onPressed: _busy ? null : _start,
                child: Text(
                  widget.sweep ? 'Sweep to next page' : 'Gather & release',
                ),
              ),
              if (_phase != _Phase.idle)
                TextButton(
                  onPressed: () => setState(
                    () => _end(commit: widget.sweep, notice: 'Effect skipped'),
                  ),
                  child: const Text('Skip effect'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              status,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 3),
            Text(
              'Local rendered pages · no route navigation',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _LocalPage extends StatelessWidget {
  const _LocalPage({
    required this.index,
    required this.saved,
    required this.compact,
    required this.onSave,
  });

  final int index;
  final bool saved, compact;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final coast = index == 0;
    final title = coast ? 'Northern coast' : 'Desert dusk';
    final foreground = coast
        ? const Color(0xFFF2FEFA)
        : const Color(0xFFFFF4E7);
    return CustomPaint(
      painter: _LandscapePainter(coast),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final small =
              compact ||
              constraints.maxHeight < 170 ||
              constraints.maxWidth < 220;
          final pad = small ? 10.0 : 18.0;
          return Padding(
            padding: EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'FIELD NOTES  /  0${index + 1}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground,
                          fontSize: small ? 9 : 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    // Real interactive page state, kept per page by the
                    // parent. Avoid a transient ink ripple in captured pixels.
                    Semantics(
                      button: true,
                      toggled: saved,
                      label: saved ? 'Remove saved $title' : 'Save $title',
                      child: IconButton(
                        tooltip: saved ? 'Remove saved' : 'Save',
                        visualDensity: VisualDensity.compact,
                        onPressed: onSave,
                        color: foreground,
                        iconSize: small ? 16 : 20,
                        icon: Icon(
                          saved ? Icons.bookmark : Icons.bookmark_border,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          coast ? '01 — THE WATER' : '02 — THE LAND',
                          style: TextStyle(
                            color: foreground.withValues(alpha: .8),
                            letterSpacing: 1.1,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          style: TextStyle(
                            color: foreground,
                            fontSize: small ? 23 : 30,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                        if (!small)
                          Text(
                            coast
                                ? 'Still water, distant horizons'
                                : 'Warm light, quiet ridgelines',
                            style: TextStyle(
                              color: foreground.withValues(alpha: .86),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Opaque original vector artwork, actually painted as the page background.
/// Contrasting contour lines and fine detail make the refraction visible.
class _LandscapePainter extends CustomPainter {
  const _LandscapePainter(this.coast);
  final bool coast;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: coast
              ? const [Color(0xFF123C54), Color(0xFF207D89), Color(0xFF0D343C)]
              : const [Color(0xFF6A3849), Color(0xFFC77D59), Color(0xFF573043)],
        ).createShader(rect),
    );
    final sun = Offset(size.width * .73, size.height * .31);
    canvas.drawCircle(
      sun,
      size.shortestSide * .19,
      Paint()
        ..color = coast ? const Color(0xFFB6F1D7) : const Color(0xFFFFD8A0),
    );
    for (var i = 0; i < 4; i++) {
      final path = Path()..moveTo(0, size.height * (.40 + .13 * i));
      for (var j = 0; j <= 40; j++) {
        final x = j / 40;
        final y =
            .40 +
            .13 * i +
            .085 * math.sin(x * (coast ? 8 : 5) + i * .72) +
            .038 * math.sin(x * 17 + i * 1.2);
        path.lineTo(x * size.width, y * size.height);
      }
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      final colors = coast
          ? const [
              Color(0xFF438A9C),
              Color(0xFF276C79),
              Color(0xFF194F60),
              Color(0xFF153842),
            ]
          : const [
              Color(0xFFB67664),
              Color(0xFF99545B),
              Color(0xFF75424F),
              Color(0xFF4C3043),
            ];
      canvas.drawPath(path, Paint()..color = colors[i]);
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: .20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    for (var i = 0; i < 13; i++) {
      final path = Path();
      for (var j = 0; j <= 40; j++) {
        final x = j / 40;
        final y = .43 + .038 * i + .045 * math.sin(x * 11 + i * .48);
        if (j == 0) {
          path.moveTo(x * size.width, y * size.height);
        } else {
          path.lineTo(x * size.width, y * size.height);
        }
      }
      canvas.drawPath(path, line);
    }
    // Small high-frequency registration marks are part of the real page.
    for (var i = 0; i < 9; i++) {
      final x = size.width * (.57 + i * .04);
      canvas.drawLine(
        Offset(x, size.height * .9),
        Offset(x, size.height * .93),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_LandscapePainter oldDelegate) =>
      coast != oldDelegate.coast;
}
