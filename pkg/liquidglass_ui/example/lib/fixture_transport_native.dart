import 'dart:io';
import 'dart:typed_data';

List<String> fixtureArguments(List<String> args) => args;

bool fixtureOutputExists(String path) => Directory(path).existsSync();

Future<void> fixtureCreateOutput(String path) async {
  await Directory(path).create(recursive: true);
}

Future<String> fixtureReadManifest(String path) => File(path).readAsString();

Future<Uint8List> fixtureReadSource(String manifest, String member) =>
    File('${File(manifest).parent.path}/$member').readAsBytes();

Future<void> fixtureWriteBytes(
  String output,
  String name,
  Uint8List bytes,
) async {
  await File('$output/$name').writeAsBytes(bytes, flush: true);
}

Map<String, Object?> fixtureEnvironment() => {
  'sdk': Platform.version,
  'os': Platform.operatingSystemVersion,
  'pid': pid,
  'executable': Platform.resolvedExecutable,
};

int fixtureRss() => ProcessInfo.currentRss;

void fixtureMeasurementStart() {}
void fixtureMeasurementEnd() {}

void fixtureFinish(int code, String message) {
  (code == 0 ? stdout : stderr).writeln(message);
  exit(code);
}
