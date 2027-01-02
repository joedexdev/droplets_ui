import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_production_gpu_candidate/production_gpu_candidate.dart';
import 'package:droplets_ui/droplets_ui.dart';

import '../../../pkg/droplets_ui_gpu/example/integration_test/production_gpu_harness.dart';

typedef _Profile = ProductionGpuProfile;

const _uniform = productionGpuUniform;
const _asymmetric = productionGpuAsymmetric;

const _frost = DropletMaterial(
  tint: Color(0x3DC2E5FF),
  blurSigma: 7,
  optics: DropletOptics(magnify: .12, saturation: 1.5, thickness: 38.4),
);
const _profiles = [
  _Profile('edge', DropletMaterial.clear, .reference, 1, _uniform),
  _Profile(
    'edge-asymmetric-dpr2',
    DropletMaterial.clear,
    .reference,
    2,
    _asymmetric,
  ),
  _Profile(
    'radial',
    DropletMaterial(
      tint: Color(0x25FFFFFF),
      optics: DropletOptics(bendMode: .radial, magnify: .2, dispersion: .4),
    ),
    .reference,
    1,
    _asymmetric,
  ),
  _Profile(
    'bezel',
    DropletMaterial(
      tint: Color(0x20FFFFFF),
      optics: DropletOptics(
        bendMode: .bezel,
        bezelDepth: 18,
        bezelZoom: 1.4,
        bezelShine: .5,
        dispersion: .8,
      ),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'reflection',
    DropletMaterial(
      tint: Color(0x15FFFFFF),
      optics: DropletOptics(reflection: .7, reflectionReach: 45),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile('frost-efficient', _frost, .efficient, 1, _uniform),
  _Profile('frost-balanced', _frost, .balanced, 1, _uniform),
  _Profile('frost-reference', _frost, .reference, 1, _uniform),
  _Profile(
    'clear-blur',
    DropletMaterial(
      tint: Color(0x20FFFFFF),
      optics: DropletOptics(clearBlur: 1.2, clearBlurEdge: 1, frostEdge: 1.5),
    ),
    .reference,
    1,
    _uniform,
  ),
];

Future<ProductionGpuAdapter> _loadCandidate() async {
  final adapter = await ProductionGpuCandidate.load();
  return (
    setSource: adapter.setSource,
    render: adapter.render,
    close: adapter.close,
  );
}

Widget _candidateFrame(ui.Image image, ShapeBorder shape, Widget child) =>
    CandidateSurfaceImage(image: image, shape: shape, child: child);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'full production optical profile transport and immutable source/output lifetime',
    (tester) async {
      await runProductionGpuProfileSuite(
        tester,
        profiles: _profiles,
        loadAdapter: _loadCandidate,
        frameBuilder: _candidateFrame,
        readGpuPixels: productionGpuRgba,
        resultDir: productionGpuResultDir,
      );
    },
  );
}
