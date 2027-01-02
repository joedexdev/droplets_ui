part of 'droplet_search_bar.dart';

/// Typed result. Values are unique within a layer.
@immutable
class DropletSearchItem {
  const DropletSearchItem({
    required this.value,
    required this.label,
    this.description,
    this.keywords = const [],
    this.icon,
    this.disabled = false,
  });
  final String value, label;
  final String? description;
  final List<String> keywords;
  final Widget? icon;
  final bool disabled;
}

/// Cooperative cancellation, independent of stale-generation rejection.
class DropletSearchCancellation {
  final _cancelled = Completer<void>();
  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;
  void _cancel() {
    if (!isCancelled) _cancelled.complete();
  }
}

typedef DropletSearchProvider = FutureOr<List<DropletSearchItem>> Function(
  String query,
  DropletSearchCancellation cancellation,
);

/// Remote results are already matched and are ranked, not filtered again.
@immutable
class DropletSearchLayer {
  const DropletSearchLayer({
    required this.value,
    required this.label,
    required this.icon,
    this.items = const [],
    this.search,
  });
  final String value, label;
  final Widget icon;
  final List<DropletSearchItem> items;
  final DropletSearchProvider? search;
}

typedef _LayeredSearchConfig = ({
  List<DropletSearchLayer> layers,
  String semanticLabel,
  String? initialLayer,
  ValueChanged<String?>? onLayerChanged,
  FutureOr<void> Function(DropletSearchItem, DropletSearchLayer)? onAction,
  void Function(DropletSearchLayer, Object, StackTrace)? onSearchError,
  void Function(Object, StackTrace)? onActionError,
  Duration layersAfter,
  int limit,
  double maxResultsHeight,
  bool quick,
  DropletMotion? motion,
  DropletImageSource? source,
  Widget? empty,
});
typedef _SearchRow = ({DropletSearchLayer layer, DropletSearchItem item});
typedef _SearchKey = (String, String);
typedef _LocalMatch = ({DropletSearchItem item, int score});
typedef _LocalLayerCache = ({List<_LocalMatch> rows, bool answered});
_SearchKey _rowKey(_SearchRow row) => (row.layer.value, row.item.value);

class _LayeredSearchPanel extends StatefulWidget {
  const _LayeredSearchPanel({
    required this.owner,
    required this.config,
    required this.width,
    required this.maxBody,
  });
  final DropletSearchBar owner;
  final _LayeredSearchConfig config;
  final double width, maxBody;
  @override
  State<_LayeredSearchPanel> createState() => _LayeredSearchPanelState();
}

