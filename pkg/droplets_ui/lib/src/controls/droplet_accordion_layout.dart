part of 'droplet_expansion_tile.dart';

class _AccordionParentData extends ContainerBoxParentData<RenderBox> {}

/// Both faces are laid out at their actual, independent natural dimensions
/// on the same pass. The enclosing DropletSurface receives the interpolated
/// size, not a transformed texture or the size of an overlay.
class _AccordionFaceLayout extends MultiChildRenderObjectWidget {
  const _AccordionFaceLayout({
    required this.tiles,
    required this.progress,
    required this.direction,
    required this.maxCardWidth,
    required super.children,
  });
  final bool tiles;
  final double progress, maxCardWidth;
  final TextDirection direction;

  @override
  _RenderAccordionFace createRenderObject(BuildContext context) =>
      _RenderAccordionFace(tiles, progress, direction, maxCardWidth);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAccordionFace renderObject,
  ) {
    renderObject.update(tiles, progress, direction, maxCardWidth);
  }
}

class _RenderAccordionFace extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _RenderAccordionFace(
    this._tiles,
    this._progress,
    this._direction,
    this._maxWidth,
  );
  bool _tiles;
  double _progress, _maxWidth;
  TextDirection _direction;

  void update(
    bool tiles,
    double progress,
    TextDirection direction,
    double maxWidth,
  ) {
    if (tiles == _tiles &&
        progress == _progress &&
        direction == _direction &&
        maxWidth == _maxWidth) {
      return;
    }
    _tiles = tiles;
    _progress = progress;
    _direction = direction;
    _maxWidth = maxWidth;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AccordionParentData) {
      child.parentData = _AccordionParentData();
    }
  }

  BoxConstraints _faceConstraints(BoxConstraints outer) {
    final width = math.min(_maxWidth, outer.maxWidth);
    return _tiles
        ? BoxConstraints.tightFor(width: width)
        : BoxConstraints(maxWidth: width);
  }

  Size _extent(BoxConstraints outer, Size heading, Size body) {
    if (_tiles) {
      // The reference allows a negative closing overshoot to give back
      // vertical space. Limit it to a quarter of the header so its native
      // hit target cannot collapse entirely on a long answer.
      final height = math.max(
        heading.height * .75,
        heading.height + body.height * _progress,
      );
      return outer.constrain(Size(math.max(heading.width, body.width), height));
    }
    final p = _progress.clamp(0.0, 1.0);
    return outer.constrain(
      Size(
        heading.width + (body.width - heading.width) * p,
        heading.height + (body.height - heading.height) * p,
      ),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final header = firstChild!;
    final body = childAfter(header)!;
    final inner = _faceConstraints(constraints);
    return _extent(
      constraints,
      header.getDryLayout(inner),
      body.getDryLayout(inner),
    );
  }

  @override
  void performLayout() {
    final header = firstChild!;
    final body = childAfter(header)!;
    final inner = _faceConstraints(constraints);
    header.layout(inner, parentUsesSize: true);
    body.layout(inner, parentUsesSize: true);
    size = _extent(constraints, header.size, body.size);
    double start(RenderBox child) =>
        _direction == TextDirection.ltr ? 0 : size.width - child.size.width;
    (header.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      start(header),
      0,
    );
    (body.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      start(body),
      _tiles ? header.size.height : 0,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Actual sibling geometry, including the one-pixel closed tile overlap.
/// A row never borrows a sibling's optical pixels; DropletScene remaps the
/// independently painted radial surfaces at their current coordinates.
class _AccordionListLayout extends MultiChildRenderObjectWidget {
  const _AccordionListLayout({
    required this.tiles,
    required this.direction,
    required this.before,
    required this.after,
    required super.children,
  });
  final bool tiles;
  final TextDirection direction;
  final List<double> before, after;

  @override
  _RenderAccordionList createRenderObject(BuildContext context) =>
      _RenderAccordionList(tiles, direction, before, after);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAccordionList renderObject,
  ) {
    renderObject.update(tiles, direction, before, after);
  }
}

class _RenderAccordionList extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _RenderAccordionList(this._tiles, this._direction, this._before, this._after);
  bool _tiles;
  TextDirection _direction;
  List<double> _before, _after;

  void update(
    bool tiles,
    TextDirection direction,
    List<double> before,
    List<double> after,
  ) {
    if (tiles == _tiles &&
        direction == _direction &&
        listEquals(before, _before) &&
        listEquals(after, _after)) {
      return;
    }
    _tiles = tiles;
    _direction = direction;
    _before = before;
    _after = after;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AccordionParentData) {
      child.parentData = _AccordionParentData();
    }
  }

  BoxConstraints _itemConstraints(BoxConstraints outer) =>
      _tiles && outer.hasBoundedWidth
      ? BoxConstraints.tightFor(width: outer.maxWidth)
      : BoxConstraints(maxWidth: outer.maxWidth);

  double _leading(int index) => _tiles
      ? _before[index]
      : index == 0
      ? 0
      : 12;
  double _trailing(int index) => _tiles ? _after[index] : 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    var y = 0.0, width = 0.0, index = 0;
    final inner = _itemConstraints(constraints);
    RenderBox? child = firstChild;
    while (child != null) {
      final extent = child.getDryLayout(inner);
      y += _leading(index) + extent.height + _trailing(index);
      width = math.max(width, extent.width);
      index++;
      child = childAfter(child);
    }
    return constraints.constrain(Size(width, math.max(0.0, y)));
  }

  @override
  void performLayout() {
    var y = 0.0, width = 0.0, index = 0;
    final inner = _itemConstraints(constraints);
    RenderBox? child = firstChild;
    while (child != null) {
      child.layout(inner, parentUsesSize: true);
      y += _leading(index);
      (child.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
        0,
        y,
      );
      y += child.size.height + _trailing(index);
      width = math.max(width, child.size.width);
      index++;
      child = childAfter(child);
    }
    size = constraints.constrain(Size(width, math.max(0.0, y)));
    if (_direction == TextDirection.rtl) {
      child = firstChild;
      while (child != null) {
        final data = child.parentData! as ContainerBoxParentData<RenderBox>;
        data.offset = Offset(size.width - child.size.width, data.offset.dy);
        child = childAfter(child);
      }
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
