# Native Flutter GPU probe (research only)

This isolated project investigates Flutter GPU capabilities, synthetic texture
round-trips, optical shader comparison, and Windows-native workload timing.
It is not the application Gallery or a production dependency. Portable Runtime
Shaders remain the default renderer in `pkg/liquidglass_ui`.

The normal `lib/main.dart` is the synthetic texture probe;
`lib/optics_comparison.dart` and `lib/windows_benchmark.dart` are explicitly
scoped experiments. Shader inputs/bundle are maintained by the repository
[shader generator](../../tool/generate_shaders.dart).

Use the reviewed Flutter/Dart SDK and a supported native GPU context, following
the [renderer evidence and limits](../../docs/performance.md) and the
[pinned native probe CI steps](../../.github/workflows/ci.yml). Do not
regenerate historical trial files, treat fallback as a GPU pass, or compare
timings from different optical quality/source paths. Keep any new device
measurements separate from archived evidence.
