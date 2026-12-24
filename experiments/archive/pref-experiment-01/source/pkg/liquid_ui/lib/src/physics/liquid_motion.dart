import 'dart:math' as math;

/// Rendering quality is independent of the chosen optical profile.
enum LiquidQuality { auto, efficient, balanced, high, reference }

/// Presentation tempo for content transitions. Spring geometry is independent.
/// Controls without a tempo-specific trajectory retain their reference motion.
enum LiquidTempo { reference, quick }

/// Immutable spring parameters, with angular frequency in radians/second
/// and dimensionless damping ratio.
final class LiquidSpringSpec {
  const LiquidSpringSpec({required this.omega, required this.zeta})
    : assert(omega > 0),
      assert(zeta > 0);

  final double omega;
  final double zeta;

  // Upstream engine.ts:493–509, pinned revision
  // 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
  static const press = LiquidSpringSpec(omega: 16, zeta: 0.6);
  static const hoverX = LiquidSpringSpec(omega: 17, zeta: 0.42);
  static const hoverY = LiquidSpringSpec(omega: 12, zeta: 0.34);
  static const slide = LiquidSpringSpec(omega: 14, zeta: 0.75);
  static const drag = LiquidSpringSpec(omega: 40, zeta: 0.999);
  static const switchTravel = LiquidSpringSpec(omega: 15, zeta: 0.7);
  static const switchDrag = LiquidSpringSpec(omega: 40, zeta: 1);

  @override
  bool operator ==(Object other) =>
      other is LiquidSpringSpec && other.omega == omega && other.zeta == zeta;
  @override
  int get hashCode => Object.hash(omega, zeta);

  static LiquidSpringSpec lerp(
    LiquidSpringSpec a,
    LiquidSpringSpec b,
    double t,
  ) => LiquidSpringSpec(
    omega: a.omega + (b.omega - a.omega) * t,
    zeta: a.zeta + (b.zeta - a.zeta) * t,
  );
}

/// Motion spec. [none] disables decorative motion, including under system
/// reduced-motion settings. The elastic preset uses upstream spring tuning.
final class LiquidMotion {
  const LiquidMotion({
    this.press = LiquidSpringSpec.press,
    this.hoverX = LiquidSpringSpec.hoverX,
    this.hoverY = LiquidSpringSpec.hoverY,
    this.enabled = true,
    this.tempo = LiquidTempo.reference,
  });

  static const elastic = LiquidMotion();
  static const quick = LiquidMotion(tempo: LiquidTempo.quick);
  static const standard = LiquidMotion(
    press: LiquidSpringSpec(omega: 16, zeta: 1),
    hoverX: LiquidSpringSpec(omega: 17, zeta: 1),
    hoverY: LiquidSpringSpec(omega: 12, zeta: 1),
  );
  static const none = LiquidMotion(enabled: false);

  final LiquidSpringSpec press;
  final LiquidSpringSpec hoverX;
  final LiquidSpringSpec hoverY;
  final bool enabled;
  final LiquidTempo tempo;

  static LiquidMotion lerp(LiquidMotion a, LiquidMotion b, double t) =>
      LiquidMotion(
        press: LiquidSpringSpec.lerp(a.press, b.press, t),
        hoverX: LiquidSpringSpec.lerp(a.hoverX, b.hoverX, t),
        hoverY: LiquidSpringSpec.lerp(a.hoverY, b.hoverY, t),
        enabled: t < 0.5 ? a.enabled : b.enabled,
        tempo: t < 0.5 ? a.tempo : b.tempo,
      );

  @override
  bool operator ==(Object other) =>
      other is LiquidMotion &&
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
final class LiquidSpringState {
  LiquidSpringState(this.x, {this.velocity = 0}) {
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
    LiquidSpringSpec spec,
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
    // A spring already at exact equilibrium cannot move. Controls often
    // advance several independent springs while only one is animating.
    // Keep the overdamped numeric-range validation on its existing path.
    if (x == target && velocity == 0 && zeta <= 1) {
      snap(target);
      return false;
    }
    final displacement = x - target;
    if (dt > 0) {
      if (zeta > 1) {
        // Stable slow root: avoids subtracting nearly equal large numbers.
        final dampingRoot = math.sqrt(zeta - 1) * math.sqrt(zeta + 1);
        final slowRoot = -omega / (zeta + dampingRoot);
        final fastRoot = -omega * (zeta + dampingRoot);
        if (!fastRoot.isFinite) {
          throw ArgumentError('Spring parameters exceed numeric range');
        }
        final fastCoefficient =
            (velocity - slowRoot * displacement) / (fastRoot - slowRoot);
        final slowCoefficient = displacement - fastCoefficient;
        final slowContribution = slowCoefficient * math.exp(slowRoot * dt);
        final fastContribution = fastCoefficient * math.exp(fastRoot * dt);
        x = target + slowContribution + fastContribution;
        velocity = slowRoot * slowContribution + fastRoot * fastContribution;
      } else if (zeta > 0.9995) {
        final coefficient = velocity + omega * displacement;
        final decay = math.exp(-omega * dt);
        // Avoid inf*0 for large pauses.
        if (decay == 0) {
          snap(target);
        } else {
          x = target + (displacement + coefficient * dt) * decay;
          velocity = (velocity - omega * coefficient * dt) * decay;
        }
      } else {
        final dampedFrequency = omega * math.sqrt(1 - zeta * zeta);
        final decay = math.exp(-zeta * omega * dt);
        if (decay == 0) {
          snap(target);
        } else {
          final coefficient =
              (velocity + zeta * omega * displacement) / dampedFrequency;
          final cosine = math.cos(dampedFrequency * dt);
          final sine = math.sin(dampedFrequency * dt);
          final delta = (displacement * cosine + coefficient * sine) * decay;
          x = target + delta;
          velocity =
              decay *
                  dampedFrequency *
                  (coefficient * cosine - displacement * sine) -
              zeta * omega * delta;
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
