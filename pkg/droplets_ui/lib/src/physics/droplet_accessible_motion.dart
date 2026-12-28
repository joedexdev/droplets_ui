import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';

/// Shared internal policy for decorative motion. Keep the native control's
/// state, focus, semantics and direct manipulation independent of this flag.
bool dropletSystemReducedMotion(BuildContext context) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
    (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

bool dropletReducedMotion(BuildContext context) =>
    dropletSystemReducedMotion(context) ||
    !DropletTheme.of(context).motion.enabled;
