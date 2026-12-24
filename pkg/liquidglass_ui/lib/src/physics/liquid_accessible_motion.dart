import 'package:flutter/widgets.dart';

import '../theme/liquid_theme.dart';

/// Shared internal policy for decorative motion. Keep the native control's
/// state, focus, semantics and direct manipulation independent of this flag.
bool liquidSystemReducedMotion(BuildContext context) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
    (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

bool liquidReducedMotion(BuildContext context) =>
    liquidSystemReducedMotion(context) ||
    !LiquidTheme.of(context).motion.enabled;
