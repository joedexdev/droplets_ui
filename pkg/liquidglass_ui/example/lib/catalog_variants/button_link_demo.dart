import '../catalog_demos/reference_button_icon.dart';
import '../catalog_demos/reference_button_stage.dart';
import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned example: glass-button-link. Flutter-native local route, not a
/// browser anchor/asChild replacement. No external navigation or network.
class ButtonLinkDemo extends StatelessWidget {
  const ButtonLinkDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    // The source has a solid neutral stage with an optical tinted link, not
    // the flat fallback. Keep a real scene source behind the button.
    return ReferenceButtonStage(
      grid: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Start building',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 30,
              height: 1.2,
              fontWeight: FontWeight.w600,
              letterSpacing: -.75,
              color: dark ? const Color(0xffffffff) : const Color(0xff171717),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Everything you need is in the docs.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 16,
              height: 1.5,
              letterSpacing: 0,
              color: dark ? const Color(0xffa1a1a1) : const Color(0xff525252),
            ),
          ),
          const SizedBox(height: 24),
          LiquidButton(
            material: const LiquidMaterial.tinted(Color(0xff7f22fe)),
            style: const LiquidButtonStyle(
              foregroundColor: WidgetStatePropertyAll(CatalogAppearance.white),
              minimumSize: WidgetStatePropertyAll(Size(0, 48)),
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 24),
              ),
              textStyle: WidgetStatePropertyAll(
                TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 15,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ),
            onPressed: () => Navigator.of(context).push<void>(
              PageRouteBuilder<void>(
                pageBuilder: (context, _, _) => ColoredBox(
                  color: CatalogAppearance.of(context).background,
                  child: SafeArea(
                    child: Column(
                      children: [
                        const LiquidAppBar(title: Text('Local guide')),
                        Expanded(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Use LiquidButton with a native action.',
                                  ),
                                  const SizedBox(height: 16),
                                  LiquidButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Return to example'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Read the docs'),
                SizedBox(width: 8),
                ReferenceIcon(
                  CatalogIcons.arrow_forward,
                  size: 18,
                  color: Color(0xffffffff),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
