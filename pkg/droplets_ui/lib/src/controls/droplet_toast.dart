import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';
import 'droplet_control_action.dart';
import 'droplet_glyph.dart';
import 'droplet_notice_ink.dart';
import 'droplet_overlay_labels.dart';

import '../foundation/droplet_gather_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_page_optics.dart';
import '../foundation/droplet_page_optics_host.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import 'droplet_snack_bar.dart';

part 'droplet_toast_scope.dart';

/// A title/description notification on the Widgets notification queue.
/// This does not create a global toaster, a competing overlay or extra timers.
class DropletToast {
  const DropletToast({
    required this.title,
    this.description,
    this.icon,
    this.action,
    this.material,
    this.duration = const Duration(seconds: 4),
    this.persist,
    this.showCloseIcon = true,
  });

  final Widget title;
  final Widget? description;
  final Widget? icon;
  final DropletSnackBarAction? action;
  final DropletMaterial? material;
  final Duration duration;
  final bool? persist;
  final bool showCloseIcon;

  /// Show in the nearest bounded stack. The existing [show] method keeps
  /// its shared DropletNotificationHost queue and close handle.
  DropletToastHandle showScoped(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) =>
      DropletToastScope.of(context).show(this, animationStyle: animationStyle);

  DropletSnackBarHandle show(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) => DropletSnackBar(
    behavior: DropletSnackBarBehavior.floating,
    material: material,
    action: action,
    duration: duration,
    persist: persist,
    showCloseIcon: showCloseIcon,
    content: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[icon!, const SizedBox(width: 12)],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(
                style: const TextStyle(fontWeight: FontWeight.w600),
                child: title,
              ),
              if (description != null) ...[
                const SizedBox(height: 4),
                description!,
              ],
            ],
          ),
        ),
      ],
    ),
  ).show(context, animationStyle: animationStyle);
}

DropletSnackBarHandle showDropletToast(
  BuildContext context,
  DropletToast toast, {
  AnimationStyle? animationStyle,
}) => toast.show(context, animationStyle: animationStyle);
