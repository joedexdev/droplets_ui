import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_cohesion_surface.dart';
import 'droplet_material.dart';
import 'droplet_morph.dart';
import 'droplet_source.dart';
import 'droplet_surface.dart';

/// One explicitly registered body and its independent foreground.
///
/// [id] is unique within its group and stable across geometry changes.
/// [glassId] is an optional, separate visual identity. When every member
/// supplies a unique glassId, compatible geometry changes are animated by
/// the group's optical renderer. Foreground element identity still uses id.
/// [bounds] are logical pixels in the group's local output canvas.
/// [child] should be a foreground-only widget, such as a transparent native
/// button; a child that paints its own glass will still paint that glass.
/// An unsupported [shape], [material] or [quality] prevents the whole group
/// from merging, so incompatible surfaces are never silently combined.
@immutable
final class DropletGroupMergeMember {
  const DropletGroupMergeMember({
    required this.id,
    required this.bounds,
    required this.child,
    this.glassId,
    this.shape = const StadiumBorder(),
    this.material,
    this.quality,
  });

  final Object id;
  final Object? glassId;
  final Rect bounds;
  final Widget child;
  final ShapeBorder shape;
  final DropletMaterial? material;
  final DropletQuality? quality;
}

/// Group-owned layout; registrations determine both the paint geometry and
/// the actual foreground position, with no measurement or capture of widgets.
@internal
class DropletGroupMergeLayout extends StatelessWidget {
  const DropletGroupMergeLayout({
    super.key,
    required this.members,
    required this.cohesion,
    required this.outputSize,
    required this.source,
    required this.child,
  });

  final List<DropletGroupMergeMember> members;
  final double cohesion;
  final Size? outputSize;
  final DropletImageSource? source;
  final Widget child;

  static bool _contains(Rect outer, Rect inner) =>
      inner.left >= outer.left &&
      inner.top >= outer.top &&
      inner.right <= outer.right &&
      inner.bottom <= outer.bottom;

  static BorderRadius? _corners(
    DropletGroupMergeMember member,
    TextDirection direction,
  ) {
    final shape = member.shape;
    if (shape is StadiumBorder && shape.side == BorderSide.none) {
      return BorderRadius.circular(member.bounds.shortestSide / 2);
    }
    if (shape is RoundedRectangleBorder && shape.side == BorderSide.none) {
      final corners = shape.borderRadius.resolve(direction);
      for (final radius in [
        corners.topLeft,
        corners.topRight,
        corners.bottomRight,
        corners.bottomLeft,
      ]) {
        if (!radius.x.isFinite || radius.x < 0 || radius.x != radius.y) {
          return null;
        }
      }
      // Flutter scales overlapping RRect radii as a unit. The cohesion
      // renderer uses a bounded quadrant SDF; only accept the subset that
      // represents the same contour, after Flutter's own radius scaling.
      final scaled = corners.toRRect(member.bounds).scaleRadii();
      final resolved = [
        scaled.tlRadius,
        scaled.trRadius,
        scaled.brRadius,
        scaled.blRadius,
      ];
      if (resolved.any((r) => r.x > member.bounds.shortestSide / 2)) {
        return null;
      }
      return BorderRadius.only(
        topLeft: resolved[0],
        topRight: resolved[1],
        bottomRight: resolved[2],
        bottomLeft: resolved[3],
      );
    }
    return null;
  }

  static bool _supported(DropletMaterial material) =>
      !material.isSolid &&
      material.optics.bendMode == DropletBendMode.edge &&
      material.optics.reflection == 0 &&
      material.optics.pressLight == null;

  /// An all-or-nothing plan preserves per-member material and ordering when
  /// any registration cannot participate in the common optical field.
  DropletCohesionGeometry? _geometry(
    Size actual,
    Size requested,
    DropletThemeData theme,
    TextDirection direction,
    bool highContrast,
  ) {
    if (highContrast ||
        actual != requested ||
        source?.isValid != true ||
        (members.length == 1 && members.first.glassId == null) ||
        members.length > DropletCohesionGeometry.maxShapes ||
        !cohesion.isFinite ||
        cohesion < 0) {
      return null;
    }
    final material = members.first.material ?? theme.material;
    final quality = members.first.quality ?? theme.quality;
    if (!_supported(material)) return null;
    final canvas = Offset.zero & actual;
    final shapes = <DropletCohesionShape>[];
    for (final member in members) {
      if ((member.material ?? theme.material) != material ||
          (member.quality ?? theme.quality) != quality ||
          !_contains(canvas, member.bounds)) {
        return null;
      }
      final corners = _corners(member, direction);
      if (corners == null) return null;
      shapes.add(
        DropletCohesionShape.roundedRect(member.bounds, corners: corners),
      );
    }
    return DropletCohesionGeometry(shapes: shapes, smoothness: cohesion);
  }

