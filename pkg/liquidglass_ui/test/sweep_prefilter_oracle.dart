// Independent byte-domain reference for the pinned Sweep prefilter.
// Test-only: deliberately does not import the runtime plan or shader helper.
import 'dart:math' as math;
import 'dart:typed_data';

final class SweepOracleImage {
  SweepOracleImage(this.width, this.height, this.rgba) {
    if (width < 1 || height < 1 || rgba.length != width * height * 4) {
      throw ArgumentError('Invalid oracle image.');
    }
  }
  final int width, height;
  final Uint8List rgba;

  factory SweepOracleImage.make(
    int width,
    int height,
    List<int> Function(int x, int y) rgb,
  ) {
    final bytes = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        final color = rgb(x, y);
        bytes[i] = color[0];
        bytes[i + 1] = color[1];
        bytes[i + 2] = color[2];
        bytes[i + 3] = 255;
      }
    }
    return SweepOracleImage(width, height, bytes);
  }

  int at(int x, int y, int c) =>
      rgba[((y.clamp(0, height - 1)) * width + x.clamp(0, width - 1)) * 4 + c];

  List<int> get red => [for (var i = 0; i < rgba.length; i += 4) rgba[i]];

  /// Exact rational texel overlap, not the shader's floating-point geometry.
  /// For POT levels it is the conventional 2x2 box; NPOT is a documented
  /// explicit area-average policy, not a claim about WebGL generateMipmap.
  SweepOracleImage half() {
    final dw = math.max(1, width ~/ 2), dh = math.max(1, height ~/ 2);
    final denominator = width * height;
    return SweepOracleImage.make(dw, dh, (x, y) {
      final left = x * width, right = (x + 1) * width;
      final top = y * height, bottom = (y + 1) * height;
      final sum = [0, 0, 0];
      for (var sy = top ~/ dh; sy * dh < bottom; sy++) {
        final wy = math.min(bottom, (sy + 1) * dh) - math.max(top, sy * dh);
        for (var sx = left ~/ dw; sx * dw < right; sx++) {
          final wx = math.min(right, (sx + 1) * dw) - math.max(left, sx * dw);
          for (var c = 0; c < 3; c++) {
            sum[c] += at(sx, sy, c) * wx.toInt() * wy.toInt();
          }
        }
      }
      return [for (final s in sum) (s / denominator).round()];
    });
  }

  /// Independent bilinear clamp sampler in byte space.
  double linear(double u, double v, int c) {
    final sx = u * width - .5, sy = v * height - .5;
    final x = sx.floor(), y = sy.floor();
    final dx = sx - x, dy = sy - y;
    final a = at(x, y, c), b = at(x + 1, y, c);
    final d = at(x, y + 1, c), e = at(x + 1, y + 1, c);
    return a * (1 - dx) * (1 - dy) +
        b * dx * (1 - dy) +
        d * (1 - dx) * dy +
        e * dx * dy;
  }

  /// Literal finite normalized convolution of integer samples, clamped.
  /// Rounding occurs once per axis, as on an RGBA8 framebuffer.
  SweepOracleImage gaussian(double sigma, {required bool vertical}) {
    sigma = math.max(sigma, .01);
    final radius = math.min(48, (sigma * 3).ceil());
    final kernel = List.generate(
      radius * 2 + 1,
      (i) => math.exp(-math.pow(i - radius, 2) / (2 * sigma * sigma)),
    );
    final weight = kernel.fold(0.0, (sum, value) => sum + value);
    return SweepOracleImage.make(width, height, (x, y) {
      final sum = [0.0, 0.0, 0.0];
      for (var i = -radius; i <= radius; i++) {
        final w = kernel[i + radius];
        for (var c = 0; c < 3; c++) {
          sum[c] += at(vertical ? x : x + i, vertical ? y + i : y, c) * w;
        }
      }
      return [for (final s in sum) (s / weight).round()];
    });
  }

  /// renderer.ts:633–667 with the explicit area-average mip policy.
  SweepOracleImage prefilter(double sigmaPx) {
    final factor = math.max(1, (sigmaPx / 5).round());
    final dw = math.max(1, (width / factor).round());
    final dh = math.max(1, (height / factor).round());
    final lod = math.log(factor) / math.log(2);
    // Keep the complete tiny CPU fixture chain for an independent oracle.
    // Runtime implementation is rolling, not this test-only allocation.
    final pyramid = [this];
    while (pyramid.last.width > 1 || pyramid.last.height > 1) {
      pyramid.add(pyramid.last.half());
    }
    final i0 = math.min(lod.floor(), pyramid.length - 1);
    final i1 = math.min(i0 + 1, pyramid.length - 1);
    final t = i0 == i1 ? 0.0 : lod - i0;
    final a = pyramid[i0], b = pyramid[i1];
    final copied = SweepOracleImage.make(dw, dh, (x, y) {
      final u = (x + .5) / dw, v = (y + .5) / dh;
      return [
        for (var c = 0; c < 3; c++)
          (a.linear(u, v, c) * (1 - t) + b.linear(u, v, c) * t).round(),
      ];
    });
    final sigma = math.max(.01, sigmaPx / factor);
    return copied
        .gaussian(sigma, vertical: false)
        .gaussian(sigma, vertical: true);
  }
}
