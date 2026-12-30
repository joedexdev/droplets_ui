import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'catalog_actions.dart';
import 'catalog_appearance.dart';
import 'catalog_icons.dart';
import 'catalog_page.dart';
import 'catalog_text.dart';

import 'package:droplets_ui/droplets_ui.dart';

import 'components_gallery.dart';
import 'docs_main.dart';
import 'gallery.dart';
import 'motion_studio.dart';

/// The ordinary example opens the documentation; the optical lab and
/// diagnostic gallery remain available in a dedicated route and target.
void main() => runApp(
  DropletDocsApp(
    diagnosticsBuilder: (context) => const DropletBrightness(
      brightness: Brightness.dark,
      child: GalleryShell(),
    ),
  ),
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xff192531),
    textStyle: const TextStyle(
      color: Color(0xffeeeeee),
      fontSize: 14,
      fontFamilyFallback: catalogFontFallback,
    ),
    pageRouteBuilder: catalogRouteFactory,
    builder: (context, child) => DropletBrightness(
      brightness: Brightness.dark,
      child: DropletNotificationHost(child: child!),
    ),
    home: const GalleryShell(),
  );
}

class GalleryShell extends StatefulWidget {
  const GalleryShell({super.key});
  @override
  State<GalleryShell> createState() => _GalleryShellState();
}

class _GalleryShellState extends State<GalleryShell> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => CatalogPage(
    behindBar: _tab == 3,
    body: switch (_tab) {
      0 => const DropletGallery(),
      1 => const OpticalLab(),
      2 => const MotionStudio(),
      _ => const ComponentsGallery(),
    },
    bottomBar: DropletNavigationBar(
      material: const DropletMaterial(tint: Color(0xB52A414D), blurSigma: 6),
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        DropletDestination(
          icon: Icon(CatalogIcons.layers_outlined),
          label: 'Gallery',
        ),
        DropletDestination(
          icon: Icon(CatalogIcons.science_outlined),
          label: 'Optical lab',
        ),
        DropletDestination(
          icon: Icon(CatalogIcons.motion_photos_on_outlined),
          label: 'Motion studio',
        ),
        DropletDestination(
          icon: Icon(CatalogIcons.widgets_outlined),
          label: 'Components',
        ),
      ],
    ),
  );
}

enum RenderMode { baseline, explicit, filter }

class OpticalLab extends StatefulWidget {
  const OpticalLab({super.key});
  @override
  State<OpticalLab> createState() => _OpticalLabState();
}

