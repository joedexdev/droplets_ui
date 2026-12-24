import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_ui/src/geometry/liquid_geometry.dart';
import 'package:liquid_ui/src/physics/liquid_motion.dart';

void main() {
  group('geometry', () {
    LiquidField box(double x, double y) => LiquidGeometry.roundedRect(
      x: x,
      y: y,
      halfWidth: 20,
      halfHeight: 10,
      radius: 5,
    );

    test('signed distances and analytic gradients', () {
      expect(box(0, 0).distance, -10);
      expect(box(20, 0).distance, 0);
      expect(box(23, 0).distance, 3);
      final corner = box(20, 10);
      expect(corner.distance, closeTo(math.sqrt(50) - 5, 1e-10));
      expect(corner.dx, closeTo(math.sqrt(0.5), 1e-10));
      expect(corner.dy, closeTo(math.sqrt(0.5), 1e-10));
      expect(box(-23, 0).dx, -1);
    });

    test(
      'smooth union forms a neck and gradient matches finite differences',
      () {
        LiquidField union(double x, double y) => LiquidGeometry.melt(
          LiquidGeometry.circle(x: x + 11, y: y, radius: 10),
          LiquidGeometry.circle(x: x - 11, y: y, radius: 10),
          6,
        );
        expect(union(0, 0).distance, closeTo(-0.5, 1e-10));
        expect(union(0, 0).dx, closeTo(0, 1e-10));
        const epsilon = 1e-4;
        final field = union(0.3, 2);
        expect(
          field.dx,
          closeTo(
            (union(0.3 + epsilon, 2).distance -
                    union(0.3 - epsilon, 2).distance) /
                (2 * epsilon),
            1e-7,
          ),
        );
        expect(
          field.dy,
          closeTo(
            (union(0.3, 2 + epsilon).distance -
                    union(0.3, 2 - epsilon).distance) /
                (2 * epsilon),
            1e-7,
          ),
        );
        expect(LiquidGeometry.cohesionSoftness(1), 2);
        expect(LiquidGeometry.cohesionSoftness(3), closeTo(3.6, 1e-10));
        expect(LiquidGeometry.cohesionSoftness(48), 6);
      },
    );

    test('bounds account for cumulative optical and deformation reach', () {
      final result = LiquidGeometry.samplingBounds(
        bounds: (left: 0, top: 0, right: 20, bottom: 10),
        deformation: 2,
        unionExpansion: 1.5,
        blurSupport: 4,
        opticalReach: 8,
        shadowReach: 10,
        shadowOffsetY: 6,
      );
      expect(result.left, -16.5);
      expect(result.top, -20.5);
      expect(result.right, 36.5);
      expect(result.bottom, 30.5);
    });
  });

  group('spring', () {
    test('reference analytic press sample', () {
      final state = LiquidSpringState(0);
      state.step(1, LiquidSpringSpec.press, 0.1);
      // Direct analytic solution at t=0.1, x0=0, v0=0, omega=16, zeta=.6.
      final e = math.exp(-0.96);
      expect(
        state.x,
        closeTo(1 - e * (math.cos(1.28) + 0.75 * math.sin(1.28)), 1e-10),
      );
      expect(state.velocity, closeTo(20 * e * math.sin(1.28), 1e-10));
    });

    test('same trajectory at different refresh rates before settling', () {
      for (final spec in [
        LiquidSpringSpec.press,
        const LiquidSpringSpec(omega: 16, zeta: 1),
        const LiquidSpringSpec(omega: 16, zeta: 2),
      ]) {
        final once = LiquidSpringState(0)..step(1, spec, 0.2);
        for (final frames in [12, 18, 24]) {
          final state = LiquidSpringState(0);
          for (var i = 0; i < frames; i++) {
            state.step(1, spec, 0.2 / frames);
          }
          expect(state.x, closeTo(once.x, 1e-9));
          expect(state.velocity, closeTo(once.velocity, 1e-9));
        }
      }
    });

    test('retarget preserves velocity and a long pause settles', () {
      final state = LiquidSpringState(0)..step(1, LiquidSpringSpec.press, 0.08);
      final before = (x: state.x, v: state.velocity);
      state.step(0, LiquidSpringSpec.press, 0);
      expect(state.x, before.x);
      expect(state.velocity, before.v);
      state.step(0, LiquidSpringSpec.press, 0.001);
      expect(state.x, greaterThan(before.x));
      expect(state.step(0, LiquidSpringSpec.press, 100), isFalse);
      expect(state.x, 0);
      expect(state.velocity, 0);
    });

    test('invalid elapsed time is rejected', () {
      expect(
        () => LiquidSpringState(0).step(1, LiquidSpringSpec.press, -1),
        throwsArgumentError,
      );
    });
    test('exact equilibrium stays settled without changing validation', () {
      for (final spec in [
        LiquidSpringSpec.press,
        LiquidSpringSpec.switchDrag,
        const LiquidSpringSpec(omega: 16, zeta: 2),
      ]) {
        for (final target in [-2.5, -0.0, 0.0, 4.5]) {
          final state = LiquidSpringState(target);
          for (final dt in [0.0, 1 / 120, 1 / 60, 100.0]) {
            expect(state.step(target, spec, dt), isFalse);
            expect(state.x, target);
            expect(state.x.isNegative, target.isNegative);
            expect(state.velocity, 0);
          }
          expect(() => state.step(target, spec, -1), throwsArgumentError);
          expect(
            () => state.step(target, spec, double.nan),
            throwsArgumentError,
          );
        }
      }
      final moving = LiquidSpringState(0, velocity: 3);
      expect(moving.step(0, LiquidSpringSpec.press, 1 / 60), isTrue);
      expect(moving.x, greaterThan(0));
    });
  });
}