class _LayeredSearchPanelState extends State<_LayeredSearchPanel>
    with SingleTickerProviderStateMixin {
  late TextEditingController _editor;
  late FocusNode _editorFocus;
  final _scroll = ScrollController();
  final _sceneHost = GlobalKey();
  ValueListenable<DropletSceneFrame?>? _sceneFrames;
  Listenable? _sceneChanges;
  ui.Image? _sceneOriginal, _sceneImage;
  Offset? _sceneOrigin;
  Size? _sceneSize;
  bool _sceneScheduled = false;
  bool _editorUpdateScheduled = false;
  bool _editorQueryDirty = false;
  late final Ticker _ticker;
  final _body = DropletSpringState(0), _tall = DropletSpringState(48);
  final _drops = List.generate(
    DropletSearchGeometry.maxDroplets,
    (_) => DropletSpringState(0),
  );
  Duration _lastTick = Duration.zero;
  double _budClock = 0, _closing = 1;
  bool _resetHeightClock = false;
  double _room = 0, _roomFrom = 0, _roomClock = 1, _rowHeight = 48;
  bool _hovered = false, _focused = false, _reduced = false;
  bool _apart = false,
      _open = false,
      _pending = false,
      _manualHighlight = false;
  Offset? _cursorDir;
  double _cursorMix = 0;
  Timer? _idle, _meltTimer;
  bool get _melting => _meltTimer != null;
  String _query = '';
  String? _layer;
  int _generation = 0, _waiting = 0, _action = 0;
  DropletSearchCancellation? _cancellation;
  final _index = DropletSearchIndex();
  final _remote = <String, List<DropletSearchItem>>{};
  final _local = <String, _LocalLayerCache>{};
  List<_SearchRow> _rows = [], _shown = [];
  List<DropletSearchLayer> _chips = [], _shownChips = [];
  bool _shownRoot = true;
  _SearchKey? _highlight;

  _LayeredSearchConfig get c => widget.config;
  DropletSearchBar get owner => widget.owner;
  bool get _enabled => owner.enabled && !owner.readOnly;
  bool get _active => _query.isNotEmpty || _layer != null;
  int get _count => DropletSearchGeometry.fit(widget.width, c.layers.length);
  bool get _waitable =>
      _enabled &&
      !_pending &&
      !_active &&
      (_hovered || _focused) &&
      _count >= 2;
  DropletSearchLayer? get _chosen {
    for (final layer in c.layers) {
      if (layer.value == _layer) return layer;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _editor = owner.controller ?? TextEditingController();
    _editorFocus = owner.focusNode ?? FocusNode(debugLabel: 'Liquid search');
    _editor.addListener(_editorChanged);
    _layer = c.initialLayer;
    _validateLayers();
    if (_chosen == null) _layer = null;
    _query = _editor.text;
    _refresh();
  }

  void _validateLayers() {
    if (c.layers.map((l) => l.value).toSet().length != c.layers.length) {
      throw ArgumentError('Layered search requires unique layer values.');
    }
    if (c.limit < 1 ||
        c.limit > 200 ||
        !c.maxResultsHeight.isFinite ||
        c.maxResultsHeight < 48 ||
        c.maxResultsHeight > 640) {
      throw ArgumentError('Invalid layered search result bounds.');
    }
  }

  void _readMotion() {
    _reduced =
        dropletSystemReducedMotion(context) ||
        !(c.motion ?? DropletTheme.of(context).motion).enabled;
    _rowHeight = math.min(
      120.0,
      math.max(
        48.0,
        (MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling).scale(
              32,
            ) +
            12,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _readMotion();
    _configureScene();
    _retarget();
    _syncIdle();
  }

  @override
  void didUpdateWidget(_LayeredSearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _validateLayers();
    var refresh = false;
    if (oldWidget.owner.controller != owner.controller) {
      _editor.removeListener(_editorChanged);
      if (oldWidget.owner.controller == null) _editor.dispose();
      _editor = owner.controller ?? TextEditingController(text: _query);
      _editor.addListener(_editorChanged);
      _query = _editor.text;
      refresh = true;
    }
    if (oldWidget.owner.focusNode != owner.focusNode) {
      if (oldWidget.owner.focusNode == null) _editorFocus.dispose();
      _editorFocus = owner.focusNode ?? FocusNode(debugLabel: 'Liquid search');
    }
    if (oldWidget.config.initialLayer != c.initialLayer) {
      _layer = c.initialLayer;
      refresh = true;
    }
    if (_chosen == null && _layer != null) {
      _layer = null;
      refresh = true;
    }
    final changedLayers = !_sameLayers(oldWidget.config.layers, c.layers);
    if (changedLayers) _index.clear();
    if (changedLayers ||
        oldWidget.config.limit != c.limit ||
        oldWidget.owner.enabled != owner.enabled ||
        oldWidget.owner.readOnly != owner.readOnly) {
      refresh = true;
    }
    if (oldWidget.width != widget.width ||
        oldWidget.config.layersAfter != c.layersAfter ||
        changedLayers) {
      _idle?.cancel();
      _idle = null;
      _apart = false;
      _body.snap(0);
      for (final d in _drops) {
        d.snap(0);
      }
      _room = _roomFrom = _budClock = 0;
      _roomClock = 1;
      _closing = 1;
      _cancelMelt();
    }
    _readMotion();
    _configureScene();
    if (refresh) _refresh();
    _retarget();
    _syncIdle();
  }

  static bool _sameLayers(
    List<DropletSearchLayer> a,
    List<DropletSearchLayer> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  @override
  void dispose() {
    ++_generation;
    ++_action;
    _cancellation?._cancel();
    _idle?.cancel();
    _cancelMelt();
    _sceneFrames?.removeListener(_scheduleScene);
    _sceneChanges?.removeListener(_scheduleScene);
    _sceneImage?.dispose();
    _ticker.dispose();
    _scroll.dispose();
    _editor.removeListener(_editorChanged);
    if (owner.controller == null) _editor.dispose();
    if (owner.focusNode == null) _editorFocus.dispose();
    super.dispose();
  }

  void _editorChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // Native EditableText may normalize selection/composition during
      // layout. Do not rebuild its ancestor inside the descendant build.
      if (_editor.text != _query) {
        _editorQueryDirty = true;
        ++_generation;
        _cancellation?._cancel();
      }
      if (!_editorUpdateScheduled) {
        _editorUpdateScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _editorUpdateScheduled = false;
          if (mounted) _editorChanged();
        });
      }
      return;
    }
    setState(() {
      if (_editorQueryDirty || _editor.text != _query) {
        _editorQueryDirty = false;
        _query = _editor.text;
        _refresh();
      }
    });
  }

  void _refresh() {
    _editorQueryDirty = false;
    final generation = ++_generation;
    _cancellation?._cancel();
    final token = DropletSearchCancellation();
    _cancellation = token;
    _remote.clear();
    _local.clear();
    _manualHighlight = false;
    _highlight = null;
    final asked = _enabled && _active
        ? c.layers
              .where(
                (l) =>
                    l.search != null && (_layer == null || l.value == _layer),
              )
              .toList()
        : <DropletSearchLayer>[];
    _waiting = asked.length;
    _syncIdle();
    _publish();
    for (final layer in asked) {
      unawaited(_load(layer, generation, token, _query));
    }
  }

  bool _current(int generation, DropletSearchCancellation token) =>
      mounted && generation == _generation && !token.isCancelled;

  Future<void> _load(
    DropletSearchLayer layer,
    int generation,
    DropletSearchCancellation token,
    String query,
  ) async {
    await Future<void>.value();
    if (!_current(generation, token)) return;
    List<DropletSearchItem>? result;
    try {
      result = await layer.search!(query, token);
    } catch (error, stack) {
      if (_current(generation, token)) {
        c.onSearchError?.call(layer, error, stack);
      }
    } finally {
      if (_current(generation, token)) {
        setState(() {
          if (result != null) {
            _remote[layer.value] = List<DropletSearchItem>.of(result);
          }
          _waiting--;
          _publish();
          if (_waiting == 0) _local.clear();
        });
      }
    }
  }

  void _publish() {
    // Ties keep layer and item order. Once the best possible score fills
    // the limit, later items can only contribute a chip for their layer.
    final buckets = List.generate(6, (_) => <_SearchRow>[]);
    final keys = <_SearchKey>{};
    final answered = <String>{};
    if (_active && owner.enabled) {
      final typed = foldDropletSearch(_query.trim());
      final top = typed.isEmpty ? 1 : 5;
      final limit = c.limit;
      for (final l in c.layers) {
        if (_layer != null && l.value != _layer) continue;
        // Earlier layers can only fill more slots as providers answer.
        // A local-only layer can replay its bounded contribution, even if
        // its only remaining effect is a chip. Keys are scoped to a layer.
        final cached = _local[l.value];
        if (cached != null) {
          if (cached.answered) answered.add(l.value);
          for (final match in cached.rows) {
            final bucket = buckets[match.score];
            if (bucket.length < limit) bucket.add((layer: l, item: match.item));
          }
          continue;
        }
        final recorded = _waiting > 0 && l.search == null
            ? <_LocalMatch>[]
            : null;
        var done = false;
        void append(DropletSearchItem item, bool remote) {
          final rank = _index.rank(
            item.label,
            item.keywords,
            typed,
            cache: !remote,
          );
          final score = remote ? math.max(1, rank) : rank;
          if (score == 0 || !keys.add((l.value, item.value))) return;
          final bucket = buckets[score];
          if (bucket.length < limit) {
            bucket.add((layer: l, item: item));
            recorded?.add((item: item, score: score));
          }
          answered.add(l.value);
          if (buckets[top].length >= limit) done = true;
        }

        for (final item in l.items) {
          append(item, false);
          if (done) break;
        }
        if (recorded != null) {
          _local[l.value] = (
            rows: recorded,
            answered: answered.contains(l.value),
          );
          continue;
        }
        if (done) continue;
        for (final item in _remote[l.value] ?? const <DropletSearchItem>[]) {
          append(item, true);
          if (done) break;
        }
      }
    }
    _rows = buckets.reversed
        .expand((rows) => rows)
        .take(c.limit)
        .toList(growable: false);
    _chips = _layer == null
        ? c.layers.where((l) => answered.contains(l.value)).toList()
        : [];
    if (!_manualHighlight ||
        !_rows.any((r) => !r.item.disabled && _rowKey(r) == _highlight)) {
      _highlight = null;
      for (final row in _rows) {
        if (!row.item.disabled) {
          _highlight = _rowKey(row);
          break;
        }
      }
    }
    _open = owner.enabled && _active && (_rows.isNotEmpty || _waiting == 0);
    if (_open) {
      _shown = _rows;
      _shownChips = _chips;
      _shownRoot = _layer == null;
    }
    _retarget();
  }

  double get _bodyHeight {
    final chips = _shownChips.length > 1 ? 40.0 : 0.0;
    final rows = _shown.isEmpty ? 60.0 : _shown.length * _rowHeight + 12;
    return math.min(widget.maxBody, 1 + chips + rows);
  }

  double get _goal => 48 + (_open && !_melting ? _bodyHeight : 0);

  void _retarget() {
    if (_reduced) {
      _ticker.stop();
      _cancelMelt();
      _resetHeightClock = false;
      _body.snap(_apart ? 1 : 0);
      for (var i = 0; i < _drops.length; i++) {
        _drops[i].snap(_apart && i < _count ? 1 : 0);
      }
      _room = _apart ? 1 : 0;
      _roomFrom = _room;
      _roomClock = 1;
      _closing = _apart ? 0.0 : 1.0;
      _tall.snap(_goal);
      if (!_open) {
        _shown = [];
        _shownChips = [];
      }
      return;
    }
    if (_open && !_melting && _tall.x > 48.5 && _tall.velocity.abs() <= .5) {
      _tall.snap(_goal);
    }
    _wake();
  }

  void _syncIdle() {
    if (!_waitable) {
      _idle?.cancel();
      _idle = null;
      if (_apart) _setApart(false);
      return;
    }
    if (_apart || _idle != null) return;
    // On tap/focus, bud the suffix layer droplets promptly (260ms) unless the
    // caller explicitly passed a shorter layersAfter. Passive hover uses full
    // layersAfter (2000ms).
    final baseDelay = c.layersAfter.isNegative ? Duration.zero : c.layersAfter;
    final delay = _focused && baseDelay > const Duration(milliseconds: 260)
        ? const Duration(milliseconds: 260)
        : baseDelay;
    _idle = Timer(delay, () {
      _idle = null;
      if (mounted && _waitable) setState(() => _setApart(true));
    });
  }

  void _setApart(bool apart) {
    if (_apart == apart) return;
    _apart = apart;
    _budClock = 0;
    _roomFrom = _room;
    _roomClock = 0;
    _cancelMelt();
    if (!apart && !_reduced) {
      // The pinned component uses a 91ms timeout independent of its
      // animation driver's capped frame delta. A slow frame must not
      // charge time before the query/blur event to this new transition.
      _meltTimer = Timer(DropletSearchGeometry.meltDuration, () {
        if (!mounted) return;
        setState(() {
          _meltTimer = null;
          // Start the new height trajectory at the next observed frame,
          // not by integrating an interval that straddled the deadline.
          _resetHeightClock = true;
          _retarget();
        });
      });
    }
    _retarget();
  }

  void _cancelMelt() {
    _meltTimer?.cancel();
    _meltTimer = null;
  }

  void _wake() {
    if (_ticker.isActive || _reduced) return;
    // Closed/resting channels already sit at their settled values, so the
    // room clock must not wake the ticker when nothing can animate.
    final bodyGoal = _apart ? 1.0 : 0.0;
    final roomDuration = _apart ? (c.quick ? .25 : .5) : (c.quick ? .2 : .248);
    var active =
        _body.x != bodyGoal ||
        _body.velocity != 0 ||
        _closing != (_apart ? 0.0 : 1.0) ||
        _room != bodyGoal ||
        (_roomClock < roomDuration && _roomFrom != bodyGoal) ||
        _tall.x != _goal ||
        _tall.velocity != 0 ||
        _melting ||
        _resetHeightClock;
    for (var i = 0; !active && i < _drops.length; i++) {
      final out = _apart && i < _count;
      active =
          _drops[i].x != (out ? 1.0 : 0.0) ||
          _drops[i].velocity != 0 ||
          (out && _budClock < DropletSearchGeometry.delay(i));
    }
    if (!active) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      1 / 30,
      math.max(0.0, (elapsed - _lastTick).inMicroseconds / 1e6),
    );
    _lastTick = elapsed;
    final goal = _apart ? 1.0 : 0.0;
    var moving = _body.step(
      goal,
      _apart
          ? DropletSearchGeometry.bodySpring
          : DropletSearchGeometry.inSpring,
      dt,
    );
    if (_apart) _budClock += dt;
    for (var i = 0; i < _drops.length; i++) {
      final out = _apart && i < _count;
      final ready = out && _budClock >= DropletSearchGeometry.delay(i);
      final stillMoving = _drops[i].step(
        ready ? 1 : 0,
        ready
            ? DropletSearchGeometry.outSpring
            : DropletSearchGeometry.inSpring,
        dt,
      );
      moving = moving || stillMoving || (out && !ready);
    }
    _closing = (_closing + (_apart ? -1 : 1) * dt * 12).clamp(0.0, 1.0);
    _roomClock += dt;
    final duration = _apart ? (c.quick ? .25 : .5) : (c.quick ? .2 : .248);
    final phase = (_roomClock / duration).clamp(0.0, 1.0);
    final ease = const Cubic(.2, .8, .2, 1).transform(phase);
    _room = _roomFrom + (goal - _roomFrom) * ease;
    final tallMoving = _tall.step(
      _goal,
      DropletSearchGeometry.heightSpring(_open, c.quick),
      _resetHeightClock ? 0 : dt,
    );
    _resetHeightClock = false;
    if (!_open && !tallMoving) {
      _shown = [];
      _shownChips = [];
    }
    if (!moving && !tallMoving && !_melting && phase >= 1) _ticker.stop();
    setState(() {});
  }

  void _pick(String? layer) {
    if (!_enabled || _pending || _layer == layer) return;
    setState(() {
      _layer = layer;
      _refresh();
    });
    c.onLayerChanged?.call(layer);
    _editorFocus.requestFocus();
  }

  void _type(String text) {
    if (_editor.text == text) return;
    _editor.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    owner.onChanged?.call(text);
  }

  _SearchRow? get _highlighted {
    for (final row in _rows) {
      if (!row.item.disabled && _rowKey(row) == _highlight) return row;
    }
    return null;
  }

  bool get _composing =>
      _editor.value.isComposingRangeValid &&
      !_editor.value.composing.isCollapsed;
  _SearchRow? get _completion {
    if (_query.isEmpty ||
        _query.length >= 32 ||
        _composing ||
        !_editor.selection.isCollapsed ||
        _editor.selection.extentOffset != _query.length) {
      return null;
    }
    final prefix = foldDropletSearch(_query);
    for (final row in _rows) {
      if (row.item.disabled) continue;
      final label = row.item.label;
      if (label.length > _query.length &&
          foldDropletSearch(label.substring(0, _query.length)) == prefix) {
        return row;
      }
      break;
    }
    return null;
  }

  void _move(int delta) {
    if (!_open || _pending) return;
    final enabled = _rows.where((r) => !r.item.disabled).toList();
    if (enabled.isEmpty) return;
    final current = enabled.indexWhere((r) => _rowKey(r) == _highlight);
    final next = current < 0 ? 0 : (current + delta) % enabled.length;
    setState(() {
      _manualHighlight = true;
      _highlight = _rowKey(enabled[next]);
    });
    final index = _rows.indexOf(enabled[next]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final top = 6 + index * _rowHeight, bottom = top + _rowHeight;
      final position = _scroll.position;
      final target = top < position.pixels
          ? top
          : bottom > position.pixels + position.viewportDimension
          ? bottom - position.viewportDimension
          : position.pixels;
      _scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
    });
  }

  void _submit(String text) {
    if (!_enabled || _composing || _pending) return;
    final row = _highlighted;
    final generation = _generation;
    owner.onSubmitted?.call(text);
    if (row != null && mounted && generation == _generation) {
      unawaited(_choose(row));
    }
  }

  Future<void> _choose(_SearchRow row) async {
    if (!_enabled ||
        _pending ||
        row.item.disabled ||
        !_rows.any((r) => _rowKey(r) == _rowKey(row))) {
      return;
    }
    final generation = _generation, action = ++_action;
    setState(() {
      _pending = true;
      _syncIdle();
    });
    try {
      await c.onAction?.call(row.item, row.layer);
      if (mounted && action == _action && generation == _generation) _type('');
    } catch (error, stack) {
      if (mounted && action == _action) c.onActionError?.call(error, stack);
    } finally {
      if (mounted && action == _action) {
        setState(() {
          _pending = false;
          _syncIdle();
        });
      }
    }
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() {
    if (!_enabled || _composing) return {};
    final completion = _completion;
    return {
      if (_open) ...{
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
        const SingleActivator(LogicalKeyboardKey.enter): () => _submit(_query),
      },
      if (_active)
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_query.isNotEmpty) {
            _type('');
          } else {
            _pick(null);
          }
        },
      if (_query.isEmpty && _layer != null)
        const SingleActivator(LogicalKeyboardKey.backspace): () => _pick(null),
      if (completion != null && !_pending) ...{
        const SingleActivator(LogicalKeyboardKey.tab): () =>
            _type(completion.item.label),
        SingleActivator(
          Directionality.of(context) == TextDirection.rtl
              ? LogicalKeyboardKey.arrowLeft
              : LogicalKeyboardKey.arrowRight,
        ): () =>
            _type(completion.item.label),
      },
    };
  }

  DropletMaterial _material(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    return owner.material ??
        fieldMaterial(dark ? Brightness.dark : Brightness.light);
  }

  void _configureScene() {
    final frames = c.source == null ? DropletSceneFrame.maybeOf(context) : null;
    if (!identical(frames, _sceneFrames)) {
      _sceneFrames?.removeListener(_scheduleScene);
      _sceneChanges?.removeListener(_scheduleScene);
      _sceneChanges = null;
      _sceneFrames = frames;
      _sceneFrames?.addListener(_scheduleScene);
      _replaceScene(null, null, null);
    }
    _scheduleScene();
  }

  void _scheduleScene() {
    if (_sceneFrames == null || _sceneScheduled || !mounted) return;
    _sceneScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sceneScheduled = false;
      if (mounted) _measureScene();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _replaceScene(ui.Image? original, Offset? origin, Size? logical) {
    if (identical(original, _sceneOriginal) &&
        origin == _sceneOrigin &&
        logical == _sceneSize) {
      return false;
    }
    if (!identical(original, _sceneOriginal)) {
      final previous = _sceneImage;
      _sceneImage = original?.clone();
      _sceneOriginal = original;
      // Cohesion retains its independent clone for any already-painted
      // frame. Dispose our old lease only after mapping has changed.
      previous?.dispose();
    }
    _sceneOrigin = origin;
    _sceneSize = logical;
    return true;
  }

  void _measureScene() {
    final frame = _sceneFrames?.value;
    final changes = frame?.geometryChanges;
    if (!identical(changes, _sceneChanges)) {
      _sceneChanges?.removeListener(_scheduleScene);
      _sceneChanges = changes;
      _sceneChanges?.addListener(_scheduleScene);
    }
    final host = _sceneHost.currentContext?.findRenderObject();
    Offset? origin;
    if (frame != null &&
        host is RenderBox &&
        host.attached &&
        host.hasSize &&
        frame.boundary.attached &&
        frame.boundary.hasSize &&
        frame.boundary.owner == host.owner &&
        frame.boundary.size == frame.logicalSize &&
        !frame.logicalSize.isEmpty) {
      try {
        final m = host.getTransformTo(frame.boundary).storage;
        const eps = 1e-8;
        final translation =
            [0, 5, 10, 15].every((i) => (m[i] - 1).abs() <= eps) &&
            [1, 2, 3, 4, 6, 7, 8, 9, 11, 14].every((i) => m[i].abs() <= eps);
        final at = Offset(m[12], m[13]);
        if (translation &&
            at.isFinite &&
            host.size.isFinite &&
            !host.size.isEmpty &&
            at.dx >= 0 &&
            at.dy >= 0 &&
            at.dx + host.size.width <= frame.logicalSize.width &&
            at.dy + host.size.height <= frame.logicalSize.height) {
          origin = at;
        }
      } catch (_) {
        // A detached or unrelated tree is not a valid rectangular sample.
      }
    }
    if (_replaceScene(
      origin == null ? null : frame!.image,
      origin,
      origin == null ? null : frame!.logicalSize,
    )) {
      setState(() {});
    }
  }

  DropletImageSource? _sceneSource(Size size) {
    final image = _sceneImage;
    final origin = _sceneOrigin;
    final logical = _sceneSize;
    if (image == null || origin == null || logical == null) return null;
    // The measured top-left is refreshed after paint and scene geometry
    // notifications. When an ancestor recenters the growing field, the
    // mapping may trail that translation by one frame, never sample an
    // unrelated or out-of-bounds region. No image is created per tick.
    final sx = image.width / logical.width, sy = image.height / logical.height;
    final source = DropletImageSource(
      image,
      rect: Rect.fromLTWH(
        origin.dx * sx,
        origin.dy * sy,
        size.width * sx,
        size.height * sy,
      ),
    );
    return source.isValid ? source : null;
  }

  Widget _surface(DropletSearchGeometry geometry, DropletMaterial material) {
    final source = c.source ?? _sceneSource(geometry.size);
    final optics = material.optics;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    if (source != null &&
        source.isValid &&
        !highContrast &&
        !material.isSolid &&
        optics.bendMode == DropletBendMode.edge &&
        optics.reflection == 0 &&
        optics.pressLight == null) {
      final rect = source.region;
      final region = c.source == null
          ? rect
          : Rect.fromLTWH(
              rect.left,
              rect.top,
              rect.width,
              rect.height * geometry.size.height / (48 + widget.maxBody),
            );
      return DropletCohesionSurface(
        extendShadow: true,
        outputSize: geometry.size,
        geometry: geometry.geometry,
        source: DropletImageSource(source.image, rect: region),
        material: material,
        cursorDirection: _cursorDir,
        cursorMix: _hovered ? _cursorMix : 0,
        shadow: fieldShadow,
      );
    }
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final base = _searchColors(context).surface;
    return CustomPaint(
      key: const ValueKey('liquid-search-contour'),
      painter: _SearchContourPainter(
        geometry,
        highContrast ? base : Color.alphaBlend(material.tint, base),
        highContrast
            ? _searchColors(context).onSurface
            : (dark ? const Color(0x40FFFFFF) : const Color(0x26000000)),
      ),
      child: const SizedBox.expand(),
    );
  }

  Widget _chip(DropletSearchLayer layer, {required bool selected}) {
    final fg = _searchColors(context).onSurface;
    return Semantics(
      selected: selected,
      child: DropletControlAction(
        onPressed: _enabled && !_pending
            ? () => _pick(selected ? null : layer.value)
            : null,
        minHeight: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        background: fg.withValues(alpha: selected ? .16 : .10),
        shape: const StadiumBorder(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconTheme(
              data: IconThemeData(size: 14, color: fg),
              child: layer.icon,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                layer.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(double width) {
    final chosen = _chosen,
        completion = _completion,
        colors = _searchColors(context);
    final style = DefaultTextStyle.of(context).style.copyWith(
      height: 1.25,
      fontSize: 16,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: colors.onSurface,
    );
    final room = widget.width - _count * DropletSearchGeometry.stride * _room;
    final headerWidth = math.min(width, math.max(48.0, room));
    return PositionedDirectional(
      key: const ValueKey('liquid-search-header'),
      top: 0,
      start: 0,
      width: headerWidth,
      height: 48,
      child: ClipRect(
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: headerWidth < 88 ? 8 : 16,
            end: headerWidth < 88 ? 4 : 14,
          ),
          child: Row(
            children: [
              if (headerWidth >= 88) ...[
                owner.leading ??
                    CustomPaint(
                      size: const Size.square(18),
                      painter: _SearchGlyph(colors.onSurfaceVariant),
                    ),
                const SizedBox(width: 10),
              ],
              if (chosen != null && headerWidth >= 132) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(100.0, headerWidth * .36),
                  ),
                  child: _chip(chosen, selected: true),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                key: const ValueKey('liquid-search-input-slot'),
                child: CallbackShortcuts(
                  bindings: _shortcuts(),
                  child: Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      if (completion != null && _editorFocus.hasFocus)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: ClipRect(
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: OverflowBox(
                                    alignment: AlignmentDirectional.centerStart,
                                    maxWidth: double.infinity,
                                    minWidth: 0,
                                    child: Text.rich(
                                      TextSpan(
                                        style: style,
                                        children: [
                                          TextSpan(
                                            text: _query,
                                            style: const TextStyle(
                                              color: Color(0x00000000),
                                            ),
                                          ),
                                          TextSpan(
                                            text: completion.item.label
                                                .substring(_query.length),
                                            style: TextStyle(
                                              backgroundColor: colors.onSurface
                                                  .withValues(alpha: .12),
                                            ),
                                          ),
                                          TextSpan(
                                            text:
                                                ' — ${completion.layer.label}',
                                            style: TextStyle(
                                              color: colors.onSurfaceVariant,
                                              fontWeight: FontWeight.normal,
                                            ),
                                          ),
                                        ],
                                      ),
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Semantics(
                        key: const ValueKey('liquid-search-input-semantics'),
                        label: c.semanticLabel,
                        child: _SearchEditor(
                          key: const ValueKey('liquid-layered-search-editor'),
                          groupId: this,
                          owner: owner,
                          controller: _editor,
                          focusNode: _editorFocus,
                          onSubmitted: _submit,
                          style: style,
                          hintStyle: style.copyWith(
                            color: colors.onSurface.withValues(alpha: .5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_waiting > 0 && headerWidth >= 160)
                SizedBox.square(
                  dimension: 16,
                  child: _SearchActivity(
                    color: colors.onSurface,
                    reduced: _reduced,
                  ),
                )
              else if (_open &&
                  !_melting &&
                  _rows.isNotEmpty &&
                  headerWidth >= 160)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: IconTheme(
                    data: IconThemeData(size: 20, color: colors.onSurface),
                    child: _rows.first.item.icon ?? _rows.first.layer.icon,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _droplet(DropletSearchGeometry geometry, int index) {
    final layer = c.layers[index], d = geometry.droplets[index];
    final interactive = _apart && _enabled && d.focus > .01;
    final fg = _searchColors(context).onSurface;
    final blur = (1 - d.focus) * 7.0;
    return Positioned(
      key: ValueKey(('liquid-search-droplet', layer.value)),
      left: d.center.dx - 24,
      top: d.center.dy - 24,
      width: 48,
      height: 48,
      child: IgnorePointer(
        ignoring: !interactive,
        child: ExcludeFocus(
          excluding: !interactive,
          child: ExcludeSemantics(
            excluding: !interactive,
            child: DropletControlAction(
              onPressed: interactive ? () => _pick(layer.value) : null,
              label: interactive ? layer.label : null,
              child: Opacity(
                opacity: d.focus,
                child: Transform.scale(
                  scale: .4 + .6 * d.focus,
                  child: ImageFiltered(
                    enabled: !_reduced && blur > 0.1,
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: blur,
                      sigmaY: blur,
                    ),
                    child: IconTheme(
                      data: IconThemeData(size: 20, color: fg),
                      child: layer.icon,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _results(double width) {
    final visible = _open && !_melting && _tall.x > 48.5;
    final interactive = _enabled && visible && !_pending;
    final colors = _searchColors(context);
    final chipsHeight = _shownChips.length > 1 ? 40.0 : 0.0;
    return PositionedDirectional(
      key: const ValueKey('liquid-search-body'),
      start: 0,
      end: 0,
      top: 48,
      height: math.max(0.0, _bodyHeight),
      child: IgnorePointer(
        ignoring: !interactive,
        child: ExcludeFocus(
          excluding: !interactive,
          child: ExcludeSemantics(
            excluding: !visible,
            child: Column(
              children: [
                if (_bodyHeight >= 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      height: 1,
                      width: double.infinity,
                      child: ColoredBox(
                        color: colors.onSurface.withValues(alpha: .1),
                      ),
                    ),
                  ),
                if (chipsHeight > 0 && _bodyHeight > chipsHeight + 1)
                  SizedBox(
                    height: chipsHeight,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final layer in _shownChips)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: _chip(layer, selected: false),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _shown.isEmpty
                      ? Center(child: c.empty ?? const Text('No results'))
                      : ListView.builder(
                          key: const ValueKey('liquid-search-results'),
                          controller: _scroll,
                          padding: const EdgeInsets.all(6),
                          itemExtent: _rowHeight,
                          itemCount: _shown.length,
                          itemBuilder: (context, index) {
                            final row = _shown[index],
                                selected = _rowKey(_shown[index]) == _highlight;
                            final enabled = interactive && !row.item.disabled;
                            return Semantics(
                              selected: selected,
                              enabled: enabled,
                              button: true,
                              child: DropletControlAction(
                                key: ValueKey(_rowKey(row)),
                                onPressed: enabled
                                    ? () => unawaited(_choose(row))
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                alignment: AlignmentDirectional.centerStart,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                background: selected
                                    ? colors.onSurface.withValues(alpha: .10)
                                    : null,
                                child: Row(
                                  children: [
                                    if (width >= 110) ...[
                                      SizedBox.square(
                                        dimension: 28,
                                        child: Center(
                                          child: IconTheme(
                                            data: IconThemeData(
                                              size: 20,
                                              color: colors.onSurface,
                                            ),
                                            child:
                                                row.item.icon ?? row.layer.icon,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            row.item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              height: 1.25,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          if (row.item.description != null)
                                            Text(
                                              row.item.description!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                height: 1.25,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (_shownRoot && width >= 200)
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: width * .28,
                                        ),
                                        child: Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                start: 6,
                                              ),
                                          child: Text(
                                            row.layer.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _scheduleScene();
    final height = _tall.x.clamp(48.0, 48 + widget.maxBody);
    final size = Size(widget.width, height);
    final geometry = DropletSearchGeometry(
      size: size,
      count: _count,
      bodyProgress: _body.x,
      drops: _drops.map((d) => d.x).toList(growable: false),
      closing: _closing,
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    return TextFieldTapRegion(
      groupId: this,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (!mounted || focused == _focused) return;
          setState(() {
            _focused = focused;
            _syncIdle();
          });
        },
        child: MouseRegion(
          opaque: false,
          onEnter: (event) {
            if (event.kind == ui.PointerDeviceKind.mouse) {
              final center = Offset(size.width / 2, size.height / 2);
              setState(() {
                _hovered = true;
                _cursorDir = event.localPosition - center;
                _cursorMix = 1.0;
                _syncIdle();
              });
            }
          },
          onHover: (event) {
            final center = Offset(size.width / 2, size.height / 2);
            final next = event.localPosition - center;
            if (_cursorDir == null || (next - _cursorDir!).distance > 2.0) {
              setState(() {
                _hovered = true;
                _cursorDir = next;
                _cursorMix = 1.0;
              });
            }
          },
          onExit: (_) {
            if (_hovered || _cursorMix > 0) {
              setState(() {
                _hovered = false;
                _cursorMix = 0;
                _syncIdle();
              });
            }
          },
          child: _SearchPaintProbe(
            key: _sceneHost,
            onPaint: _scheduleScene,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: _surface(geometry, _material(context)),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    key: const ValueKey('liquid-search-content'),
                    start: 0,
                    top: 0,
                    width: geometry.bodyWidth,
                    height: height,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          if (_bodyHeight > 0 && (_open || height > 48.01))
                            _results(geometry.bodyWidth),
                          _header(geometry.bodyWidth),
                        ],
                      ),
                    ),
                  ),
                  for (var i = 0; i < _count; i++) _droplet(geometry, i),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchPaintProbe extends SingleChildRenderObjectWidget {
  const _SearchPaintProbe({
    super.key,
    required this.onPaint,
    required super.child,
  });
  final VoidCallback onPaint;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _SearchPaintRender(onPaint);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _SearchPaintRender renderObject,
  ) {
    renderObject.onPaint = onPaint;
  }
}

class _SearchPaintRender extends RenderProxyBox {
  _SearchPaintRender(this.onPaint);
  VoidCallback onPaint;
  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
  }
}

class _SearchContourPainter extends CustomPainter {
  const _SearchContourPainter(this.geometry, this.color, this.outline);
  final DropletSearchGeometry geometry;
  final Color color, outline;
  @override
  void paint(Canvas canvas, Size size) {
    final path = geometry.contour();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..strokeWidth = .85
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_SearchContourPainter old) =>
      geometry.geometry != old.geometry.geometry ||
      color != old.color ||
      outline != old.outline;
}

class _SearchGlyph extends CustomPainter {
  const _SearchGlyph(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(7.6, 7.6), 5.6, p);
    canvas.drawLine(const Offset(11.8, 11.8), const Offset(16, 16), p);
  }

  @override
  bool shouldRepaint(_SearchGlyph oldDelegate) => oldDelegate.color != color;
}

class _SearchActivity extends StatefulWidget {
  const _SearchActivity({required this.color, required this.reduced});
  final Color color;
  final bool reduced;
  @override
  State<_SearchActivity> createState() => _SearchActivityState();
}

class _SearchActivityState extends State<_SearchActivity>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  @override
  void initState() {
    super.initState();
    if (!widget.reduced) _turn.repeat();
  }

  @override
  void didUpdateWidget(_SearchActivity oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduced == oldWidget.reduced) return;
    if (widget.reduced) {
      _turn.stop();
    } else {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Searching',
    child: RotationTransition(
      turns: _turn,
      child: CustomPaint(painter: _SearchArc(widget.color)),
    ),
  );
}

class _SearchArc extends CustomPainter {
  const _SearchArc(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(
      (Offset.zero & size).deflate(1),
      -math.pi / 2,
      math.pi * 1.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SearchArc oldDelegate) => oldDelegate.color != color;
}
