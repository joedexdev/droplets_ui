import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

Widget slideHost(
  Future<void> Function()? onConfirm, {
  bool endpoint = false,
  bool flick = false,
  bool reduced = true,
  double threshold = .9,
  TextDirection direction = TextDirection.ltr,
  Object? resetKey,
  Duration? resetAfter,
  void Function(Object, StackTrace)? onError,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: Directionality(
            textDirection: direction,
            child: SizedBox(
              width: 320,
              child: DropletSlideToConfirm(
                material: const DropletMaterial.solid(Colors.blueGrey),
                confirmOnReachEnd: endpoint,
                confirmOnFastFlick: flick,
                threshold: threshold,
                resetKey: resetKey,
                resetAfter: resetAfter,
                onError: onError,
                onConfirm: onConfirm,
                child: const Text('Slide'),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);
