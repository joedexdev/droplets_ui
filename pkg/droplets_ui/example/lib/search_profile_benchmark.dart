// Profile the public search path with the same source and queries on each
// revision. The synchronous controller measurement includes all listeners.
// End of frame is the framework boundary and excludes raster and presentation.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/widgets.dart';

const _queries = [
  'n',
  'ne',
  'new',
  'new r',
  'ré',
  'note',
  'meet',
  'folder',
  'cafe',
  'sik',
  'zzz',
];

Future<void> main() async {
  if (!kProfileMode) throw StateError('Use a profile build');
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xffdadfea), BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(448, 368);
  picture.dispose();
  const labels = [
    'Travel notes',
    'Résumé',
    'Friday news',
    'Café meeting',
    'Şikâyet',
    'Design-review',
    'New report',
    'Reading list',
  ];
  final controller = TextEditingController();
  final layer = DropletSearchLayer(
    value: 'local',
    label: 'Local',
    icon: const SizedBox.square(dimension: 16),
    items: List.generate(
      1000,
      (i) => DropletSearchItem(
        value: '$i',
        label: '${labels[i % labels.length]} $i',
        keywords: ['project $i', 'folder ${i % 13}'],
      ),
    ),
  );
  final key = GlobalKey();
  runApp(
    WidgetsApp(
      color: const Color(0xff222222),
      builder: (_, _) => Overlay.wrap(
        child: Center(
          child: SizedBox(
            width: 448,
            child: DropletSearchBar.layered(
              key: key,
              controller: controller,
              source: DropletImageSource(image),
              layers: [layer],
              limit: 6,
            ),
          ),
        ),
      ),
    ),
  );
  try {
    await binding.endOfFrame;
    await Future<void>.delayed(const Duration(seconds: 1));
    final sync = <int>[], frame = <int>[];
    for (var pass = 0; pass < 6; pass++) {
      for (final query in _queries) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        final value = TextEditingValue(
          text: query,
          selection: TextSelection.collapsed(offset: query.length),
        );
        final watch = Stopwatch()..start();
        controller.value = value;
        final syncUs = watch.elapsedMicroseconds;
        await binding.endOfFrame;
        final frameUs = watch.elapsedMicroseconds;
        if (controller.text != query || key.currentContext == null) {
          throw StateError('Search not mounted or query lost');
        }
        if (pass > 0) {
          sync.add(syncUs);
          frame.add(frameUs);
        }
      }
    }
    if ((key.currentContext!.findRenderObject()! as RenderBox).size.height <=
        48) {
      throw StateError('Results panel did not open');
    }
    final view = View.of(key.currentContext!);
    final result =
        'SEARCH_RESULT ${jsonEncode({
          'sdk': Platform.version,
          'window': [view.physicalSize.width, view.physicalSize.height, view.devicePixelRatio, view.display.refreshRate],
          'queries': _queries,
          'syncUs': sync,
          'frameworkFrameUs': frame,
        })}';
    if (Platform.isAndroid) {
      // Android does not forward the process stdout stream to logcat.
      debugPrintSynchronously(result);
    } else {
      stdout.writeln(result);
      await stdout.flush();
    }
    exit(0);
  } catch (error, stack) {
    stderr.writeln('$error\n$stack');
    exit(1);
  }
}
