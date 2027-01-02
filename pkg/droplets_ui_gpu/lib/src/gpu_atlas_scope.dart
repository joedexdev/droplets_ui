import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

import 'gpu_renderer.dart';
import 'gpu_retry_gate.dart';

/// Shares one explicit source image and one GPU renderer across descendant
/// [DropletGpuSurface] widgets. Eligible members are coalesced into a single
/// atlas batch per frame. Members stay on their portable fallback until a
/// batch result is published.
class DropletGpuAtlasScope extends StatefulWidget {
  const DropletGpuAtlasScope({
    super.key,
    required this.source,
    required this.child,
    this.enabled = true,
    this.onGpuError,
  });

  final DropletImageSource source;
  final Widget child;
  final bool enabled;

  /// Called asynchronously when a scope batch fails. Members fall back to the
  /// portable path until the scope is re-enabled or remounted.
  final void Function(Object error, StackTrace stack)? onGpuError;

  @override
  State<DropletGpuAtlasScope> createState() => _DropletGpuAtlasScopeState();
}

class _DropletGpuAtlasScopeState extends State<DropletGpuAtlasScope> {
  late final DropletGpuAtlasScopeController _controller;

  @override
  void initState() {
    super.initState();
    _controller = DropletGpuAtlasScopeController(
      widget.source,
      enabled: widget.enabled,
      onGpuError: widget.onGpuError,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr =
        MediaQuery.maybeOf(context)?.devicePixelRatio ??
        View.of(context).devicePixelRatio;
    _controller.updateDpr(dpr);
  }

  @override
  void didUpdateWidget(DropletGpuAtlasScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.updateSource(widget.source);
    _controller.setEnabled(widget.enabled);
    _controller.onGpuError = widget.onGpuError;
  }

  @override
  Widget build(BuildContext context) {
    _controller.onGpuError = widget.onGpuError;
    return _DropletGpuAtlasScopeInherited(
      controller: _controller,
      enabled: widget.enabled,
      sourceRevision: _controller.sourceRevision,
      region: _controller.region,
      dpr: _controller.activeDpr,
      validSource: _controller.hasValidSource,
      child: widget.child,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class _DropletGpuAtlasScopeInherited extends InheritedWidget {
  const _DropletGpuAtlasScopeInherited({
    required this.controller,
    required this.enabled,
    required this.sourceRevision,
    required this.region,
    required this.dpr,
    required this.validSource,
    required super.child,
  });

  final DropletGpuAtlasScopeController controller;
  final bool enabled;
  final int sourceRevision;
  final Rect region;
  final double dpr;
  final bool validSource;

  @override
  bool updateShouldNotify(_DropletGpuAtlasScopeInherited oldWidget) =>
      !identical(controller, oldWidget.controller) ||
      enabled != oldWidget.enabled ||
      sourceRevision != oldWidget.sourceRevision ||
      region != oldWidget.region ||
      dpr != oldWidget.dpr ||
      validSource != oldWidget.validSource;
}

/// Internal scope controller shared with descendant surfaces. It is reachable
/// through the inherited scope and is not re-exported by the package barrel.
abstract interface class DropletGpuAtlasMember {
  void atlasPublish(
    ui.Image image,
    Rect tile,
    DropletGpuLensRequest request,
    int sourceRevision,
    int generation,
  );

  void atlasClear();
}

final class _DropletGpuAtlasMemberEntry {
  const _DropletGpuAtlasMemberEntry(this.member, this.request, this.dpr);

  final DropletGpuAtlasMember member;
  final DropletGpuLensRequest request;
  final double dpr;
}

/// Internal renderer boundary for a scope batch; not exported by the package
/// barrel.
abstract interface class GpuAtlasBatchRenderer {
  void setSource(ui.Image image);

  Future<({ui.Image image, List<Rect> tiles})> renderBatch({
    required List<DropletGpuLensRequest> lenses,
    required double dpr,
    bool retain = false,
  });

  void close();
}

final class _DropletGpuAtlasBatchRenderer implements GpuAtlasBatchRenderer {
  _DropletGpuAtlasBatchRenderer(this._renderer);

  final DropletGpuRenderer _renderer;

  @override
  void setSource(ui.Image image) => _renderer.setSource(image);

  @override
  Future<({ui.Image image, List<Rect> tiles})> renderBatch({
    required List<DropletGpuLensRequest> lenses,
    required double dpr,
    bool retain = false,
  }) => _renderer.renderBatch(lenses: lenses, dpr: dpr, retain: retain);

  @override
  void close() => _renderer.close();
}

Future<GpuAtlasBatchRenderer> _loadProductionAtlasRenderer() async =>
    _DropletGpuAtlasBatchRenderer(await DropletGpuRenderer.load());

final class DropletGpuAtlasScopeController {
  DropletGpuAtlasScopeController(
    DropletImageSource source, {
    required this._enabled,
    required this._onGpuError,
    Future<GpuAtlasBatchRenderer> Function()? loadRenderer,
  }) : _source = source.image.clone(),
       _region = source.region,
       _loadRenderer = loadRenderer ?? _loadProductionAtlasRenderer;

  static DropletGpuAtlasScopeController? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_DropletGpuAtlasScopeInherited>()
          ?.controller;

  final Map<DropletGpuAtlasMember, _DropletGpuAtlasMemberEntry> _members = {};
  final Future<GpuAtlasBatchRenderer> Function() _loadRenderer;
  GpuAtlasBatchRenderer? _renderer;
  int? _importedRevision;
  final GpuRetryGate _retry = GpuRetryGate();
  ui.Image? _source;
  Rect _region = Rect.zero;
  int _sourceRevision = 0;
  bool _enabled;
  double _dpr = 0;
  void Function(Object error, StackTrace stack)? _onGpuError;
  bool _disposed = false;
  bool _scheduled = false;
  bool _running = false;
  bool _followUp = false;
  int _generation = 0;

  List<DropletGpuAtlasMember>? _lastMembers;
  List<DropletGpuLensRequest>? _lastRequests;
  int? _lastRevision;
  double? _lastDpr;

  bool get enabled => _enabled;
  double get activeDpr => _dpr;
  int get sourceRevision => _sourceRevision;
  int get generation => _generation;
  Rect get region => _region;
  ui.Image? get sourceImage => _source;
  bool get hasValidSource =>
      _source != null && DropletImageSource(_source!, rect: _region).isValid;

  set onGpuError(void Function(Object error, StackTrace stack)? value) {
    _onGpuError = value;
  }

  bool sourceMatches(ui.Image image) => _source?.isCloneOf(image) ?? false;

  void updateSource(DropletImageSource source) {
    if (_disposed) return;
    final next = source.image;
    if (_source != null && _source!.isCloneOf(next)) {
      updateRegion(source.region);
      return;
    }
    final replacement = next.clone();
    _source?.dispose();
    _source = replacement;
    _region = source.region;
    _sourceRevision++;
    _generation++;
    _resetLastPublished();
    _scheduleFlush();
  }

  void updateRegion(Rect region) {
    if (_disposed || _region == region) return;
    _region = region;
    _resetLastPublished();
    _scheduleFlush();
  }

  void setEnabled(bool value) {
    if (_disposed || _enabled == value) return;
    _enabled = value;
    _generation++;
    _resetLastPublished();
    if (value) {
      _retry.reenable();
      _scheduleFlush();
    } else if (!_running) {
      _closeRenderer();
    }
  }

  void updateDpr(double value) {
    if (_disposed || _dpr == value) return;
    if (_dpr == 0) {
      _dpr = value;
      return;
    }
    _dpr = value;
    _generation++;
    _resetLastPublished();
    _scheduleFlush();
  }

  void syncMember(
    DropletGpuAtlasMember member,
    DropletGpuLensRequest request,
    double dpr,
  ) {
    if (_disposed) return;
    final existing = _members[member];
    if (existing != null &&
        existing.request == request &&
        existing.dpr == dpr) {
      return;
    }
    _members[member] = _DropletGpuAtlasMemberEntry(member, request, dpr);
    _scheduleFlush();
  }

  void removeMember(DropletGpuAtlasMember member) {
    if (_disposed) return;
    if (_members.remove(member) == null) return;
    // A member may be re-added in the same frame after clearing its published
    // image, so never let an earlier snapshot suppress the next batch.
    _resetLastPublished();
    _scheduleFlush();
  }

  void _resetLastPublished() {
    _lastMembers = null;
    _lastRequests = null;
    _lastRevision = null;
    _lastDpr = null;
  }

  void _closeRenderer() {
    final renderer = _renderer;
    _renderer = null;
    _importedRevision = null;
    renderer?.close();
  }

  void _scheduleFlush() {
    if (_disposed || !_enabled || _retry.blocked) return;
    if (_running) {
      _followUp = true;
      return;
    }
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (_disposed || !_enabled || _retry.blocked) return;
      if (_running) {
        _followUp = true;
        return;
      }
      unawaited(_runBatch());
    });
  }

  Future<void> _runBatch() async {
    if (_disposed || !_enabled || _retry.blocked || _running) return;
    _followUp = false;
    final dpr = _dpr;
    final entries = <_DropletGpuAtlasMemberEntry>[
      for (final entry in _members.values)
        if (entry.dpr == dpr) entry,
    ];
    if (entries.isEmpty) {
      _resetLastPublished();
      _closeRenderer();
      return;
    }
    final revision = _sourceRevision;
    if (!hasValidSource) return;
    final lastMembers = _lastMembers;
    final lastRequests = _lastRequests;
    if (lastMembers != null &&
        lastRequests != null &&
        _lastRevision == revision &&
        _lastDpr == dpr &&
        lastMembers.length == entries.length) {
      var unchanged = true;
      for (var i = 0; i < entries.length; i++) {
        if (!identical(lastMembers[i], entries[i].member) ||
            lastRequests[i] != entries[i].request) {
          unchanged = false;
          break;
        }
      }
      if (unchanged) return;
    }
    final source = _source?.clone();
    if (source == null) return;
    final generation = _generation;
    final enableRevision = _retry.enableRevision;
    _running = true;
    ui.Image? master;
    var phase = GpuAttemptPhase.loading;
    try {
      final renderer = _renderer ??= await _loadRenderer();
      if (_disposed || generation != _generation) return;
      phase = GpuAttemptPhase.importing;
      if (_importedRevision != revision) {
        renderer.setSource(source);
        _importedRevision = revision;
      }
      phase = GpuAttemptPhase.rendering;
      final atlas = await renderer.renderBatch(
        lenses: [for (final entry in entries) entry.request],
        dpr: dpr,
        retain: true,
      );
      final image = atlas.image;
      master = image;
      if (_disposed || generation != _generation) return;
      if (atlas.tiles.length != entries.length) {
        throw StateError('GPU batch returned an unexpected tile count');
      }
      var publishedAll = true;
      for (var i = 0; i < entries.length; i++) {
        final entry = entries[i];
        if (!identical(_members[entry.member], entry)) {
          publishedAll = false;
          continue;
        }
        entry.member.atlasPublish(
          image.clone(),
          atlas.tiles[i],
          entry.request,
          revision,
          generation,
        );
      }
      if (publishedAll) {
        _lastMembers = [for (final entry in entries) entry.member];
        _lastRequests = [for (final entry in entries) entry.request];
        _lastRevision = revision;
        _lastDpr = dpr;
      } else {
        // A member changed while the batch was in flight. Its replacement must
        // not be suppressed by a snapshot that was never published to it.
        _resetLastPublished();
      }
    } catch (error, stack) {
      _closeRenderer();
      if (!_disposed) {
        final recorded = _retry.recordFailure(
          phase: phase,
          enableRevision: enableRevision,
          currentGeneration: generation == _generation,
          timedOut: error is TimeoutException,
        );
        if (recorded) {
          _resetLastPublished();
          for (final member in List.of(_members.keys)) {
            member.atlasClear();
          }
          if (_enabled) _onGpuError?.call(error, stack);
        }
      }
    } finally {
      master?.dispose();
      source.dispose();
      _running = false;
      if (_disposed) {
        _closeRenderer();
      } else if (_members.isEmpty || !_enabled || _retry.blocked) {
        _closeRenderer();
      }
      if (!_disposed && (_followUp || generation != _generation)) {
        _followUp = false;
        if (_enabled && !_retry.blocked && _members.isNotEmpty) {
          _scheduleFlush();
        }
      }
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _members.clear();
    _resetLastPublished();
    _source?.dispose();
    _source = null;
    _region = Rect.zero;
    if (!_running) _closeRenderer();
  }
}
