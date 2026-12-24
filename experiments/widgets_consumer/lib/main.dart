import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

void main() => runApp(const ConsumerApp());

class ConsumerApp extends StatelessWidget {
  const ConsumerApp({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xff18181b),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    builder: (_, navigator) => LiquidNotificationHost(child: navigator!),
    home: Builder(
      builder: (context) => Center(
        child: LiquidPopupMenuButton<String>(
          itemBuilder: (_) => const [
            LiquidPopupMenuItem(value: 'notice', child: Text('Show notice')),
          ],
          onSelected: (_) =>
              const LiquidSnackBar(content: Text('Saved')).show(context),
          child: const Text('Account menu'),
        ),
      ),
    ),
  );
}
