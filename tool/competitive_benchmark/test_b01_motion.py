"""Lightweight contract tests only; these examples are not benchmark evidence."""
import subprocess
import unittest
from pathlib import Path

from compare_fixture_phases import (
    FLUTTER_IDLE_KEYS, ORIGINAL_IDLE_KEYS, PHASES, select_phases, validate_idle,
)


def static_flutter():
    zeros = dict.fromkeys(FLUTTER_IDLE_KEYS, 0)
    return dict(
        motion='static', freshness='retained', diagnosticsEnabled=True,
        warmupSeconds=5, measurementSeconds=30, elapsedUs=30000100,
        cycles=[], frameTimingCallbackRows=[], frameTimingWindowRows=[],
        frameTimingWindow={'afterUs': 10, 'throughUs': 10},
        summary={'cycleWallUs': {'count': 0}},
        preflightPhases=[{'phase': 0}],
        processRssStartBytes=100, processRssEndBytes=100,
        staticIdle=dict(
            phase=0, warmupElapsedUs=6500000, measurementElapsedUs=30000100,
            preflightWork={**zeros, 'explicitPaint': 1, 'layerPaint': 1,
                           'artifactCapture': 3},
            warmupDeltas=zeros.copy(), measurementDeltas=zeros.copy(),
            zeroWorkPassed=True,
        ),
    )


def static_original():
    zeros = dict.fromkeys(ORIGINAL_IDLE_KEYS, 0)
    return dict(
        motion='static', freshness='retained', warmupMs=5000,
        measurementMs=30000, elapsedMs=30001, samples=[], gpuSamples=[],
        processRssStartBytes=100, processRssEndBytes=100,
        staticIdle=dict(
            phase=0, warmupElapsedMs=5001, measurementElapsedMs=30001,
            preflightWork={**zeros, 'renderCalls': 1, 'webglDraws': 1,
                           'compositeDraws': 2, 'artifactCaptures': 3},
            warmupDeltas=zeros.copy(), measurementDeltas=zeros.copy(),
            rafCallbackRows=[], zeroWorkPassed=True,
        ),
    )


def reference(phases):
    return {'captures': [{'motionPhase': p} for p in phases]}


class MotionReportTests(unittest.TestCase):
    def test_empty_static_callback_windows(self):
        self.assertEqual(select_phases(static_flutter(), reference([0])),
                         ('static', [0]))
        self.assertEqual(select_phases(static_flutter(), reference(PHASES)),
                         ('static', [0]))
        validate_idle(static_original(), 'original')

    def test_passive_flutter_callbacks_are_allowed(self):
        f = static_flutter()
        f['frameTimingWindow']['throughUs'] = 20
        f['frameTimingCallbackRows'] = [{'vsyncUs': 9}, {'vsyncUs': 15}]
        f['frameTimingWindowRows'] = [{'vsyncUs': 15}]
        validate_idle(f, 'flutter')
        f['frameTimingWindowRows'] = []
        with self.assertRaises(ValueError):
            validate_idle(f, 'flutter')

    def test_static_rejects_idle_paint_capture_and_raf(self):
        for factory, runtime, counter in (
            (static_flutter, 'flutter', 'explicitPaint'),
            (static_flutter, 'flutter', 'captureStarted'),
            (static_original, 'original', 'webglDraws'),
            (static_original, 'original', 'requestedRaf'),
        ):
            for window in ('warmupDeltas', 'measurementDeltas'):
                with self.subTest(runtime=runtime, counter=counter, window=window):
                    report = factory()
                    report['staticIdle'][window][counter] = 1
                    with self.assertRaises(ValueError):
                        validate_idle(report, runtime)

    def test_static_rejects_missing_counter_duration_rss_and_scroll(self):
        for runtime, factory in (('flutter', static_flutter), ('original', static_original)):
            for case in ('counter', 'duration', 'rss', 'scroll'):
                report = factory()
                if case == 'counter':
                    report['staticIdle']['measurementDeltas'].pop(
                        next(iter(report['staticIdle']['measurementDeltas'])))
                elif case == 'duration':
                    report['staticIdle']['warmupElapsedUs' if runtime == 'flutter'
                                         else 'warmupElapsedMs'] = 1
                elif case == 'rss':
                    report['processRssStartBytes'] = None
                else:
                    report['freshness'] = 'scroll'
                with self.subTest(runtime=runtime, case=case), self.assertRaises(ValueError):
                    validate_idle(report, runtime)

    def test_animated_legacy_default_and_phase_inventory(self):
        f = {'preflightPhases': [{'phase': p} for p in PHASES]}
        self.assertEqual(select_phases(f, reference(PHASES)), ('animated', PHASES))
        with self.assertRaises(ValueError):
            select_phases(f, reference([0]))
        with self.assertRaises(ValueError):
            select_phases(f, reference(PHASES), 'static')
        s = static_flutter()
        s['preflightPhases'].append({'phase': 17})
        with self.assertRaises(ValueError):
            select_phases(s, reference(PHASES))


class OriginalCliTests(unittest.TestCase):
    def test_original_cli_no_browser(self):
        script = Path(__file__).with_name('run_original.mjs')
        for args, success in (
            ([], True),
            (['--motion', 'animated', '--freshness', 'scroll'], True),
            (['--motion', 'static'], True),
            (['--motion', 'static', '--freshness', 'scroll'], False),
            (['--motion', 'invalid'], False),
            (['--motion', 'static', '--motion', 'animated'], False),
            (['--motion'], False),
        ):
            with self.subTest(args=args):
                result = subprocess.run(
                    ['node', str(script), '--hardware', '--check', *args],
                    capture_output=True, text=True, timeout=15,
                )
                self.assertEqual(result.returncode == 0, success, result.stderr)
                if success:
                    self.assertIn('no browser started', result.stdout)


if __name__ == '__main__':
    unittest.main()
