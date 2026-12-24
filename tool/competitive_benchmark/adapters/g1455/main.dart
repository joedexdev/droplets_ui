import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:g1455/g1455.dart';
import 'package:g1455/glass_diagnostics.dart';

import 'fixture.dart';

void main(List<String> args) => launch(args, GAdapter());

class GAdapter extends Adapter {
  GlassProxyHandle? handle;
  int builtPhase = 0;
  bool builtScroll = false;
  int? publishedPhase;
  int? publishedShift;
  int? observedGeneration;
  final surfaceKey = GlobalKey();
  RenderGlassSurface? get render {
    final root = surfaceKey.currentContext?.findRenderObject();
    RenderGlassSurface? found;
    void visit(RenderObject r) {
      if (r is RenderGlassSurface) {
        found = r;
        return;
      }
      if (found == null) r.visitChildren(visit);
    }

    if (root != null) visit(root);
    return found;
  }

  @override
  String get id => 'g1455';
  @override
  Map<String, Object?> get configuration => {
    'version': '0.5.0',
    'commit': '9b0f62827c64618648b39772117969bafa7c51a1',
    'tier': 'full',
    'finish': 'clear',
    'labelled': false,
    'travel': 'entire 320x224 stage',
    'resolution': 'upstream automatic',
    'capture': 'default retained oracle; replay one frame late',
  };
  @override
  Future<void> initialize() => GlassHost.precache(group: false, ripple: false);
  void onPublication() {
    final h = handle;
    if (h == null || observedGeneration == h.generation) return;
    observedGeneration = h.generation;
    publishedPhase = h.frame == null ? null : builtPhase;
    publishedShift = h.frame == null
        ? null
        : (builtScroll ? (builtPhase * 2) % 320 : 0);
  }

  @override
  Widget scene(FixtureFrame f) => GlassHost(
    tier: const GlassTierChoice(GlassTier.full, GlassTierReason.pinnedByHost),
    child: Builder(
      builder: (context) {
        builtPhase = f.sourcePhase;
        builtScroll = f.scroll;
        final next = GlassProxyScope.maybeOf(context);
        if (next != handle) {
          handle?.removeListener(onPublication);
          handle = next;
          handle?.addListener(onPublication);
          observedGeneration = null;
          onPublication();
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            f.source,
            GlassTravel(
              child: Stack(
                children: [
                  f.position(
                    GlassSurface(
                      key: surfaceKey,
                      borderRadius: f.radii,
                      finish: GlassFinish.clear,
                      labelled: false,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
  @override
  bool? get confirmedOptics => (render?.paintsWithOptics ?? 0) > 0;
  @override
  Map<String, Object?> diagnostics() => {
    'generation': handle?.generation,
    'publishedAtBuiltSourcePhase': publishedPhase,
    'publishedAtSourceShift': publishedShift,
    'snapshots': handle?.snapshots,
    'repacks': handle?.repacks,
    'hasProxy': handle?.frame != null,
    'opticalPaints': render?.paintsWithOptics,
    'cheapPaints': render?.paintsCheap,
    'opaquePaints': render?.paintsOpaque,
    'proxyWidth': handle?.frame?.image.width,
    'proxyHeight': handle?.frame?.image.height,
  };

  @override
  Future<Map<String, Object?>> sourceProbe(Geometry geometry) async {
    final h = handle, frame = handle?.frame;
    if (h == null || frame == null) return {'available': false};
    // The real atlas, not a second rendering of the requested source.
    // Clone before the asynchronous readback so publication/disposal can proceed.
    if (frame.layout.slots.length != 1)
      return {'available': false, 'reason': 'Expected one atlas slot'};
    final image = frame.image.clone();
    final slot = frame.layout.slots.single;
    final generation = h.generation;
    final taggedShift = publishedShift;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return {'available': false, 'generation': generation};
      final pixels = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final scores = <String, double>{};
      for (final shift in [0, 34]) {
        final target = expected(geometry, shift);
        var sum = 0, count = 0;
        // Sample the interior of the captured region, avoiding texel borders.
        for (var y = 16; y < 208; y += 4)
          for (var x = 16; x < 304; x += 4) {
            final p = Offset(x + .5, y + .5);
            if (!slot.source.deflate(2).contains(p)) continue;
            final atlas = slot.toAtlas(p);
            final ax = atlas.dx.floor(), ay = atlas.dy.floor();
            if (ax < 0 || ay < 0 || ax >= image.width || ay >= image.height)
              continue;
            // Screen pixels at the center of the actual atlas texel, rather
            // than assuming a one-to-one capture resolution.
            final q =
                slot.source.topLeft +
                (Offset(ax + .5, ay + .5) - slot.rect.topLeft) /
                    slot.pixelRatio;
            final sx = (q.dx * geometry.dpr).floor(),
                sy = (q.dy * geometry.dpr).floor();
            if (sx < 0 ||
                sy < 0 ||
                sx >= geometry.width ||
                sy >= geometry.height)
              continue;
            final a = 4 * (ay * image.width + ax),
                b = 4 * (sy * geometry.width + sx);
            for (var k = 0; k < 3; k++) {
              sum += (pixels[a + k] - target[b + k]).abs();
              count++;
            }
          }
        if (count == 0)
          return {'available': false, 'reason': 'No atlas samples mapped'};
        scores['shift$shift'] = sum / count;
      }
      final old = scores['shift0']!, current = scores['shift34']!;
      return {
        'available': true,
        'generation': generation,
        'publicationTaggedShift': taggedShift,
        'atlasPixelRatio': slot.pixelRatio,
        'atlasWidth': image.width,
        'atlasHeight': image.height,
        'oldMae': old,
        'currentMae': current,
        'classification':
            (old - current).abs() < math.max(1, math.min(old, current) * .1)
            ? 'indeterminate'
            : old < current
            ? 'closerOld'
            : 'closerCurrent',
        'note': 'Actual atlas sampled at mapped texel centers; publication follows the painted source frame, and is consumed on a later frame.',
      };
    } finally {
      image.dispose();
    }
  }
}
