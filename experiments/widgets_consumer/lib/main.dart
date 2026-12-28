import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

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
    builder: (_, navigator) => DropletNotificationHost(child: navigator!),
    home: Builder(
      builder: (context) => Center(
        child: DropletPopupMenuButton<String>(
          itemBuilder: (_) => const [
            DropletPopupMenuItem(value: 'notice', child: Text('Show notice')),
          ],
          onSelected: (_) =>
              const DropletSnackBar(content: Text('Saved')).show(context),
          child: const Text('Account menu'),
        ),
      ),
    ),
  );
}
