# Optional Flutter GPU resource reuse experiment

Source inspection of the pinned Flutter 3.50 SDK:

- `engine/src/flutter/lib/gpu/lib/src/texture.dart`: Texture.fromImage
  wraps compatible GPU-backed storage without copying; storage lives as long
  as either wrapper lives. The asynchronous Picture/RepaintBoundary.toImage
  APIs are required; synchronous capture is not guaranteed to have a texture.
  The imported source is suitable for sampling, not necessarily rendering into.
- `engine/src/flutter/lib/gpu/context.cc`: GPU requires Impeller and must
  be enabled by the application manifest/experimental flag.
- `engine/src/flutter/lib/gpu/lib/src/context.dart`: Flutter GPU cannot
  target the framework's onscreen texture; offscreen output is required.
- `engine/src/flutter/lib/gpu/lib/src/command_buffer.dart`: command buffers
  are single submission. `command_buffer.cc` forwards backend completion
  through a Dart callback. The GLES backend
  (`impeller/renderer/backend/gles/command_buffer_gles.cc`) completes deferred
  reactor operations; callback latency cannot be assumed to be a hardware
  execution fence.
- `engine/src/flutter/lib/gpu/lib/src/buffer.dart`: host-visible buffer
  overwrite is supported and non-coherent writes require flush. This alone
  does not establish safe mutation while a previously submitted draw may
  still access the buffer.
- `packages/flutter_tools/lib/src/commands/run.dart` and `test.dart`
  register `--enable-flutter-gpu`; the Windows release build command does
  not register it. Compilation alone does not prove enabled runtime support.

`lib/reusable_gpu_optics.dart` retains immutable pipeline, vertex buffer
and imported source texture. Each draw creates a fresh uniform buffer,
command buffer and output texture. It rejects concurrent draw/source
mutation, and refuses subsequent use after submission failure or timeout.
Published output images remain caller-owned. The native wrappers are
engine-managed; this experiment does not invent an unsupported disposal API.

The regression holds old output images while changing parameters, verifies
unchanged old pixels and repeat output, replaces the source, and compares
against the existing optical probe. It also exercises original source
handle disposal and concurrent call rejection.

```powershell
flutter test integration_test/reusable_gpu_optics_test.dart -d windows --enable-flutter-gpu
```

This is an isolated six-float ABI experiment, not a production renderer.
On the pinned Windows host, analysis and the integration regression above
passed on 2026-12-08 (one test, including independent output pixel stability).
No direct onscreen access, mutable uniform buffer reuse, target pooling,
hardware fence, or production performance gain is claimed. A production
extension needs the package's configurable material ABI, source freshness
contract, fallback policy, profile measurements and platform evidence.
