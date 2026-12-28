import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'catalog_actions.dart';
import 'catalog_appearance.dart';
import 'catalog_icons.dart';
import 'catalog_text.dart';

const _ink = Color(0xFF111923);
const _muted = Color(0xFFBBC8D7);
const _accent = Color(0xFF93E5DB);
const _glass = DropletMaterial(tint: Color(0x24FFFFFF));

/// A responsive, interactive gallery of the signature controls. All optical
/// widgets here use the public package, rather than gallery-only simulations.
class MotionStudio extends StatefulWidget {
  const MotionStudio({super.key});

  @override
  State<MotionStudio> createState() => _MotionStudioState();
}

class _MotionStudioState extends State<MotionStudio> {
  final _scene = DropletSceneController();
  final _policy = DropletQualityController(shedEffectsFirst: true);
  // Stable identity: changing selection must not invalidate the retained scene.
  final Widget _background = const CustomPaint(painter: _StudioBackdrop());
  int _position = 1;
  bool _shared = true;
  DropletQuality _quality = DropletQuality.auto;

  @override
  void dispose() {
    _scene.dispose();
    _policy.dispose();
    super.dispose();
  }

  void _select(int? value) {
    if (value != null && value != _position) {
      setState(() => _position = value);
    }
  }

  @override
  Widget build(BuildContext context) => DropletAdaptiveQuality(
    controller: _policy,
    followDisplayRefreshRate: true,
    child: DropletTheme(
      data: DropletTheme.of(context)
          .copyWith(material: _glass, quality: _quality),
      child: ColoredBox(
        color: _ink,
        child: SafeArea(
          child: SingleChildScrollView(
            key: const ValueKey('studio-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Builder(
                  builder: (context) {
                    final effective = DropletAdaptiveQuality.resolve(
                      context,
                      _quality,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DROPLETS UI / MOTION STUDIO',
                          style: TextStyle(
                            color: _accent,
                            letterSpacing: 1.8,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Glass in motion',
                          style: CatalogType.headlineLarge.copyWith(
                            color: CatalogAppearance.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Change the selection, drag a segment, and bring '
                          'three optical bodies together.',
                          style: TextStyle(color: _muted),
                        ),
                        const SizedBox(height: 16),
                        _StudioPolicy(
                          requested: _quality,
                          effective: effective,
                          onChanged: (value) =>
                              setState(() => _quality = value),
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final motion = _motionPanel();
                            final cohesion = _CohesionPanel(quality: _quality);
                            // Keep real control sizes on phones; no FittedBox.
                            if (constraints.maxWidth >= 820) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: motion),
                                  const SizedBox(width: 16),
                                  Expanded(child: cohesion),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                motion,
                                const SizedBox(height: 16),
                                cohesion,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Rendering notes',
                          style: TextStyle(
                            color: CatalogAppearance.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'The moving lens refracts its background; its '
                          'foreground labels stay crisp. A retained scene '
                          'shares only the background, not previously painted '
                          'glass. Cohesion is a bounded explicit-source union '
                          'of three shapes, not a general widget-group merge.',
                          style: TextStyle(color: _muted),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _motionPanel() => _StudioPanel(
    index: '01',
    title: 'Traveling lens',
    description: 'Spring-driven geometry and one shared toolbar body.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            key: const ValueKey('studio-motion-stage'),
            height: 278,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                // The foreground establishes the actual stage layout. The
                // optical lens changes its local rect, not a transformed image.
                final slot = (w - 24) / 3;
                const heights = [54.0, 68.0, 54.0];
                final centers = List.generate(
                  3,
                  (i) => Offset(12 + slot * (i + .5), 51),
                );
                final target = Rect.fromCenter(
                  center: centers[_position],
                  width: slot * (_position == 1 ? .94 : .78),
                  height: heights[_position],
                );
                final foreground = Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    SizedBox(
                      height: 112,
                      width: w,
                      child: DropletAnimatedLens<dynamic>(
                        key: const ValueKey('studio-lens'),
                        target: target,
                        material: _glass,
                        child: Stack(
                          children: [
                            for (var i = 0; i < centers.length; i++)
                              Positioned.fromRect(
                                rect: Rect.fromCenter(
                                  center: centers[i],
                                  width: slot * .74,
                                  height: 48,
                                ),
                                child: Center(
                                  child: Text(
                                    '0${i + 1}',
                                    style: TextStyle(
                                      fontSize: 19,
                                      color: i == _position
                                          ? CatalogAppearance.white
                                          : CatalogAppearance.white60,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: DropletSlidingSegmentedControl<int>(
                        key: const ValueKey('studio-segments'),
                        children: const {
                          0: Text('Near'),
                          1: Text('Center'),
                          2: Text('Far'),
                        },
                        groupValue: _position,
                        onValueChanged: _select,
                        semanticLabel: 'Lens position',
                        material: _glass,
                        thumbColor: const Color(0xB544637B),
                        backgroundColor: const Color(0x4D08182C),
                      ),
                    ),
                    DropletButtonGroup(
                      key: const ValueKey('studio-toolbar'),
                      material: _glass,
                      semanticLabel: 'Lens actions',
                      children: [
                        DropletButtonGroupItem(
                          semanticLabel: 'Previous lens',
                          onPressed: _position > 0
                              ? () => _select(_position - 1)
                              : null,
                          child: const Icon(CatalogIcons.arrow_back),
                        ),
                        const DropletButtonGroupSeparator(),
                        DropletButtonGroupItem(
                          semanticLabel: 'Reset lens',
                          onPressed: () => _select(1),
                          reveal: w >= 360 ? 'Reset' : null,
                          child: const Icon(CatalogIcons.refresh),
                        ),
                        const DropletButtonGroupSeparator(),
                        DropletButtonGroupItem(
                          semanticLabel: 'Next lens',
                          onPressed: _position < 2
                              ? () => _select(_position + 1)
                              : null,
                          child: const Icon(CatalogIcons.arrow_forward),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                );
                return _shared
                    ? DropletScene(
                        controller: _scene,
                        background: _background,
                        child: foreground,
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [_background, foreground],
                      );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Position ${_position + 1} / 3',
          key: const ValueKey('studio-position'),
          style: const TextStyle(color: _accent, fontWeight: FontWeight.w600),
        ),
        CatalogToggle(
          key: const ValueKey('studio-shared'),
          title: const Text('Retained scene'),
          subtitle: Text(
            _shared
                ? 'Shared, static background'
                : DropletCapabilities.supportsBackdrop
                ? 'Standalone · live shader filter supported'
                : 'Standalone · portable blur fallback',
          ),
          value: _shared,
          onChanged: (value) => setState(() => _shared = value),
        ),
      ],
    ),
  );
}

class _StudioPolicy extends StatelessWidget {
  const _StudioPolicy({
    required this.requested,
    required this.effective,
    required this.onChanged,
  });

  final DropletQuality requested, effective;
  final ValueChanged<DropletQuality> onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF1D2B38),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quality: ${requested.name} to ${effective.name}',
                key: const ValueKey('studio-policy-value'),
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Text(
                'Frame build/raster policy · not GPU timing',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
          DropletDropdownMenu<DropletQuality>(
            key: const ValueKey('studio-quality'),
            initialSelection: requested,
            selectOnly: true,
            dropdownMenuEntries: [
              for (final quality in DropletQuality.values)
                DropletDropdownMenuEntry(value: quality, label: quality.name),
            ],
            onSelected: (value) {
              if (value != null) onChanged(value);
            },
          ),
        ],
      ),
    ),
  );
}

class _CohesionPanel extends StatefulWidget {
  const _CohesionPanel({required this.quality});
  final DropletQuality quality;

  @override
  State<_CohesionPanel> createState() => _CohesionPanelState();
}

class _CohesionPanelState extends State<_CohesionPanel> {
  ui.Image? _image;
  Object? _error;
  double _separation = .08;
  double _smoothness = 16;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    ui.Image? image;
    try {
      final recorder = ui.PictureRecorder();
      const _StudioBackdrop().paint(Canvas(recorder), const Size(720, 360));
      final picture = recorder.endRecording();
      try {
        image = await picture.toImage(720, 360);
      } finally {
        picture.dispose();
      }
      // Preparation failure is shown honestly instead of a fake glass image.
      await DropletCohesionSurface.precache(_glass);
      if (!mounted) return;
      setState(() => _image = image);
      image = null;
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      image?.dispose();
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _StudioPanel(
    index: '02',
    title: 'Bounded cohesion',
    description: 'One smooth optical field from three ordered primitives.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 190,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                final body = Rect.fromLTWH(
                  size.width * .10,
                  48,
                  size.width * .34,
                  70,
                );
                final center = Offset(
                  body.right + 13 + _separation * size.width * .15,
                  78,
                );
                final geometry = DropletCohesionGeometry(
                  shapes: [
                    DropletCohesionShape.roundedRect(
                      body,
                      corners: BorderRadius.circular(30),
                    ),
                    DropletCohesionShape.circle(center: center, radius: 25),
                    DropletCohesionShape.circle(
                      center: center + Offset(31 + _separation * 13, 16),
                      radius: 19,
                    ),
                  ],
                  smoothness: _smoothness,
                  opticalFrame: body,
                );
                final image = _image;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (image != null)
                      RawImage(image: image, fit: BoxFit.fill)
                    else
                      const CustomPaint(painter: _StudioBackdrop()),
                    if (image != null)
                      DropletCohesionSurface(
                        key: const ValueKey('studio-cohesion-stage'),
                        outputSize: size,
                        geometry: geometry,
                        source: DropletImageSource(image),
                        material: _glass,
                        quality: widget.quality,
                        shadow: const DropletMergedShadow(
                          opacity: .14,
                          softness: 10,
                          offset: 6,
                        ),
                      )
                    else
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _error == null
                                ? 'Preparing retained optical source…'
                                : 'Cohesion unavailable: $_error',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: CatalogAppearance.white,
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
        const SizedBox(height: 12),
        _parameter(
          'Separation',
          _separation,
          1,
          const ValueKey('studio-separation'),
          (value) => setState(() => _separation = value),
        ),
        _parameter(
          'Smoothness',
          _smoothness,
          24,
          const ValueKey('studio-smoothness'),
          (value) => setState(() => _smoothness = value),
        ),
        const Text(
          'Drag to separate the shapes. Adjust the union radius; zero '
          'gives a hard union. The source image is retained.',
          style: TextStyle(color: _muted, fontSize: 13),
        ),
      ],
    ),
  );

  Widget _parameter(
    String name,
    double value,
    double max,
    Key key,
    ValueChanged<double> onChanged,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(name),
          Text(
            value.toStringAsFixed(max == 1 ? 2 : 0),
            style: const TextStyle(color: _accent),
          ),
        ],
      ),
      DropletSlider(
        key: key,
        value: value,
        max: max,
        onChanged: onChanged,
        semanticFormatterCallback: (v) => '$name ${v.toStringAsFixed(2)}',
      ),
    ],
  );
}

class _StudioPanel extends StatelessWidget {
  const _StudioPanel({
    required this.index,
    required this.title,
    required this.description,
    required this.child,
  });

  final String index, title, description;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: const Color(0xFF192531),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xFF304353)),
        borderRadius: BorderRadius.circular(24),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            index,
            style: const TextStyle(
              color: _accent,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: const TextStyle(
              fontSize: 22,
              color: CatalogAppearance.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(color: _muted)),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

/// A deterministic, contrasting optical test scene. The same painter is used
/// for the actual background and the bounded explicit source.
class _StudioBackdrop extends CustomPainter {
  const _StudioBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF18334A), Color(0xFF287F86), Color(0xFF17294A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect);
    canvas.drawRect(rect, paint);
    const bands = [
      Color(0xFF79C5BB),
      Color(0xFF3D66A5),
      Color(0xFFD99B68),
      Color(0xFF253B6B),
    ];
    for (var i = 0; i < bands.length; i++) {
      final y = size.height * (.14 + .20 * i);
      final path = Path()
        ..moveTo(-20, y)
        ..cubicTo(
          size.width * .24,
          y + size.height * .30,
          size.width * .69,
          y - size.height * .27,
          size.width + 20,
          y + size.height * .05,
        );
      canvas.drawPath(
        path,
        paint
          ..shader = null
          ..style = PaintingStyle.stroke
          ..color = bands[i]
          ..strokeWidth = size.height * .11,
      );
    }
    paint.style = PaintingStyle.fill;
    for (var i = 1; i < 24; i++) {
      for (var j = 1; j < 12; j++) {
        canvas.drawCircle(
          Offset(size.width * i / 24, size.height * j / 12),
          size.shortestSide * .004,
          paint..color = const Color(0x55FFFFFF),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StudioBackdrop oldDelegate) => false;
}
