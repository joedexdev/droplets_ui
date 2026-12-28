import 'dart:math' as math;

/// Rendering quality is independent of the chosen optical profile.
enum DropletQuality { auto, efficient, balanced, high, reference }

/// Presentation tempo for content transitions. Spring geometry is independent.
/// Controls without a tempo-specific trajectory retain their reference motion.
enum DropletTempo { reference, quick }

/// Immutable spring parameters, with angular frequency in radians/second
/// and dimensionless damping ratio.
final class DropletSpringSpec {
  const DropletSpringSpec({required this.omega, required this.zeta})
    : assert(omega > 0),
      assert(zeta > 0);

  final double omega;
  final double zeta;

  // Upstream engine.ts:493–509, pinned revision
  // 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
  static const press = DropletSpringSpec(omega: 16, zeta: 0.6);
  static const hoverX = DropletSpringSpec(omega: 17, zeta: 0.42);
  static const hoverY = DropletSpringSpec(omega: 12, zeta: 0.34);
  static const slide = DropletSpringSpec(omega: 14, zeta: 0.75);
  static const drag = DropletSpringSpec(omega: 40, zeta: 0.999);
  static const switchTravel = DropletSpringSpec(omega: 15, zeta: 0.7);
  static const switchDrag = DropletSpringSpec(omega: 40, zeta: 1);

  @override
  bool operator ==(Object other) =>
      other is DropletSpringSpec && other.omega == omega && other.zeta == zeta;
  @override
  int get hashCode => Object.hash(omega, zeta);

  static DropletSpringSpec lerp(
    DropletSpringSpec a,
    DropletSpringSpec b,
    double t,
  ) => DropletSpringSpec(
    omega: a.omega + (b.omega - a.omega) * t,
    zeta: a.zeta + (b.zeta - a.zeta) * t,
  );
}

/// Motion spec. [none] disables decorative motion, including under system
/// reduced-motion settings. The elastic preset uses upstream spring tuning.
final class DropletMotion {
  const DropletMotion({
    this.press = DropletSpringSpec.press,
    this.hoverX = DropletSpringSpec.hoverX,
    this.hoverY = DropletSpringSpec.hoverY,
    this.enabled = true,
    this.tempo = DropletTempo.reference,
  });

  static const elastic = DropletMotion();
  static const quick = DropletMotion(tempo: DropletTempo.quick);
  static const standard = DropletMotion(
    press: DropletSpringSpec(omega: 16, zeta: 1),
    hoverX: DropletSpringSpec(omega: 17, zeta: 1),
    hoverY: DropletSpringSpec(omega: 12, zeta: 1),
  );
  static const none = DropletMotion(enabled: false);

  final DropletSpringSpec press;
  final DropletSpringSpec hoverX;
  final DropletSpringSpec hoverY;
  final bool enabled;
  final DropletTempo tempo;

  static DropletMotion lerp(DropletMotion a, DropletMotion b, double t) =>
      DropletMotion(
        press: DropletSpringSpec.lerp(a.press, b.press, t),
        hoverX: DropletSpringSpec.lerp(a.hoverX, b.hoverX, t),
        hoverY: DropletSpringSpec.lerp(a.hoverY, b.hoverY, t),
        enabled: t < 0.5 ? a.enabled : b.enabled,
        tempo: t < 0.5 ? a.tempo : b.tempo,
      );

  @override
  bool operator ==(Object other) =>
      other is DropletMotion &&
      other.press == press &&
      other.hoverX == hoverX &&
      other.hoverY == hoverY &&
      other.enabled == enabled &&
      other.tempo == tempo;
  @override
  int get hashCode => Object.hash(press, hoverX, hoverY, enabled, tempo);
}

/// Retargetable analytic state: x is in caller units; velocity is units/sec.
/// The upstream near-critical approximation is retained on the underdamped
/// side. The exact overdamped solution extends the upstream solver.
final class DropletSpringState {
  DropletSpringState(this.x, {this.velocity = 0}) {
    if (!x.isFinite || !velocity.isFinite) {
      throw ArgumentError('Non-finite initial spring state');
    }
  }

  double x;
  double velocity;

  void snap(double target) {
    if (!target.isFinite) throw ArgumentError.value(target, 'target');
    x = target;
    velocity = 0;
  }

  /// Advances by actual elapsed seconds. Returns true while moving.
  /// The thresholds match engine.ts:319–325. Control-specific absolute
  /// velocity thresholds can be requested for upstream switch/slider parity.
  bool step(
    double target,
    DropletSpringSpec spec,
    double dt, {
    bool absoluteVelocityThreshold = false,
  }) {
    final omega = spec.omega;
    final zeta = spec.zeta;
    if (!target.isFinite ||
        !dt.isFinite ||
        dt < 0 ||
        !omega.isFinite ||
        omega <= 0 ||
        !zeta.isFinite ||
        zeta <= 0 ||
        !x.isFinite ||
        !velocity.isFinite) {
      throw ArgumentError('Invalid spring step');
    }
    final d = x - target;
    if (dt > 0) {
      if (zeta > 1) {
        // Stable slow root: avoids subtracting nearly equal large numbers.
        final q = math.sqrt(zeta - 1) * math.sqrt(zeta + 1);
        final r1 = -omega / (zeta + q);
        final r2 = -omega * (zeta + q);
        if (!r2.isFinite) {
          throw ArgumentError('Spring parameters exceed numeric range');
        }
        final c2 = (velocity - r1 * d) / (r2 - r1);
        final c1 = d - c2;
        final a = c1 * math.exp(r1 * dt);
        final b = c2 * math.exp(r2 * dt);
        x = target + a + b;
        velocity = r1 * a + r2 * b;
      } else if (zeta > 0.9995) {
        final b = velocity + omega * d;
        final e = math.exp(-omega * dt);
        // Avoid inf*0 for large pauses.
        if (e == 0) {
          snap(target);
        } else {
          x = target + (d + b * dt) * e;
          velocity = (velocity - omega * b * dt) * e;
        }
      } else {
        final wd = omega * math.sqrt(1 - zeta * zeta);
        final e = math.exp(-zeta * omega * dt);
        if (e == 0) {
          snap(target);
        } else {
          final b = (velocity + zeta * omega * d) / wd;
          final c = math.cos(wd * dt);
          final s = math.sin(wd * dt);
          final delta = (d * c + b * s) * e;
          x = target + delta;
          velocity = e * wd * (b * c - d * s) - zeta * omega * delta;
        }
      }
    }
    final scale = math.max(1.0, target.abs());
    final settled =
        (x - target).abs() < 5e-4 * scale &&
        velocity.abs() < 0.005 * (absoluteVelocityThreshold ? 1 : scale);
    if (settled) snap(target);
    return !settled;
  }
}
