import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../controls/droplet_button.dart';
import '../controls/droplet_search_bar.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_auto_merge.dart';
import 'droplet_backdrop_scope.dart';
import 'droplet_group_merge.dart';
import 'droplet_material.dart';
import 'droplet_source.dart';

export 'droplet_group_merge.dart' show DropletGroupMergeMember;

/// Groups liquid widgets under a common appearance.
///
/// The ordinary constructor preserves independent paint-order semantics.
/// An explicitly identified single compatible retained control can morph
/// its optical body across replacement without transferring native state.
/// [DropletGroup.disjoint] explicitly permits shared native backdrop capture
/// for non-overlapping surfaces that read the same backdrop. Flutter may
/// collapse identical filters; it is not a promise of one GPU pass.
/// [DropletGroup.merge] can render an explicitly registered set of compatible
/// shapes in a single smooth optical field over a caller-owned source.
class DropletGroup extends StatefulWidget {
  const DropletGroup({
    super.key,
    required this.child,
    this.material,
    this.quality,
    this.motion,
  }) : _disjoint = false,
       _merge = false,
       cohesion = 0,
       members = const [],
       outputSize = null,
       source = null;

  const DropletGroup.disjoint({
    super.key,
    required this.child,
    this.material,
    this.quality,
    this.motion,
  }) : _disjoint = true,
       _merge = false,
       cohesion = 0,
       members = const [],
       outputSize = null,
       source = null;

  /// Opt in to actual smooth SDF cohesion for ordered, explicitly registered
  /// [members] in one local [outputSize] canvas. Provide a [source] mapping
  /// the whole canvas to a caller-owned image. Each member's foreground is
  /// an independent widget and keeps its own input, focus and semantics.
  ///
  /// With no registered members, compatible horizontal Flex/Wrap or
  /// shadow-free vertical Flex arrangements of ordinary buttons can
  /// automatically share a ready retained scene. A pulled clear button
  /// joins its nearest compatible neighbor within six logical pixels.
  /// The native hit targets stay fixed. A horizontal pair of a
  /// plain identified SearchBar and an identified shadow-free button can
  /// also share compatible clear optics while neither is interacting.
  /// Direct Flex slots may use native Expanded/Flexible allocation; the
  /// actual laid-out body bounds, not flex weights, determine cohesion.
  /// Unsupported descendants retain ordinary independent paint; there is no
  /// automatic capture or implicit live cohesion. With members, [child] is
  /// an additional overlay below their foregrounds.
  /// Missing source, incompatible material/shape/quality, high contrast,
  /// or unsupported geometry uses independent member surfaces instead.
  const DropletGroup.merge({
    super.key,
    this.child = const SizedBox.shrink(),
    this.material,
    this.quality,
    this.motion,
    this.cohesion = 18,
    this.members = const [],
    this.outputSize,
    this.source,
  }) : _disjoint = false,
       _merge = true;

  final Widget child;
  final DropletMaterial? material;
  final DropletQuality? quality;
  final DropletMotion? motion;
  final double cohesion;
  final List<DropletGroupMergeMember> members;
  final Size? outputSize;
  final DropletImageSource? source;
  final bool _disjoint;
  final bool _merge;

  @internal
  static BackdropKey? backdropKeyOf(BuildContext context) =>
      DropletBackdropScope.of(context);

  @override
  State<DropletGroup> createState() => _DropletGroupState();
}

class _DropletGroupState extends State<DropletGroup> {
  final BackdropKey _key = BackdropKey();

  static Widget? _controlOwner(Widget child, {required bool flexSlot}) {
    // Flexible/Expanded only write FlexParentData. Accept exactly one
    // outer built-in wrapper on a direct Flex slot, never a generic
    // ParentDataWidget or a wrapper buried beneath a render object.
    if (flexSlot &&
        (child.runtimeType == Expanded || child.runtimeType == Flexible)) {
      child = (child as Flexible).child;
    }
    // Only known nonpainting wrappers around exactly one native control.
    while (true) {
      if (child.runtimeType == Padding) {
        final nested = (child as Padding).child;
        if (nested == null) return null;
        child = nested;
      } else if (child.runtimeType == SizedBox) {
        final nested = (child as SizedBox).child;
        if (nested == null) return null;
        child = nested;
      } else {
        break;
      }
    }
    return child.runtimeType == DropletButton ||
            child.runtimeType == DropletIconButton ||
            child.runtimeType == DropletSearchBar
        ? child
        : null;
  }

  List<Widget> _autoOwners(DropletThemeData theme) {
    final child = widget.child;
    if (widget.source != null || widget.outputSize != null) return const [];
    if (!widget._merge && !widget._disjoint) {
      // A single identified body: no foreign foreground is ever hoisted.
      if ((child.runtimeType == DropletButton ||
              child.runtimeType == DropletIconButton) &&
          (child as DropletButton).glassId != null) {
        return [child];
      }
      if (child.runtimeType == DropletSearchBar &&
          (child as DropletSearchBar).glassId != null) {
        return [child];
      }
      return const [];
    }
    if (!widget._merge) return const [];
    final List<Widget> children;
    if ((child.runtimeType == Row ||
            child.runtimeType == Column ||
            child.runtimeType == Flex) &&
        child is Flex &&
        child.clipBehavior == Clip.none) {
      children = child.children;
    } else if (child.runtimeType == Wrap &&
        child is Wrap &&
        child.direction == Axis.horizontal &&
        child.clipBehavior == Clip.none) {
      children = child.children;
    } else {
      return const [];
    }
    if (children.length < 2 || children.length > 5) return const [];
    final owners = <Widget>[];
    for (final slot in children) {
      final owner = _controlOwner(slot, flexSlot: child is Flex);
      if (owner == null) return const [];
      owners.add(owner);
    }
    if (owners.any((owner) => owner is DropletSearchBar)) {
      // Mixed controls have only been designed for a two-slot horizontal
      // Flex. Keep existing button-only arrangements independent of this
      // opt-in, and leave the actual geometry and sampling checks intact.
      if (child is! Flex ||
          child.direction != Axis.horizontal ||
          owners.length != 2 ||
          theme.material != DropletMaterial.clear ||
          (theme.buttonMaterial != null &&
              theme.buttonMaterial != DropletMaterial.clear)) {
        return const [];
      }
      final searches = owners.whereType<DropletSearchBar>().toList();
      final buttons = owners.whereType<DropletButton>().toList();
      if (searches.length != 1 || buttons.length != 1) return const [];
      final search = searches.single;
      final button = buttons.single;
      if (search.glassId == null ||
          search.focusNode == null ||
          search.material != null ||
          button.glassId == null ||
          button.shadows ||
          button.material != null) {
        return const [];
      }
    }
    return owners;
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context).copyWith(
      material: widget.material,
      quality: widget.quality,
      motion: widget.motion,
    );
    final owners = _autoOwners(theme);
    return DropletTheme(
      data: theme,
      child: DropletBackdropScope(
        backdropKey: widget._disjoint ? _key : null,
        child: widget.members.isEmpty && (widget._merge || owners.isNotEmpty)
            ? DropletAutoMergeHost(
                owners: owners,
                cohesion: widget.cohesion,
                child: widget.child,
              )
            : DropletAutoMergeScope.disabled(
                child: widget._merge
                    ? DropletGroupMergeLayout(
                        members: widget.members,
                        cohesion: widget.cohesion,
                        outputSize: widget.outputSize,
                        source: widget.source,
                        child: widget.child,
                      )
                    : widget.child,
              ),
      ),
    );
  }
}
