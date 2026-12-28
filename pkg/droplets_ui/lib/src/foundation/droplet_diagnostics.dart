/// Internal, isolate-local, fixed-cardinality diagnostics. No per-frame
/// samples, shader handles, object identities or log messages are retained.
/// Call sites guard hot-path work with the compile-time constant.
enum DropletDiagnosticCounter {
  liveResolve,
  liveRootRejected,
  liveCandidateUnknown,
  liveCandidateUnsupported,
  liveCandidateValid,
  liveTransformCalls,
  liveAncestorVisits,
  liveBindingHit,
  liveBindingMiss,
  liveShaderCreated,
  liveFilterCreated,
  liveBackdropPush,
  liveBackdropSkip,
  explicitPaint,
  explicitBind,
  explicitFallback,
  trackImageCreated,
  trackImageShared,
  trackImageReleased,
  trackPixelsCreated,
  trackMissingSource,
  trackFrostLayer,
  scenePaint,
  sceneRegionResolve,
  sceneRegionRejected,
  sceneBindingHit,
  sceneBindingMiss,
  sceneOpticalDraw,
  sceneTintDraw,
  sceneFrameChanged,
  sceneGeometryInvalidation,
  captureInvalidation,
  captureCoalesced,
  captureReschedule,
  captureScheduled,
  captureAttempt,
  captureIneligible,
  captureStarted,
  capturePublished,
  captureDiscardUnmounted,
  captureDiscardConfiguration,
  captureFailed,
  capturePublishedWhileDirty,
  capturePublishedPixels,
  sceneFullBind,
  sceneRegionBind,
  sceneSourceBoundaryPaint,
  sceneDrawCaptureEpochEqual,
  sceneDrawCaptureEpochBehind,
  sceneDrawCaptureEpochUnknown,
}

enum DropletDiagnosticTimer {
  liveResolveWall,
  liveTransformWall,
  liveBindAndFilterWall,
  sceneRegionWall,
  sceneBindWall,
  explicitBindWall,
  captureToImageWall,
  captureLifecycleWall,
}

typedef DropletDiagnosticSpan = ({int epoch, int ticks});

abstract final class DropletDiagnostics {
  static const enabled = bool.fromEnvironment('LIQUID_PROFILE_DIAGNOSTICS');
  static final _clock = Stopwatch()..start();
  static final _counts = List<int>.filled(
    DropletDiagnosticCounter.values.length,
    0,
  );
  static final _samples = List<int>.filled(
    DropletDiagnosticTimer.values.length,
    0,
  );
  static final _total = List<int>.filled(
    DropletDiagnosticTimer.values.length,
    0,
  );
  static final _max = List<int>.filled(DropletDiagnosticTimer.values.length, 0);
  static final _crossWindow = List<int>.filled(
    DropletDiagnosticTimer.values.length,
    0,
  );
  static int _epoch = 0;

  static void count(DropletDiagnosticCounter counter, [int amount = 1]) {
    if (!enabled) return;
    _counts[counter.index] += amount;
  }

  static DropletDiagnosticSpan? start() {
    if (!enabled) return null;
    return (epoch: _epoch, ticks: _clock.elapsedTicks);
  }

  static void finish(
    DropletDiagnosticTimer timer,
    DropletDiagnosticSpan? span,
  ) {
    if (!enabled || span == null) return;
    final i = timer.index;
    // A reset can occur during asynchronous scene capture. Completion
    // counters describe events observed in this window; exclude elapsed
    // samples whose start predates it, rather than charging warmup time.
    if (span.epoch != _epoch) {
      _crossWindow[i]++;
      return;
    }
    final elapsed = _clock.elapsedTicks - span.ticks;
    _samples[i]++;
    _total[i] += elapsed;
    if (elapsed > _max[i]) _max[i] = elapsed;
  }

  /// Begin a new observation window. No asynchronous work is cancelled.
  static void reset() {
    if (!enabled) return;
    _epoch++;
    for (final list in [_counts, _samples, _total, _max, _crossWindow]) {
      list.fillRange(0, list.length, 0);
    }
  }

  /// Copies bounded primitive aggregates; call outside measured hot paths.
  /// Counts are Dart-side events, durations monotonic elapsed wall time.
  /// Nested spans overlap and must not be added as independent costs.
  static Map<String, Object> snapshot() {
    if (!enabled) return {'enabled': false};
    return {
      'enabled': true,
      'schema': 1,
      'epoch': _epoch,
      'clockTicksPerSecond': _clock.frequency,
      'counts': {
        for (final counter in DropletDiagnosticCounter.values)
          counter.name: _counts[counter.index],
      },
      'wallTimers': {
        for (final timer in DropletDiagnosticTimer.values)
          timer.name: {
            'samples': _samples[timer.index],
            'totalTicks': _total[timer.index],
            'maxTicks': _max[timer.index],
            'crossWindowCompletions': _crossWindow[timer.index],
          },
      },
      'note': 'Isolate-local Dart events; monotonic elapsed wall ticks, nested spans overlap. Not GPU execution, raster time, presented frames or memory. Capture completions may follow starts in earlier windows; their elapsed samples are excluded.',
      'counterScope': {
        'liveAncestorVisits': 'Explicit nearest-boundary search visits only, not internal getTransformTo traversal.',
        'liveCandidates': 'Evaluated Dart candidate descriptors, not the actual shader-selected target. Missing boundary slots are not counted.',
        'liveBackdropPush':
            'Successful SceneBuilder push calls, not GPU passes.',
        'sceneGeometryInvalidation': 'Controller geometry notifications requested, not number of repainted surfaces.',
        'sceneBindingMiss': 'All changed scene bindings; equals sceneFullBind plus sceneRegionBind.',
        'sceneFullBind':
            'All static and region uniforms plus the image sampler were set.',
        'sceneRegionBind': 'Only region floats 4–7 were set; sampler and static uniforms retained.',
        'sceneSourceBoundaryPaint': 'Actual source repaint-boundary paint invocations, not every retained descendant layer update or displayed frame.',
        'sceneDrawCaptureEpochEqual': 'Actual optical draw using an image requested at the same observed boundary-paint epoch as the boundary at draw recording. Not proof of current pixels.',
        'sceneDrawCaptureEpochBehind': 'Actual optical draw using an image requested before a later observed boundary paint. Not a frame-age measure.',
        'sceneDrawCaptureEpochUnknown': 'Actual optical draw without a comparable diagnostic capture/boundary epoch.',
        'captureInvalidation':
            'All internal invalidation calls, including captureReschedule.',
        'capturePublishedWhileDirty': 'A newer invalidation was pending just before publishing this capture.',
        'capturePublishedPixels': 'Sum of published image pixel areas, not allocation or memory usage.',
      },
    };
  }
}
