// Separate web-only diagnostics target. The production docs entrypoint and
// accessibility policy are unchanged. No semantics handle, timer, action,
// screenshot, application state mutation or animation override is installed.
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'catalog_appearance.dart';

import 'docs_main.dart';

@JS('liquidCatalogMotionObserve')
external set _observe(JSFunction callback);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _observe = ((JSString asset) => jsonEncode(
    _snapshot(asset.toDart),
  ).toJS).toJS;
  runApp(const DropletDocsApp());
}

Map<String, Object?> _rect(Rect value) => {
  'x': value.left,
  'y': value.top,
  'w': value.width,
  'h': value.height,
};

Map<String, Object?> _snapshot(String asset) {
  final binding = WidgetsBinding.instance;
  final features = binding.platformDispatcher.accessibilityFeatures;
  final result = <String, Object?>{
    'asset': asset,
    'semanticsEnabled': binding.semanticsEnabled,
    'platformAccessibleNavigation': features.accessibleNavigation,
    'platformDisableAnimations': features.disableAnimations,
    'stageCount': 0,
  };
  if (!asset.startsWith('lib/catalog_') || !asset.endsWith('.dart')) {
    return result;
  }
  final stages = <Element>[];
  void visit(Element element) {
    final widget = element.widget;
    if (widget is Semantics &&
        widget.properties.label == 'Live preview: $asset') {
      final object = element.findRenderObject();
      if (object is RenderBox && object.attached && object.hasSize) {
        var visible = true;
        for (RenderObject? node = object; node != null; node = node.parent) {
          if (node is RenderOffstage && node.offstage) {
            visible = false;
            break;
          }
        }
        if (visible) stages.add(element);
      }
    }
    element.visitChildElements(visit);
  }

  final root = binding.rootElement;
  if (root == null) return result;
  visit(root);
  result['stageCount'] = stages.length;
  if (stages.length != 1) return result;
  final stage = stages.single;
  final object = stage.findRenderObject()! as RenderBox;
  // Read the actual inherited policy, never override MediaQuery. The same
  // values drive dropletReducedMotion and the catalog preview's AX hint.
  final media = stage.getInheritedWidgetOfExactType<MediaQuery>()?.data;
  if (media == null) return result;
  final bounds = MatrixUtils.transformRect(
    object.getTransformTo(null),
    object.paintBounds,
  );
  var clip = Offset.zero & media.size;
  final clips = <Map<String, Object?>>[];
  RenderObject child = object;
  for (var parent = child.parent; parent != null; parent = child.parent) {
    final local = parent.describeApproximatePaintClip(child);
    if (local != null) {
      final global = MatrixUtils.transformRect(
        parent.getTransformTo(null),
        local,
      );
      if (!global.isFinite) return result;
      clip = clip.intersect(global);
      clips.add({'kind': parent.runtimeType.toString(), ..._rect(global)});
    }
    child = parent;
  }
  if (!bounds.isFinite || bounds.isEmpty || !clip.isFinite) return result;
  final visible = bounds.intersect(clip);
  result.addAll({
    'mediaAccessibleNavigation': media.accessibleNavigation,
    'mediaDisableAnimations': media.disableAnimations,
    'theme': CatalogAppearance.of(stage).brightness.name,
    'viewport': {
      'w': media.size.width,
      'h': media.size.height,
      'dpr': media.devicePixelRatio,
    },
    'rect': _rect(bounds),
    'clip': _rect(clip),
    'ancestorClips': clips,
    'visibleFraction': visible.isEmpty
        ? 0.0
        : visible.width * visible.height / (bounds.width * bounds.height),
    'geometryKind': 'Flutter RenderBox paintBounds transformed to global logical coordinates; approximate ancestor clips, not occlusion',
  });
  return result;
}