  DropletImageSource? _individualSource(Rect bounds, Size requested) {
    final imageSource = source;
    if (imageSource == null ||
        !imageSource.isValid ||
        !_contains(Offset.zero & requested, bounds)) {
      return null;
    }
    final region = imageSource.region;
    return DropletImageSource(
      imageSource.image,
      rect: Rect.fromLTRB(
        region.left + bounds.left / requested.width * region.width,
        region.top + bounds.top / requested.height * region.height,
        region.left + bounds.right / requested.width * region.width,
        region.top + bounds.bottom / requested.height * region.height,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requested = outputSize;
    if (requested == null || !requested.isFinite || requested.isEmpty) {
      throw ArgumentError(
        'Registered DropletGroup.merge requires a finite positive outputSize.',
      );
    }
    final ids = <Object>{};
    final glassIds = <Object>{};
    for (final member in members) {
      if (!ids.add(member.id) ||
          !member.bounds.isFinite ||
          member.bounds.isEmpty) {
        throw ArgumentError(
          'Merge registrations require unique IDs and finite positive bounds.',
        );
      }
      final glassId = member.glassId;
      if (glassId != null && !glassIds.add(glassId)) {
        throw ArgumentError('Merge registrations require unique glassIds.');
      }
    }
    final theme = DropletTheme.of(context);
    final direction = Directionality.of(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    return SizedBox.fromSize(
      size: requested,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final actual = constraints.biggest;
          final geometry = _geometry(
            actual,
            requested,
            theme,
            direction,
            highContrast,
          );
          Widget optical = const SizedBox.expand();
          if (geometry != null) {
            final material = members.first.material ?? theme.material;
            final quality = members.first.quality ?? theme.quality;
            final imageSource = source!;
            optical = members.every((member) => member.glassId != null)
                ? DropletAnimatedMorph(
                    outputSize: actual,
                    geometry: geometry,
                    source: imageSource,
                    material: material,
                    quality: quality,
                    morphId: _MergeMorphIdentity(
                      ids: members.map((member) => member.glassId!).toList(),
                      image: imageSource.image,
                      region: imageSource.region,
                      material: material,
                      quality: quality,
                    ),
                  )
                : DropletCohesionSurface(
                    outputSize: actual,
                    geometry: geometry,
                    source: imageSource,
                    material: material,
                    quality: quality,
                  );
          }
          return Stack(
            children: [
              Positioned.fill(child: IgnorePointer(child: optical)),
              Positioned.fill(child: child),
              for (final member in members)
                Positioned.fromRect(
                  key: _MemberKey(member.id),
                  rect: member.bounds,
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      IgnorePointer(
                        child: geometry != null
                            ? const SizedBox.expand()
                            : DropletSurface(
                                shape: member.shape,
                                material: member.material ?? theme.material,
                                quality: member.quality ?? theme.quality,
                                source: _individualSource(
                                  member.bounds,
                                  requested,
                                ),
                                child: const SizedBox.expand(),
                              ),
                      ),
                      member.child,
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// Compare ordered visual IDs and source ownership, independently of the
// foreground's keyed element identity. A changed mapping/material/quality
// must start a new optical transition scope. Each group owns its own
// DropletAnimatedMorph element; equal IDs in sibling/nested groups never interact.
@immutable
final class _MergeMorphIdentity {
  const _MergeMorphIdentity({
    required this.ids,
    required this.image,
    required this.region,
    required this.material,
    required this.quality,
  });

  final List<Object> ids;
  final Object image;
  final Rect region;
  final DropletMaterial material;
  final DropletQuality quality;

  @override
  bool operator ==(Object other) =>
      other is _MergeMorphIdentity &&
      listEquals(ids, other.ids) &&
      identical(image, other.image) &&
      region == other.region &&
      material == other.material &&
      quality == other.quality;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(ids),
    identityHashCode(image),
    region,
    material,
    quality,
  );
}

// A private key type namespaces registrations against arbitrary caller keys.
class _MemberKey extends ValueKey<Object> {
  const _MemberKey(super.value);
}
