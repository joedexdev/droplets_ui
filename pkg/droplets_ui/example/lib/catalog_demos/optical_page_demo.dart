import '../catalog_text.dart';
import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Alternate local page layouts used by the two pinned Sweep variants.
enum OpticalPageKind { landscape, payment, options }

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
/// mip-blur parity. The waiting interval is illustrative, not an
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
    this.kind = OpticalPageKind.landscape,
    this.palette,
    this.work = Duration.zero,
    this.optionsBuilder,
    this.optionsCode,
  }) : assert(gather || sweep),
       assert(width > 0 && width <= 640),
       assert(height > 0 && height <= 360);

  final PageWaveFrom from;
  final bool gather, sweep, compact;
  final double width, height;
  final OpticalPageKind kind;

  /// Four ordered colors, deep/vivid/light/pale, mapped to the reference
  /// spatial OKLab palette. Null selects the kit's own cosine palette.
  final List<Color>? palette;

  /// Simulated local work overlapping the optical preparation.
  final Duration work;

  /// The single live options editor, outside the local capture viewport.
  final Widget Function(BuildContext context, bool busy)? optionsBuilder;
  final String? optionsCode;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (palette != null && palette!.length != 4) {
        throw ArgumentError('Optical demo palette must contain four colors.');
      }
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
        kind: kind,
        palette: palette,
        work: work,
        optionsBuilder: optionsBuilder,
        optionsCode: optionsCode,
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
    required this.kind,
    required this.palette,
    required this.work,
    required this.optionsBuilder,
    required this.optionsCode,
  });

  final Size size;
  final PageWaveFrom from;
  final bool gather, sweep, compact;
  final OpticalPageKind kind;
  final List<Color>? palette;
  final Duration work;
  final Widget Function(BuildContext, bool)? optionsBuilder;
  final String? optionsCode;

  @override
  State<_OpticalPagePanel> createState() => _OpticalPagePanelState();
}

