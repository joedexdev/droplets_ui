import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/liquid_theme.dart';
import 'liquid_control_action.dart';
import 'liquid_glyph.dart';
import 'liquid_notice_ink.dart';
import 'liquid_overlay_labels.dart';

import '../foundation/liquid_gather_surface.dart';
import '../foundation/liquid_material.dart';
import '../foundation/liquid_page_optics.dart';
import '../foundation/liquid_page_optics_host.dart';
import '../foundation/liquid_source.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_accessible_motion.dart';
import 'liquid_snack_bar.dart';

part 'liquid_toast_scope.dart';

/// A title/description notification on the Widgets notification queue.
/// This does not create a global toaster, a competing overlay or extra timers.
class LiquidToast {
  const LiquidToast({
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
  final LiquidSnackBarAction? action;
  final LiquidMaterial? material;
  final Duration duration;
  final bool? persist;
  final bool showCloseIcon;

  /// Show in the nearest bounded stack. The existing [show] method keeps
  /// its shared LiquidNotificationHost queue and close handle.
  LiquidToastHandle showScoped(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) => LiquidToastScope.of(context).show(this, animationStyle: animationStyle);

  LiquidSnackBarHandle show(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) => LiquidSnackBar(
    behavior: LiquidSnackBarBehavior.floating,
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

LiquidSnackBarHandle showLiquidToast(
  BuildContext context,
  LiquidToast toast, {
  AnimationStyle? animationStyle,
}) => toast.show(context, animationStyle: animationStyle);
