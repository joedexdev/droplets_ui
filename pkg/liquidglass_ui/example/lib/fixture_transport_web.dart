import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

// Only the owned local B13 launcher supplies these transport functions.
// They carry fixture files, untimed output bytes and measurement boundaries,
// not application state, animation values or shader success signals.
@JS('liquidFixtureRead')
external JSPromise<JSString> _read(JSString path);

@JS('liquidFixtureWrite')
external JSPromise<JSBoolean> _write(JSString name, JSString base64);

@JS('liquidFixtureEnvironment')
external JSString _environment();

@JS('liquidFixtureMeasurementStart')
external void _measurementStart();

@JS('liquidFixtureMeasurementEnd')
external void _measurementEnd();

@JS('liquidFixtureFinish')
external void _finish(JSNumber code, JSString message);

List<String> fixtureArguments(List<String> args) => [
  for (final entry in Uri.base.queryParameters.entries)
    '--${entry.key}=${entry.value}',
];

bool fixtureOutputExists(String path) {
  if (path != 'owned-browser-output') {
    throw ArgumentError('Browser output must be owned by the B13 launcher');
  }
  return false;
}

Future<void> fixtureCreateOutput(String path) async {}

Future<String> fixtureReadManifest(String path) async =>
    utf8.decode(base64Decode((await _read(path.toJS).toDart).toDart));

Future<Uint8List> fixtureReadSource(String manifest, String member) async =>
    base64Decode(
      (await _read(
        Uri.parse(manifest).resolve(member).toString().toJS,
      ).toDart).toDart,
    );

Future<void> fixtureWriteBytes(
  String output,
  String name,
  Uint8List bytes,
) async {
  if (!(await _write(name.toJS, base64Encode(bytes).toJS).toDart).toDart) {
    throw StateError('Launcher rejected artifact $name');
  }
}

Map<String, Object?> fixtureEnvironment() =>
    (jsonDecode(_environment().toDart) as Map).cast<String, Object?>();

int? fixtureRss() => null;

void fixtureMeasurementStart() => _measurementStart();
void fixtureMeasurementEnd() => _measurementEnd();

void fixtureFinish(int code, String message) =>
    _finish(code.toJS, message.toJS);