class _OpticalPagePanelState extends State<_OpticalPagePanel>
    with SingleTickerProviderStateMixin {
  final _boundaries = [GlobalKey(), GlobalKey()];
  final _editorBoundary = GlobalKey();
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
  Timer? _workTimer;
  Completer<void>? _workDone;
  int _order = 0;
  final _payKey = GlobalKey();
  Size _paymentSize = const Size(180, 48);

  bool get _busy => _phase != _Phase.idle || _preparing;
  bool get _grid => widget.kind != OpticalPageKind.landscape;
  bool get _payment => widget.kind == OpticalPageKind.payment;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  Rect get _controlRect => Rect.fromCenter(
    center: widget.size.center(Offset.zero),
    width: _payment
        ? _paymentSize.width
        : math.min(widget.size.width - 20, 148.0),
    height: _payment ? _paymentSize.height : 54,
  );

  PageRect get _controlRegion => (
    left: _controlRect.left,
    top: _controlRect.top,
    width: _controlRect.width,
    height: _controlRect.height,
  );

  PagePoint get _origin {
    if (!_grid) {
      return (x: widget.size.width * .53, y: widget.size.height * .54);
    }
    // sweepFrom(control, from): side leans originate at the corresponding
    // viewport edge; the ring originates beneath the centered real control.
    final c = _controlRect.center;
    return switch (widget.from) {
      PageWaveFrom.top => (x: c.dx, y: 0.0),
      PageWaveFrom.bottom => (x: c.dx, y: widget.size.height),
      PageWaveFrom.left => (x: 0.0, y: c.dy),
      PageWaveFrom.right => (x: widget.size.width, y: c.dy),
      PageWaveFrom.center => (x: c.dx, y: c.dy),
    };
  }

  PageGatherField get _gatherField => PageGatherField(
    viewportWidth: widget.size.width,
    viewportHeight: widget.size.height,
    origin: _origin,
    span: !_grid
        ? math.max(140.0, widget.size.width * .72)
        : math.min(
            widget.size.shortestSide,
            widget.from == PageWaveFrom.center
                ? _controlRect.center.dy / 1.15
                : double.infinity,
          ),
    // The live action paints over both snapshots. Let the grid bend
    // behind it, including where the idle button used to be wider.
    keep: _grid && !_payment ? _controlRegion : null,
    keepRadius: _grid ? _controlRect.height / 2 : 0,
  );

  PageWaveField get _waveField => PageWaveField(
    width: widget.size.width,
    height: widget.size.height,
    origin: _origin,
    from: widget.from,
    under: _grid && widget.from == PageWaveFrom.center ? _controlRegion : null,
  );

  bool get _currentMotionEnabled {
    final media = MediaQuery.maybeOf(context);
    return DropletTheme.of(context).motion.enabled &&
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
        oldWidget.compact != widget.compact ||
        oldWidget.kind != widget.kind ||
        oldWidget.work != widget.work ||
        !listEquals(oldWidget.palette, widget.palette) ||
        oldWidget.optionsCode != widget.optionsCode) {
      if (_busy) _end(notice: 'Preview changed · ready to replay');
      if (oldWidget.kind != widget.kind) _page = 0;
    }
  }

  bool _valid(int epoch) => mounted && epoch == _epoch;

  Future<void> _beginWork() {
    if (widget.work <= Duration.zero) return Future<void>.value();
    final done = Completer<void>();
    _workDone = done;
    _workTimer = Timer(widget.work, _finishWork);
    return done.future;
  }

  void _finishWork() {
    _workTimer?.cancel();
    _workTimer = null;
    final done = _workDone;
    _workDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _dropGather() {
    _gatherFrame = null;
    _gatherImage?.dispose();
    _gatherImage = null;
  }

  // Invalidate the outstanding task before releasing any of its published
  // resources. Pending engine operations settle in their own finally blocks.
  void _end({bool commit = false, String? notice}) {
    // Reset a discarded payment request, including an interruption caused
    // by a viewport resize during the gather. The native async button
    // then discards its pending result rather than becoming stuck on Paid.
    if (_payment && !commit && _busy && _page == 0) _order++;
    ++_epoch;
    _ticker.stop();
    _preparation?.cancel();
    _finishWork();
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

  Future<ui.Image> _capture(
    int page,
    Size expected,
    double ratio,
    ({ui.Image image, Rect rect})? editor,
  ) async {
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
    if (editor == null) return image;
    // The options row is one real interactive widget over both old and new
    // pages. Acquire it once, then include exactly its intersecting pixels in
    // each optical source; no duplicate focus nodes, callbacks or controllers.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(image.width / expected.width, image.height / expected.height);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & expected,
      Paint(),
    );
    canvas.drawImageRect(
      editor.image,
      Offset.zero &
          Size(editor.image.width.toDouble(), editor.image.height.toDouble()),
      editor.rect,
      Paint(),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(image.width, image.height);
    } finally {
      picture.dispose();
      image.dispose();
    }
  }

  Future<void> _start() async {
    if (_busy || (_payment && _page == 1)) return;
    _target = 1 - _page;
    if (_reduced && widget.work <= Duration.zero) {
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
    // Measure once before the label contracts. The wave starts at the
    // real source size and stays centered through the change to Paid.
    if (_payment) _paymentSize = _payKey.currentContext!.size!;
    final field = _waveField;
    final work = _beginWork();
    final token = PageSweepPreparation();
    _preparation = token;
    setState(() {
      _preparing = true;
      _phase = _Phase.preparing;
      _notice = null;
    });
    ui.Image? old, next;
    ({ui.Image image, Rect rect})? editor;
    PageSweepTextures? prepared;
    try {
      if (_reduced) {
        // Keep the simulated work/input contract without acquiring images.
        await work;
        if (_valid(epoch)) {
          setState(
            () => _end(
              commit: sweep,
              notice: 'Motion reduced · page changed directly',
            ),
          );
        }
        return;
      }
      // Capture after the input gate has been painted. No offstage widget
      // or synthetic replacement for an actual rendered local page.
      await WidgetsBinding.instance.endOfFrame;
      if (!_valid(epoch)) return;
      final controls =
          _editorBoundary.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      final page =
          _boundaries[_page].currentContext?.findRenderObject() as RenderBox?;
      if (controls != null && page != null) {
        final origin = page.globalToLocal(controls.localToGlobal(Offset.zero));
        editor = (
          image: await controls.toImage(pixelRatio: ratio),
          rect: origin & controls.size,
        );
        if (!_valid(epoch)) return;
      }
      old = await _capture(_page, size, ratio, editor);
      if (!_valid(epoch)) return;
      if (gather) {
        await DropletGatherSurface.precache();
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
        next = await _capture(_target, size, ratio, editor);
        if (!_valid(epoch)) return;
        await DropletSweepSurface.precache();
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
        await work;
        if (!_valid(epoch)) return;
        setState(() {
          _textures = prepared;
          prepared = null;
          // The ticker waits for both actual preparation and the minimum
          // illustrative lean. Sweep-only starts immediately.
          if (!gather) _beginWave();
        });
      }
    } catch (error, stack) {
      await work;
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
      editor?.image.dispose();
      if (identical(_preparation, token)) _preparation = null;
      _finishWork();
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
        // Upstream glass-sweep.ts: 1500ms gather -> 175ms strike blow -> wave.
        final ms = elapsed.inMicroseconds / 1000.0;
        const holdMs = 1500.0;
        const strikeMs = 175.0;
        if (ms < holdMs) {
          final p = (ms / holdMs).clamp(0.0, 1.0);
          final smooth = p * p * (3 - 2 * p);
          setState(() {
            _gatherFrame = PageGatherFrame(gather: 1.35 * smooth * p, haze: 0);
          });
        } else {
          final sp = ((ms - holdMs) / strikeMs).clamp(0.0, 1.0);
          final land = 1 - math.pow(1 - sp, 3).toDouble();
          final haze = sp * sp * (3 - 2 * sp);
          setState(() {
            _gatherFrame = PageGatherFrame(
              gather: 1.35 + (1.8 - 1.35) * land,
              haze: haze,
            );
            if (_textures != null && sp >= 1) _beginWave();
          });
        }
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

  void _resetOrder() {
    if (_busy || _page != 1) return;
    setState(() {
      _page = 0;
      _order++;
      _notice = null;
    });
  }

  Widget _gridTrigger() {
    final host = DropletPageOpticsHost.maybeOf(context, root: true);
    if (!_payment) {
      return Builder(
        builder: (btnContext) => DropletButton(
          onPressed: _busy || (host?.isSweeping ?? false)
              ? null
              : () {
                  if (host != null) {
                    setState(() => _notice = 'Sweeping · full page');
                    unawaited(
                      host.sweepFrom(
                        btnContext,
                        from: widget.from,
                        palette: widget.palette,
                        work: () => widget.work > Duration.zero
                            ? Future<void>.delayed(widget.work)
                            : null,
                        change: () {
                          if (mounted) {
                            setState(() {
                              _page = 1 - _page;
                              _notice = _reduced
                                  ? 'Motion reduced · page changed directly'
                                  : 'Sweep complete';
                            });
                          }
                        },
                        keepOrigin: false,
                      ),
                    );
                  } else {
                    unawaited(_start());
                  }
                },
          child: Text(_page == 0 ? 'Play' : 'Play it back'),
        ),
      );
    }
    final dark = CatalogAppearance.of(context).isDark;
    final success = _page == 1;
    final paint = success
        ? const Color(0xFF30D158)
        : dark
        ? CatalogAppearance.white
        : const Color(0xFF171717);
    final ink = success || dark
        ? const Color(0xFF171717)
        : CatalogAppearance.white;
    return DropletActionButton(
      key: _payKey,
      resetKey: _order,
      material: DropletMaterial.tinted(paint),
      style: DropletButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(96, 48)),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Geist',
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            height: 1.2,
          ),
        ),
        foregroundColor: WidgetStatePropertyAll(ink),
        iconColor: WidgetStatePropertyAll(ink),
      ),
      sweep: host != null
          ? DropletActionSweep(
              from: widget.from,
              palette: widget.palette,
              root: true,
              keepOrigin: true,
              onChange: () {
                if (mounted) {
                  setState(() {
                    _page = 1;
                    _notice = _reduced
                        ? 'Motion reduced · page changed directly'
                        : 'Sweep complete';
                  });
                }
              },
            )
          : null,
      onPressed: _busy || _page == 1
          ? null
          : () => host != null
                ? Future<void>.delayed(const Duration(milliseconds: 600))
                : _start(),
      icon: const Icon(CatalogIcons.arrow_upward),
      contentBuilder: (context, state, child) => switch (state.phase) {
        DropletActionPhase.running => const Text('Paying'),
        DropletActionPhase.completed => const Text('Paid'),
        _ => child,
      },
      child: const Text('Pay now'),
    );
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
                  child: _grid
                      ? _SweepGridPage(
                          index: i,
                          payment: _payment,
                          control: _controlRect,
                          code: widget.optionsCode,
                          onReset: _resetOrder,
                        )
                      : _LocalPage(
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
    final viewport = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox.fromSize(
        size: widget.size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Keep the page stack in one element slot even while
            // activating or releasing a Sweep lease.
            DropletSweepSurface(
              field: _waveField,
              textures: _textures,
              elapsed: _phase == _Phase.wave || _phase == _Phase.armed
                  ? _elapsed
                  : null,
              referencePalette: true,
              palette: widget.palette,
              child: _pageStack(),
            ),
            if (gatherImage != null)
              Positioned.fill(
                key: const ValueKey('optical-page-gather'),
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: DropletGatherSurface(
                      field: _gatherField,
                      frame: _gatherFrame,
                      source: DropletImageSource(gatherImage),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            // The originating live control stays in the same element
            // slot across both page turns. Like upstream's kept control,
            // it isn't frozen into the two captured page textures.
            if (_grid)
              Center(
                child: KeyedSubtree(
                  key: const ValueKey('optical-page-trigger'),
                  child: _gridTrigger(),
                ),
              ),
            // Announce the page turn without moving the wave origin
            // when a centered preview switches from pending to paid.
            if (_grid && !_busy && (_notice != null || _reduced))
              Positioned(
                left: 0,
                bottom: 0,
                child: Semantics(
                  liveRegion: true,
                  label: status,
                  child: const SizedBox.square(dimension: 1),
                ),
              ),
          ],
        ),
      ),
    );
    final editor = widget.optionsBuilder;
    if (editor != null &&
        widget.size.width >= 300 &&
        MediaQuery.textScalerOf(context).scale(14) <= 17.5) {
      // Reference: a 27rem stage with equal top and bottom tracks.
      // The live editor stays outside the two captured page textures;
      // its responsive wrapping must not push the wave origin down.
      return SizedBox(
        width: widget.size.width,
        height: 432,
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            alignment: Alignment.center,
            children: [
              viewport,
              Positioned(
                left: 0,
                right: 0,
                bottom: constraints.maxHeight / 2 + 24 + 24,
                child: ClipRect(
                  clipper:
                      _phase == _Phase.gather ||
                          _phase == _Phase.armed ||
                          _phase == _Phase.wave
                      ? _EditorOutsideOptics(widget.size.height / 2 - 48)
                      : null,
                  child: RepaintBoundary(
                    key: _editorBoundary,
                    child: editor(context, _busy),
                  ),
                ),
              ),
              if (_busy)
                Positioned(
                  bottom: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_phase != _Phase.idle && _workTimer == null)
                        DropletActionTarget(
                          onPressed: () => setState(
                            () => _end(
                              commit: widget.sweep,
                              notice: 'Effect skipped',
                            ),
                          ),
                          child: const Text('Skip effect'),
                        ),
                      Semantics(
                        liveRegion: true,
                        child: Text(status, style: CatalogType.labelSmall),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      width: widget.size.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.optionsBuilder != null) ...[
            widget.optionsBuilder!(context, _busy),
            const SizedBox(height: 8),
          ],
          viewport,
          if (!_grid || _phase != _Phase.idle) const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!_grid)
                DropletButton(
                  onPressed: _busy ? null : _start,
                  child: Text(
                    widget.sweep ? 'Sweep to next page' : 'Gather & release',
                  ),
                ),
              if (_phase != _Phase.idle && (!_grid || _workTimer == null))
                DropletActionTarget(
                  onPressed: () => setState(
                    () => _end(commit: widget.sweep, notice: 'Effect skipped'),
                  ),
                  child: const Text('Skip effect'),
                ),
            ],
          ),
          if (!_grid || _busy)
            Semantics(
              liveRegion: true,
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: CatalogType.labelSmall,
              ),
            ),
          if (!widget.compact) ...[
            const SizedBox(height: 3),
            Text(
              'Local rendered pages · no route navigation',
              textAlign: TextAlign.center,
              style: CatalogType.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Only the part above the local optical surface remains independently live
/// while its captured portion is already painted inside Gather/Sweep.
class _EditorOutsideOptics extends CustomClipper<Rect> {
  const _EditorOutsideOptics(this.coveredHeight);
  final double coveredHeight;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width,
    (size.height - coveredHeight).clamp(0, size.height),
  );
  @override
  bool shouldReclip(_EditorOutsideOptics old) =>
      coveredHeight != old.coveredHeight;
}

/// Opaque grid pages matching the two pinned Sweep demos. Only the page
/// content (not the persistent central trigger/outer option editor) enters
/// the capture boundary. The reset link is a real input on the paid page.
class _SweepGridPage extends StatelessWidget {
  const _SweepGridPage({
    required this.index,
    required this.payment,
    required this.control,
    required this.code,
    required this.onReset,
  });

  final int index;
  final bool payment;
  final Rect control;
  final String? code;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = CatalogAppearance.of(context);
    final dark = theme.isDark;
    final ink = dark ? CatalogAppearance.white : const Color(0xFF171717);
    final muted = dark ? const Color(0xFFA3A3A3) : const Color(0xFF525252);
    final space = control.top;
    final gap = math.min(24.0, space * .32);
    return CustomPaint(
      painter: _SweepGridPainter(
        rows: payment ? 7 : 9,
        background: dark ? const Color(0xff121315) : const Color(0xffececee),
        line: (dark ? CatalogAppearance.white : CatalogAppearance.black)
            .withValues(alpha: .1),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (payment)
            Positioned(
              left: 8,
              right: 8,
              top: 0,
              height: space,
              child: Padding(
                padding: EdgeInsets.only(bottom: gap),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      index == 0 ? r'$48.00' : 'Paid',
                      style: TextStyle(
                        color: ink,
                        height: 1.1,
                        fontSize: 36,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.8,
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: payment ? 12 : 16,
            right: payment ? 12 : 16,
            top: control.bottom + gap,
            bottom: 0,
            child: Align(
              alignment: Alignment.topCenter,
              child: payment
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: index == 0
                          ? Text(
                              'Two tickets, Friday at 20:00',
                              style: TextStyle(color: muted, fontSize: 14),
                            )
                          : DropletActionTarget(
                              onPressed: onReset,
                              style: DropletButtonStyle(
                                foregroundColor: WidgetStatePropertyAll(muted),
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.zero,
                                ),
                              ),
                              child: const Text(
                                'Back to the order',
                                style: TextStyle(
                                  fontSize: 14,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          index == 0 ? 'Page one' : 'Page two',
                          style: TextStyle(
                            color: ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (code != null)
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                code!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                  height: 16 / 12,
                                  fontFamily: 'Geist Mono',
                                ),
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SweepGridPainter extends CustomPainter {
  const _SweepGridPainter({
    required this.rows,
    required this.background,
    required this.line,
  });
  final int rows;
  final Color background, line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    const columns = 13, cell = 40.0;
    final start = Offset(
      (size.width - columns * cell) / 2,
      (size.height - rows * cell) / 2,
    );
    final paint = Paint()..strokeWidth = 1;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        final dx = (x - (columns - 1) / 2) / (columns / 2);
        final dy = (y - (rows - 1) / 2) / (rows / 2);
        final fade = ((1 - math.sqrt(dx * dx + dy * dy)) / .45).clamp(0.0, 1.0);
        if (fade <= 0) continue;
        paint.color = line.withValues(alpha: line.a * fade);
        final a = start + Offset(x * cell, y * cell);
        canvas.drawLine(a, a + const Offset(cell, 0), paint);
        canvas.drawLine(a, a + const Offset(0, cell), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweepGridPainter oldDelegate) =>
      rows != oldDelegate.rows ||
      background != oldDelegate.background ||
      line != oldDelegate.line;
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
                      child: DropletTooltip(
                        label: saved ? 'Remove saved' : 'Save',
                        announce: false,
                        child: DropletActionTarget(
                          onPressed: onSave,
                          style: DropletButtonStyle(
                            minimumSize: const WidgetStatePropertyAll(
                              Size(32, 32),
                            ),
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.zero,
                            ),
                            foregroundColor: WidgetStatePropertyAll(foreground),
                          ),
                          child: Icon(
                            saved
                                ? CatalogIcons.bookmark
                                : CatalogIcons.bookmark_border,
                            size: small ? 16 : 20,
                          ),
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
      ..color = CatalogAppearance.white.withValues(alpha: .20)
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
