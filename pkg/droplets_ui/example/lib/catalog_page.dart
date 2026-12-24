import 'package:flutter/widgets.dart';

import 'catalog_appearance.dart';
import 'catalog_text.dart';

/// The docs use a fixed header and optional bottom bar. This shell retains the
/// page's full constraint space, and only overlays the bar on the optical lab
/// screens which explicitly put content behind it.
class CatalogPage extends StatelessWidget {
  const CatalogPage({
    super.key,
    required this.body,
    this.header,
    this.bottomBar,
    this.behindBar = false,
    this.behindHeader = false,
    this.background,
  });
  final Widget body;
  final Widget? header, bottomBar;
  final Color? background;
  final bool behindBar, behindHeader;

  @override
  Widget build(BuildContext context) {
    final bottom = bottomBar;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null && !behindHeader) header!,
        Expanded(child: body),
        if (bottom != null && !behindBar) bottom,
      ],
    );
    final colors = CatalogAppearance.of(context);
    return DefaultTextStyle(
      style: CatalogType.bodyMedium.copyWith(
        color: colors.foreground,
        decoration: TextDecoration.none,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: colors.foreground),
        child: ColoredBox(
          color: background ?? colors.background,
          child:
              (bottom == null || !behindBar) &&
                  (header == null || !behindHeader)
              ? content
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    content,
                    if (header != null && behindHeader)
                      Align(alignment: Alignment.topCenter, child: header),
                    if (bottom != null && behindBar)
                      Align(alignment: Alignment.bottomCenter, child: bottom),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Documentation pages preserve Navigator history, accessibility names and
/// the platform's reduce-motion preference without relying on a design kit.
PageRoute<T> catalogPageRoute<T>({
  RouteSettings? settings,
  required WidgetBuilder builder,
}) => PageRouteBuilder<T>(
  settings: settings,
  pageBuilder: (context, animation, secondaryAnimation) => builder(context),
  transitionDuration: const Duration(milliseconds: 200),
  reverseTransitionDuration: const Duration(milliseconds: 160),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      MediaQuery.disableAnimationsOf(context)
      ? child
      : FadeTransition(
          opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
          child: child,
        ),
);

PageRoute<T> catalogRouteFactory<T>(
  RouteSettings settings,
  WidgetBuilder builder,
) => catalogPageRoute<T>(settings: settings, builder: builder);
