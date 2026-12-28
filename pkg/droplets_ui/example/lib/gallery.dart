import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'catalog_appearance.dart';
import 'catalog_icons.dart';
import 'catalog_page.dart';
import 'destination_row.dart';

import 'package:droplets_ui/droplets_ui.dart';

import 'component_catalog.dart';

const _stage = Size(720, 420);

class DropletGallery extends StatefulWidget {
  const DropletGallery({super.key});

  @override
  State<DropletGallery> createState() => _DropletGalleryState();
}

class _DropletGalleryState extends State<DropletGallery>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  final _sceneController = DropletSceneController();
  final _policy = DropletQualityController(shedEffectsFirst: true);
  late final _WallpaperPainter _wallpaper;
  late final Widget _background;
  final _search = TextEditingController();
  String _section = 'Explore';
  bool _savedOnly = false;
  bool _moving = false;
  bool _enabled = true;
  bool _many = false;
  double _position = 0.5;
  double _bend = 1;
  double _blur = 4;
  double _dispersion = 0.12;
  double _magnify = 0;
  double _reflection = 0;
  DropletBendMode _bendMode = .edge;
  DropletQuality _quality = .auto;
  DropletRenderMode _renderer = .auto;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    _wallpaper = _WallpaperPainter(_motion);
    _background = CustomPaint(painter: _wallpaper);
  }

  bool get _shared =>
      _renderer == .explicit ||
      (_renderer == .auto && !DropletCapabilities.supportsBackdrop);

  void _setRenderer(DropletRenderMode value) {
    setState(() => _renderer = value);
  }

  void _setMoving(bool value) {
    setState(() {
      _moving = value;
      if (value) {
        _motion.repeat();
      } else {
        _motion.stop();
      }
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    _policy.dispose();
    _sceneController.dispose();
    _search.dispose();
    super.dispose();
  }

  Widget _fitStage(Widget Function(double ratio) buildStage) => LayoutBuilder(
    builder: (context, constraints) {
      // FittedBox lays out the full 720px stage even on narrow phones.
      // Match the shared texture to its final on-screen pixel footprint.
      final scale = math.min(1.0, constraints.maxWidth / _stage.width);
      final dpr = MediaQuery.devicePixelRatioOf(context);
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: buildStage(scale > 0 ? scale * dpr : dpr),
        ),
      );
    },
  );

  Widget _stageWithBackground(double ratio, List<Widget> children) {
    final foreground = Stack(fit: StackFit.expand, children: children);
    if (_shared) {
      return DropletScene.painted(
        controller: _sceneController,
        painter: _wallpaper,
        pixelRatio: ratio,
        child: foreground,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: _background),
        foreground,
      ],
    );
  }

  Widget _panel(
    Rect rect,
    DropletMaterial material,
    Widget child, {
    double radius = 28,
  }) => Positioned.fromRect(
    rect: rect,
    child: DropletCard(
      material: material,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
      renderer: _renderer,
      quality: _quality,
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => DropletAdaptiveQuality(
    controller: _policy,
    followDisplayRefreshRate: true,
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final optics = DropletOptics(
      bendMode: _bendMode,
      refraction: _bend,
      dispersion: _dispersion,
      saturation: 1.2,
      magnify: _magnify,
      reflection: _reflection,
      bezelShine: _bendMode == .bezel ? .45 : 0,
    );
    final material = DropletMaterial(
      tint: const Color(0x24FFFFFF),
      blurSigma: _blur,
      optics: optics,
    );
    const label = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 20 / 14,
    );
    return CatalogPage(
      background: const Color(0xFF111923),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DROPLETS UI  /  INTERACTIVE STUDY',
                    style: TextStyle(
                      color: Color(0xFF93E5DB),
                      letterSpacing: 2,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Light, motion, depth',
                    style: const TextStyle(
                      fontSize: 32,
                      height: 40 / 32,
                      fontWeight: FontWeight.w600,
                      color: CatalogAppearance.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Live Flutter controls over a moving, layered scene. '
                    'Compare the native backdrop, explicit image and portable fallback.',
                    style: TextStyle(color: Color(0xFFBBC8D7)),
                  ),
                  const SizedBox(height: 12),
                  DropletTextButton.icon(
                    onPressed: () => Navigator.of(context).push<void>(
                      catalogPageRoute<void>(
                        builder: (_) => const ComponentCatalog(),
                      ),
                    ),
                    icon: const Icon(CatalogIcons.widgets_outlined),
                    label: const Text('Browse component catalog'),
                  ),
                  const SizedBox(height: 20),
                  _fitStage(
                    (ratio) => SizedBox(
                      width: _stage.width,
                      height: _stage.height,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: _stageWithBackground(ratio, [
                          _panel(
                            const Rect.fromLTWH(30, 28, 360, 170),
                            material,
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'NOW EXPLORING',
                                    style: TextStyle(
                                      letterSpacing: 2,
                                      fontSize: 11,
                                      color: CatalogAppearance.white70,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Coastal escape',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w600,
                                      color: CatalogAppearance.white,
                                    ),
                                  ),
                                  Spacer(),
                                  Row(
                                    children: [
                                      Icon(
                                        CatalogIcons.wb_sunny_outlined,
                                        color: CatalogAppearance.white,
                                      ),
                                      SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          '23°  ·  Clear skies',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: CatalogAppearance.white,
                                            fontSize: 17,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _panel(
                            const Rect.fromLTWH(410, 36, 275, 156),
                            material.copyWith(tint: const Color(0x4048DAD1)),
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Ambient mode',
                                    style: TextStyle(
                                      color: CatalogAppearance.white,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Immersive glass',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: CatalogAppearance.white70,
                                          ),
                                        ),
                                      ),
                                      DropletSwitch(
                                        value: _enabled,
                                        onChanged: (v) =>
                                            setState(() => _enabled = v),
                                        semanticLabel: 'Immersive glass',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Explicit mode shares the background; live mode samples in paint order.
                          _panel(
                            Rect.fromLTWH(50 + 245 * _position, 220, 270, 118),
                            material.copyWith(blurSigma: 0),
                            const Center(
                              child: Text(
                                'Traveling lens',
                                style: TextStyle(
                                  color: CatalogAppearance.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          _panel(
                            const Rect.fromLTWH(390, 244, 265, 120),
                            material.copyWith(tint: const Color(0x354B7DFF)),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Icon(
                                    CatalogIcons.music_note,
                                    color: CatalogAppearance.white,
                                    size: 30,
                                  ),
                                  DropletButton.icon(
                                    onPressed: () =>
                                        setState(() => _enabled = !_enabled),
                                    icon: Icon(
                                      _enabled
                                          ? CatalogIcons.pause
                                          : CatalogIcons.play_arrow,
                                    ),
                                    label: Text(_enabled ? 'Pause' : 'Play'),
                                    material: const DropletMaterial(
                                      tint: Color(0x35FFFFFF),
                                    ),
                                    style: const DropletButtonStyle(
                                      foregroundColor: WidgetStatePropertyAll(
                                        CatalogAppearance.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_many)
                            Positioned(
                              left: 26,
                              top: 365,
                              right: 26,
                              height: 38,
                              child: DropletGroup.disjoint(
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    for (var i = 0; i < 8; i++)
                                      SizedBox(
                                        width: 72,
                                        height: 38,
                                        child: DropletSurface(
                                          renderer: _renderer,
                                          quality: _quality,
                                          material: material.copyWith(
                                            blurSigma: 0,
                                          ),
                                          child: Center(
                                            child: Text(
                                              '${i + 1}',
                                              style: const TextStyle(
                                                color: CatalogAppearance.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _FrameMeter(),
                  const SizedBox(height: 24),
                  Text(
                    'Rendering path',
                    style: label.copyWith(color: CatalogAppearance.white),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (value, name) in [
                        (DropletRenderMode.auto, 'Auto'),
                        (DropletRenderMode.backdrop, 'Live backdrop'),
                        (DropletRenderMode.explicit, 'Shared scene'),
                        (DropletRenderMode.fallback, 'Blur fallback'),
                      ])
                        _ModeChoice(
                          label: Text(name),
                          selected: _renderer == value,
                          onPressed: () => _setRenderer(value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _shared
                        ? 'All lenses share the painted wallpaper and reuse matching frost in the same frame.'
                        : _renderer == .fallback ||
                              !DropletCapabilities.supportsBackdrop
                        ? 'Blur fallback is active.'
                        : 'Live lenses sample the layers behind them in paint order.',
                    style: const TextStyle(color: Color(0xFFBBC8D7)),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 20,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Moving background',
                            style: TextStyle(color: CatalogAppearance.white),
                          ),
                          DropletSwitch(
                            semanticLabel: 'Moving background',
                            value: _moving,
                            onChanged: _setMoving,
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Many surfaces',
                            style: TextStyle(color: CatalogAppearance.white),
                          ),
                          DropletSwitch(
                            semanticLabel: 'Many surfaces',
                            value: _many,
                            onChanged: (v) => setState(() => _many = v),
                          ),
                        ],
                      ),
                      DropletDropdownMenu<DropletQuality>(
                        selectOnly: true,
                        width: 152,
                        label: const Text('Quality'),
                        initialSelection: _quality,
                        dropdownMenuEntries: [
                          for (final q in DropletQuality.values)
                            DropletDropdownMenuEntry(value: q, label: q.name),
                        ],
                        onSelected: (v) {
                          if (v != null) setState(() => _quality = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Optical profile',
                    style: label.copyWith(color: CatalogAppearance.white),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final mode in DropletBendMode.values)
                        _ModeChoice(
                          label: Text(mode.name),
                          selected: _bendMode == mode,
                          onPressed: () => setState(() => _bendMode = mode),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _slider(
                    'Lens position',
                    _position,
                    1,
                    (v) => setState(() => _position = v),
                  ),
                  _slider(
                    'Refraction',
                    _bend,
                    2,
                    (v) => setState(() => _bend = v),
                  ),
                  _slider(
                    'Frost sigma',
                    _blur,
                    16,
                    (v) => setState(() => _blur = v),
                  ),
                  _slider(
                    'Dispersion',
                    _dispersion,
                    1.5,
                    (v) => setState(() => _dispersion = v),
                  ),
                  _slider(
                    'Magnification',
                    _magnify,
                    .5,
                    (v) => setState(() => _magnify = v),
                  ),
                  if (_renderer == .explicit)
                    _slider(
                      'Reflection',
                      _reflection,
                      1,
                      (v) => setState(() => _reflection = v),
                    ),
                  const SizedBox(height: 28),
                  _travelControls(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _slider(
    String name,
    double value,
    double max,
    ValueChanged<double> onChanged,
  ) => Row(
    children: [
      SizedBox(
        width: 118,
        child: Text(
          name,
          style: const TextStyle(color: CatalogAppearance.white),
        ),
      ),
      Expanded(
        child: DropletSlider(value: value, max: max, onChanged: onChanged),
      ),
      SizedBox(
        width: 52,
        child: Text(
          value.toStringAsFixed(2),
          style: const TextStyle(color: CatalogAppearance.white70),
        ),
      ),
    ],
  );

  Widget _travelControls() {
    final destinations =
        [
          ('Dahab', 'Lagoons, reefs and desert trails', true),
          ('Saint Catherine', 'Sunrise above the mountains', false),
          ('Nuweiba', 'A quiet stretch of Red Sea coast', true),
        ].where(
          (destination) =>
              (!_savedOnly && _section != 'Saved' || destination.$3) &&
              destination.$1.toLowerCase().contains(_search.text.toLowerCase()),
        );
    return DropletCard(
      material: const DropletMaterial(tint: Color(0x2227A89B), blurSigma: 7),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Trip planner',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: CatalogAppearance.white,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'A practical interface using native input and selection.',
              style: TextStyle(color: CatalogAppearance.white70),
            ),
            const SizedBox(height: 16),
            DropletSegmentedButton<String>(
              segments: const [
                DropletButtonSegment(
                  value: 'Explore',
                  label: Text('Explore'),
                  icon: Icon(CatalogIcons.explore_outlined),
                ),
                DropletButtonSegment(
                  value: 'Saved',
                  label: Text('Saved'),
                  icon: Icon(CatalogIcons.bookmark_border),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (value) =>
                  setState(() => _section = value.first),
            ),
            const SizedBox(height: 12),
            DropletTextField(
              controller: _search,
              decoration: const DropletInputDecoration(
                hintText: 'Find a destination',
                leading: Icon(CatalogIcons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
            Row(
              children: [
                DropletCheckbox(
                  value: _savedOnly,
                  onChanged: (value) =>
                      setState(() => _savedOnly = value ?? false),
                ),
                const Expanded(child: Text('Only bookmarked destinations')),
              ],
            ),
            for (final destination in destinations)
              DestinationRow(
                leading: const Icon(CatalogIcons.place_outlined),
                title: Text(destination.$1),
                subtitle: Text(destination.$2),
                trailing: DropletIconButton(
                  tooltip: 'View ${destination.$1}',
                  onPressed: () => showDropletDialog<void>(
                    context: context,
                    builder: (context) => DropletAlertDialog(
                      title: Text(destination.$1),
                      content: Text(destination.$2),
                      actions: [
                        DropletTextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(CatalogIcons.arrow_forward),
                ),
              ),
            if (destinations.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('No matching destinations.'),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                DropletFilledButton(
                  onPressed: () => setState(() {
                    _section = 'Saved';
                    _savedOnly = true;
                  }),
                  child: const Text('My saved trips'),
                ),
                DropletOutlinedButton(
                  onPressed: () => setState(() {
                    _section = 'Explore';
                    _savedOnly = false;
                    _search.clear();
                  }),
                  child: const Text('Reset filters'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeChoice extends StatelessWidget {
  const _ModeChoice({
    required this.label,
    required this.selected,
    required this.onPressed,
  });
  final Widget label;
  final bool selected;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: DropletActionTarget(
      onPressed: onPressed,
      selected: selected,
      style: DropletButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14),
        ),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        foregroundColor: const WidgetStatePropertyAll(CatalogAppearance.white),
        backgroundColor: WidgetStatePropertyAll(
          selected ? const Color(0xff295653) : const Color(0xff202c38),
        ),
        overlayColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.focused) || s.contains(WidgetState.hovered)
              ? const Color(0x22ffffff)
              : CatalogAppearance.transparent,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected) ...[
            const Icon(CatalogIcons.check, size: 16),
            const SizedBox(width: 6),
          ],
          label,
        ],
      ),
    ),
  );
}

class _WallpaperPainter extends CustomPainter {
  _WallpaperPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  @override
  void paint(Canvas canvas, Size size) =>
      _paintWallpaper(canvas, size, animation.value);
  @override
  bool shouldRepaint(_WallpaperPainter oldDelegate) =>
      animation != oldDelegate.animation;
}

void _paintWallpaper(Canvas canvas, Size size, double phase) {
  final bounds = Offset.zero & size;
  final paint = Paint();
  canvas.drawRect(
    bounds,
    paint
      ..shader = const LinearGradient(
        colors: [Color(0xFF081A35), Color(0xFF1A7B8A), Color(0xFF0C2447)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(bounds),
  );
  final offset = 56 * math.sin(phase * math.pi * 2);
  for (var i = 0; i < 5; i++) {
    final path = Path()..moveTo(-100, 100 + i * 64.0);
    path.cubicTo(
      size.width * .33,
      20 + i * 86.0 + offset,
      size.width * .66,
      260 + i * 45.0 - offset,
      size.width + 100,
      62 + i * 95.0,
    );
    canvas.drawPath(
      path,
      paint
        ..shader = null
        ..color = [
          const Color(0xFF5AB6B5),
          const Color(0xFF265EC9),
          const Color(0xFFD19A60),
          const Color(0xFF154F80),
          const Color(0xFF67B2C2),
        ][i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 43,
    );
  }
  paint.style = PaintingStyle.fill;
  for (var y = 0.0; y < size.height; y += 24) {
    for (var x = 0.0; x < size.width; x += 24) {
      canvas.drawCircle(
        Offset(x + offset * .1, y),
        1.3,
        paint..color = const Color(0x55FFFFFF),
      );
    }
  }
  canvas.drawCircle(
    Offset(size.width * .76 + offset, 100),
    66,
    paint
      ..shader =
          const RadialGradient(colors: [Color(0xFFF6D899), Color(0x00F6D899)])
              .createShader(
                Rect.fromCircle(
                  center: Offset(size.width * .76 + offset, 100),
                  radius: 66,
                ),
              ),
  );
}

class _FrameMeter extends StatefulWidget {
  const _FrameMeter();
  @override
  State<_FrameMeter> createState() => _FrameMeterState();
}

class _FrameMeterState extends State<_FrameMeter> {
  final _frames = <ui.FrameTiming>[];
  int _pending = 0;
  String _label = 'Frame timing · move the lens or enable animation';
  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings);
  }

  void _timings(List<ui.FrameTiming> timings) {
    if (!mounted) return;
    _frames.addAll(timings);
    if (_frames.length > 120) _frames.removeRange(0, _frames.length - 120);
    _pending += timings.length;
    if (_pending < 30) return;
    _pending = 0;
    double p95(Iterable<int> values) {
      final sorted = values.toList()..sort();
      return sorted[(sorted.length * .95).ceil() - 1] / 1000;
    }

    final uiMs = p95(_frames.map((f) => f.buildDuration.inMicroseconds));
    final raster = p95(_frames.map((f) => f.rasterDuration.inMicroseconds));
    setState(
      () => _label =
          'Recent ${_frames.length} frames · UI p95 ${uiMs.toStringAsFixed(2)} ms '
          '· raster p95 ${raster.toStringAsFixed(2)} ms (not GPU time)',
    );
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_timings);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Text(_label, style: const TextStyle(color: Color(0xFF93E5DB)));
}
