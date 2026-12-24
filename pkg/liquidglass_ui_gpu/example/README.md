# Optional Liquid UI GPU native validation

This example exercises the opt-in `liquidglass_ui_gpu` transport, not the normal
interactive Gallery. Its `lib/main.dart` deliberately directs developers to
`lib/production_benchmark.dart` and the native integration tests.

The optional backend is experimental and requires actual supported GPU
capability. The portable runtime shader package remains the application
default. Follow [native stage/device prerequisites](../../../docs/optional-gpu-native-readiness.md)
and [matched benchmark protocol](tool/PRODUCTION_BENCHMARK.md) in a fresh,
isolated prepared stage. Do not aim benchmark setup at this live checkout or
an archived evidence directory. A successful analyzer or fallback run is not
a native GPU speed or fidelity claim.
