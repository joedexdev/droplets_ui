/// Pinned GlassDialog's CSS linear() samples. Keep the entering overshoot
/// separate from the shorter, non-oscillating exit.
abstract final class DropletDialogMotion {
  static const enterDuration = Duration(milliseconds: 600);
  static const exitDuration = Duration(milliseconds: 150);
  static const samples = <double>[
    0,
    .094,
    .303,
    .54,
    .752,
    .914,
    1.02,
    1.076,
    1.094,
    1.089,
    1.07,
    1.048,
    1.027,
    1.011,
    1,
    .993,
    .991,
    .991,
    .993,
    .995,
    1,
  ];

  static double enterScale(double progress) {
    final x = progress.clamp(0.0, 1.0) * (samples.length - 1);
    final index = x.floor();
    if (index == samples.length - 1) return 1;
    final value =
        samples[index] + (samples[index + 1] - samples[index]) * (x - index);
    return .92 + .08 * value;
  }
}
