# Gallery startup and first selection

[Read the results and limitations](../../../docs/measurements/startup-2026-12-31.md).

- [Gallery](gallery.json) binds the docs and component checks to release artifact hashes. The four runs each cover Tabs and Checkbox.
- [Web](web.json) records every completed visit. Build 0 is the previous Gallery and build 1 is the new Gallery. Times are milliseconds since navigation. The screenshot comparisons use the first pair of each type. The comparison counts RGB pixel differences across the whole viewport with no tolerance.
- [macOS](macos.json) includes the measured interaction windows, process memory and individual preparation frame timings. Each preparation tuple contains build, raster and total microseconds. The first baseline launch lacked the preparation observer. Use the frame counts to distinguish idle windows from measured work. The five probe runs change one drawing decision at a time and do not contribute to the before/after medians.
- [Intermediate results](intermediate.json) use the same schema, with `fontTransferBytes` covering the TTF responses only. They document the stage before versioning the engine and asset URLs.
- [Settled captures](settled.json) contain the runtime requests and screenshot hashes after a 1.5 second wait for each renderer.
- [Additional startup trials](trials.json) distinguish the controlled 50 Mbps experiments from the separate live preload test.

## Repeat the native experiment

Use the public repository on macOS with Flutter 3.50.4. The patch limits the existing harness to the four Vertical Tabs trials, records initial frame timings and assigns a dedicated bundle identifier. The launch helper gives the app foreground focus. It collects the benchmark protocol when the app exits. Process RSS comes from Dart because the launcher process is a shell. Keep the app in the foreground until it closes.

From the public checkout, choose a revision and a fresh short suffix for every build. Separate shader entry names exercise first use without clearing shared caches. The driver may still reuse compiled code. Use a new temporary directory per launch.

```sh
set -eu
ref=c449c3f  # baseline 2024db8
suffix=trial01
evidence="$PWD/reference/results/startup-2026-12-31"
export T="$(mktemp -d)"
cp "$evidence/foreground.sh" "$T/"
chmod +x "$T/foreground.sh"
git archive "$ref" pkg/droplets_ui | tar -xf - -C "$T"
cd "$T/pkg/droplets_ui/example"
patch -p1 < "$evidence/focused.patch"
sed -i '' "s/tabs_lens[.]frag/tabs_$suffix.frag/g" \
  ../pubspec.yaml ../lib/src/controls/droplet_tabs_optical_lens.dart
mv ../shaders/tabs_lens.frag "../shaders/tabs_$suffix.frag"
flutter pub get --enforce-lockfile
flutter build macos --profile --no-pub -t lib/component_phone_benchmark.dart \
  --dart-define=COMPONENT_PHONE_ROUNDS=3
python3 tool/component_macos_profile.py "$T/report.json" \
  --app build/macos/Build/Products/Profile/droplets_ui_bench_mac.app \
  --expected-bundle-id com.example.dropletsUiBenchMac --timeout 180
```

Confirm a complete 12-window report, check host contention and inspect the first selection window separately from the remaining steady interactions. Repeating a launch of an existing binary can bypass the stall that this test is designed to detect.