class _OpticalLabState extends State<OpticalLab> {
  static const width = 512.0;
  static const height = 288.0;
  ui.Image? _image;
  ui.FragmentShader? _shader;
  ui.FragmentShader? _filterShader;
  Object? _error;
  RenderMode _mode = .baseline;
  double _center = 0.5;
  double _refraction = 24;
  bool _flip = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    ui.Image? image;
    ui.FragmentShader? shader;
    ui.FragmentShader? filterShader;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paintFixture(canvas, const Size(width, height));
      final picture = recorder.endRecording();
      try {
        image = await picture.toImage(width.toInt(), height.toInt());
      } finally {
        picture.dispose();
      }
      final program = await ui.FragmentProgram.fromAsset('shaders/optics.frag');
      shader = program.fragmentShader();
      if (ui.ImageFilter.isShaderFilterSupported) {
        filterShader = program.fragmentShader();
      }
      if (!mounted) return;
      setState(() {
        _image = image;
        _shader = shader;
        _filterShader = filterShader;
        _mode = .explicit;
      });
      image = null;
      shader = null;
      filterShader = null;
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      image?.dispose();
      shader?.dispose();
      filterShader?.dispose();
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    _filterShader?.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final shader = _mode == .filter ? _filterShader : _shader;
    final supported = ui.ImageFilter.isShaderFilterSupported;
    Widget scene = image == null
        ? CustomPaint(painter: const FixturePainter())
        : RawImage(
            image: image,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.none,
          );
    if (image != null && shader != null && _mode != .baseline) {
      shader
        ..setFloat(0, width)
        ..setFloat(1, height)
        ..setFloat(2, _center)
        ..setFloat(3, _refraction)
        ..setFloat(4, 0.7)
        ..setFloat(5, _flip ? 1 : 0);
      if (_mode == .filter && supported) {
        scene = ImageFiltered(
          imageFilter: ui.ImageFilter.shader(
            shader,
            filterQuality: FilterQuality.low,
          ),
          child: scene,
        );
      } else if (_mode == .explicit) {
        shader.setImageSampler(0, image);
        scene = CustomPaint(painter: ShaderPainter(shader));
      }
    }
    return CatalogPage(
      header: DropletAppBar(title: const Text('Droplets UI · optical lab')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Shader filter: ${supported ? 'available' : 'unavailable'}'),
          if (_error != null) Text('Shader load failed: $_error'),
          const Text(
            'Phase 0: synthetic input, provisional optics, no parity claim.',
          ),
          const SizedBox(height: 12),
          DropletSegmentedButton<RenderMode>(
            segments: [
              const DropletButtonSegment(
                value: RenderMode.baseline,
                label: Text('Baseline'),
              ),
              DropletButtonSegment(
                value: RenderMode.explicit,
                label: const Text('Explicit'),
                enabled: _shader != null,
              ),
              DropletButtonSegment(
                value: RenderMode.filter,
                label: const Text('Filter'),
                enabled: _filterShader != null && supported,
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (selection) =>
                setState(() => _mode = selection.single),
          ),
          const SizedBox(height: 12),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: width,
                height: height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    scene,
                    const Center(
                      child: IgnorePointer(
                        child: Text(
                          'Crisp foreground',
                          style: TextStyle(
                            color: CatalogAppearance.white,
                            shadows: [
                              Shadow(
                                blurRadius: 5,
                                color: CatalogAppearance.black,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Text('Lens position'),
          DropletSlider(
            value: _center,
            min: 0.25,
            max: 0.75,
            onChanged: (v) => setState(() => _center = v),
          ),
          const Text('Refraction (fixture pixels)'),
          DropletSlider(
            value: _refraction,
            max: 48,
            onChanged: (v) => setState(() => _refraction = v),
          ),
          CatalogToggle(
            title: const Text('Invert input Y (orientation probe)'),
            value: _flip,
            onChanged: (v) => setState(() => _flip = v),
          ),
          const DropletSurface(
            material: .frosted,
            padding: EdgeInsets.all(12),
            child: Text('Portable fallback surface'),
          ),
        ],
      ),
    );
  }
}

void paintFixture(Canvas canvas, Size size) {
  final paint = Paint();
  const colors = [
    Color(0xfff44336),
    Color(0xff009688),
    Color(0xff3f51b5),
    Color(0xffffc107),
  ];
  for (var y = 0; y < 2; y++) {
    for (var x = 0; x < 2; x++) {
      canvas.drawRect(
        Rect.fromLTWH(
          x * size.width / 2,
          y * size.height / 2,
          size.width / 2,
          size.height / 2,
        ),
        paint..color = colors[y * 2 + x],
      );
    }
  }
  for (var x = 0.0; x < size.width; x += 16) {
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      paint
        ..color = CatalogAppearance.white70
        ..strokeWidth = 1,
    );
  }
  canvas.drawRect(
    const Rect.fromLTWH(12, 12, 64, 20),
    paint..color = CatalogAppearance.black,
  );
  canvas.drawCircle(
    Offset(size.width - 30, size.height - 30),
    12,
    paint..color = CatalogAppearance.white,
  );
}

class FixturePainter extends CustomPainter {
  const FixturePainter();
  @override
  void paint(Canvas canvas, Size size) => paintFixture(canvas, size);
  @override
  bool shouldRepaint(FixturePainter oldDelegate) => false;
}

class ShaderPainter extends CustomPainter {
  const ShaderPainter(this.shader);
  final ui.FragmentShader shader;
  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  @override
  bool shouldRepaint(ShaderPainter oldDelegate) => true;
}
