"""Checks for visual comparison metrics. Optional capture dependencies required."""
import json
import hashlib
import tempfile
import unittest
from pathlib import Path

try:
    import numpy as np
    from PIL import Image
    from score_gallery import BINDING_FIELDS, measure, score
except ImportError:
    np = None


def _write_png(path, array, mode='RGB'):
    Image.fromarray(array, mode=mode).save(path)


def _base_capture(demos, **overrides):
    meta = dict(
        pin='64e81488d06060c6e5d3a4625a25d8fcf31afc0b',
        demos=demos,
        theme='light',
        viewport={'width': 67, 'height': 53},
        dpr=1,
        hover=False,
        warmupMs=2400,
        clockStepMs=16,
        traceIntervalMs=0,
        densePhaseOnsetMs=128,
        flutterMainSha256='1' * 64,
        sourceIndexSha256='2' * 64,
        driverSha256='3' * 64,
        motionDriverSha256='4' * 64,
        locale='en-US',
        timezoneId='UTC',
        flutterBuild={'pin': '64e81488d06060c6e5d3a4625a25d8fcf31afc0b',
                      'mainSha256': '1' * 64,
                      'files': {'a.dart': 'abc'}},
    )
    meta.update(overrides)
    return meta


@unittest.skipIf(np is None, 'Pillow and NumPy are only needed for visual captures')
class MetricTest(unittest.TestCase):
    def test_identical_subject_has_zero_error(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        a[10:20, 8:19] = 30
        result = measure(a, a, [236, 236, 236], 40)
        self.assertEqual(result['subjectMAE'], 0)
        self.assertEqual(result['overlap'], 1)
        self.assertEqual(result['overlapMAE'], 0)
        self.assertEqual(result['bboxMAE'], 0)
        self.assertEqual(result['stageRMSE'], 0)
        self.assertEqual(result['subjectRMSE'], 0)
        self.assertEqual(result['bboxRMSE'], 0)
        self.assertEqual(result['stageErrorOver40Fraction'], 0)
        self.assertEqual(result['subjectErrorOver40Fraction'], 0)
        self.assertEqual(result['bboxErrorOver40Fraction'], 0)
        self.assertEqual(result['refPixels'], 110)
        self.assertEqual(result['flutterPixels'], 110)
        self.assertEqual(result['unionPixels'], 110)
        self.assertEqual(result['intersectionPixels'], 110)
        self.assertEqual(result['centroidDx'], 0)
        self.assertEqual(result['centroidDy'], 0)
        self.assertFalse(result['lowOverlap'])
        self.assertEqual(result['warnings'], [])
        self.assertEqual(result['bbox'], [0, 0, 35, 36])
        self.assertEqual(result['byThreshold']['2']['unionPixels'], 110)
        self.assertEqual(result['byThreshold']['7']['unionPixels'], 110)
        self.assertEqual(result['byThreshold']['14']['unionPixels'], 110)

    def test_shift_counts_both_silhouettes(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        b = a.copy()
        a[10:20, 8:18] = 30
        b[10:20, 18:28] = 30
        result = measure(a, b, [236, 236, 236], 40)
        self.assertEqual(result['overlap'], 0)
        self.assertEqual(result['subjectMAE'], 206)
        self.assertIsNone(result['overlapMAE'])
        self.assertEqual(result['refPixels'], 100)
        self.assertEqual(result['flutterPixels'], 100)
        self.assertEqual(result['unionPixels'], 200)
        self.assertEqual(result['intersectionPixels'], 0)
        self.assertEqual(result['centroidDx'], 10.0)
        self.assertEqual(result['centroidDy'], 0.0)
        self.assertEqual(result['subjectRMSE'], 206.0)
        self.assertEqual(result['subjectErrorOver40Fraction'], 1.0)
        self.assertTrue(result['lowOverlap'])
        self.assertIn('low_overlap', result['warnings'])
        self.assertEqual(result['bbox'], [0, 0, 44, 36])

    def test_blank_pair_fails(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        with self.assertRaises(ValueError):
            measure(a, a, [236, 236, 236], 40)

    def test_peak_in_partial_tile(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        a[45:, 45:] = 30
        b = a.copy()
        b[45:, 45:] = 80
        result = measure(a, b, [236, 236, 236], 40)
        self.assertEqual(result['peakOrigin'], [40, 40])
        self.assertEqual(result['subjectMAE'], 50)
        self.assertEqual(result['overlapMAE'], 50)
        self.assertEqual(result['subjectErrorOver40Fraction'], 1.0)
        self.assertAlmostEqual(
            result['stageErrorOver40Fraction'],
            (8 * 22) / (53 * 67),
            places=6,
        )

    def test_faint_shadow_captured_by_bbox_and_low_thresholds(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        a[15:25, 20:30] = 40
        b = a.copy()
        # Add a faint shadow (delta = 8) invisible to the >14 primary mask.
        b[25:33, 20:30] = 228
        result = measure(a, b, [236, 236, 236], 40, bbox_pad=10)
        self.assertEqual(result['subjectMAE'], 0.0)
        self.assertEqual(result['overlap'], 1.0)
        self.assertEqual(result['refPixels'], 100)
        self.assertEqual(result['flutterPixels'], 100)
        self.assertGreater(result['bboxMAE'], 0.0)
        self.assertGreater(result['bboxRMSE'], 0.0)
        self.assertEqual(result['bbox'], [10, 5, 40, 35])
        # Threshold 2 and 7 capture the 80 faint shadow pixels directly.
        self.assertEqual(result['byThreshold']['14']['flutterPixels'], 100)
        self.assertEqual(result['byThreshold']['7']['flutterPixels'], 180)
        self.assertEqual(result['byThreshold']['2']['flutterPixels'], 180)
        self.assertGreater(result['byThreshold']['7']['subjectMAE'], 0.0)
        self.assertEqual(result['byThreshold']['7']['overlapMAE'], 0.0)

    def test_partial_shift_separates_overlap_mae_and_warns_low_overlap(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        b = a.copy()
        a[10:20, 10:20] = 36
        # Shift right by 8 px so only 2x10=20 px overlap, matching color inside overlap.
        b[10:20, 18:28] = 36
        result = measure(a, b, [236, 236, 236], 40)
        self.assertEqual(result['intersectionPixels'], 20)
        self.assertEqual(result['unionPixels'], 180)
        self.assertAlmostEqual(result['overlap'], 20 / 180, places=4)
        self.assertEqual(result['overlapMAE'], 0.0)
        self.assertGreater(result['subjectMAE'], 100.0)
        self.assertEqual(result['centroidDx'], 8.0)
        self.assertEqual(result['centroidDy'], 0.0)
        self.assertTrue(result['lowOverlap'])
        self.assertEqual(result['warnings'], ['low_overlap'])

    def test_identical_fallback_pixels_cannot_certify_a_reference_capture(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        a[10:20, 10:20] = 30
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'])))
            _write_png(d / 'demo-a-r.png', a)
            _write_png(d / 'demo-a-f.png', a)
            report = score(d)
            self.assertEqual(report['pairs'][0]['captureReadiness'], 'unknown')
            records = {'demo-a:r': {'status': 'fallback', 'webgl2': True},
                       'demo-a:f': {'canvasReady': True, 'webgl2': True}}
            (d / 'readiness.json').write_text(json.dumps({'records': records}))
            report = score(d)
            self.assertEqual(report['pairs'][0]['subjectMAE'], 0)
            self.assertEqual(report['pairs'][0]['captureReadiness'], 'failed')
            self.assertIn('capture_readiness_failed', report['pairs'][0]['warnings'])
            self.assertEqual(report['captureReadiness']['failed'], 1)
            records['demo-a:r']['status'] = 'ready'
            (d / 'readiness.json').write_text(json.dumps({'records': records}))
            self.assertEqual(score(d)['captureReadiness']['passed'], 1)

    def test_bound_capture_rejects_stale_pixels_readiness_and_phase(self):
        def digest(obj):
            return hashlib.sha256(json.dumps(
                obj, sort_keys=True, separators=(',', ':'), ensure_ascii=False,
            ).encode()).hexdigest()

        for mutation in ('pixels', 'readiness', 'phase', 'missing-receipt'):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as tmp:
                d = Path(tmp)
                a = np.full((53, 67, 3), 236, dtype=np.uint8)
                a[10:20, 10:20] = 30
                for side in ('r', 'f'):
                    _write_png(d / f'demo-a-{side}.png', a)
                meta = _base_capture(['demo-a'], extraWarmupMs=0,
                                     strictReadiness=True, readyTimeoutMs=5000,
                                     readinessDriverSha256='5' * 64,
                                     readinessPolicy={'react': 'test', 'flutter': 'test'})
                binding = {key: meta[key] for key in BINDING_FIELDS}
                binding['schema'] = 'gallery-readiness-capture-binding/1'
                binding['artifacts'] = {
                    f'demo-a-{side}.png': hashlib.sha256(
                        (d / f'demo-a-{side}.png').read_bytes()).hexdigest()
                    for side in ('r', 'f')
                }
                binding['artifactsSha256'] = digest(binding['artifacts'])
                binding['bindingSha256'] = digest(binding)
                readiness = {'captureBinding': binding, 'records': {
                    'demo-a:r': {'status': 'ready', 'webgl2': True},
                    'demo-a:f': {'canvasReady': True, 'webgl2': True},
                }}
                raw = json.dumps(readiness).encode()
                (d / 'readiness.json').write_bytes(raw)
                meta['readinessSha256'] = hashlib.sha256(raw).hexdigest()
                meta['captureBinding'] = {key: binding[key] for key in (
                    'schema', 'artifactsSha256', 'bindingSha256')}
                (d / 'capture.json').write_text(json.dumps(meta))
                self.assertEqual(score(d)['captureBindingStatus'], 'verified')
                if mutation == 'pixels':
                    # PNG decoding ignores trailing bytes: a zero visual error
                    # must not conceal a changed artifact after sealing.
                    with (d / 'demo-a-f.png').open('ab') as image:
                        image.write(b'changed-after-capture')
                elif mutation == 'readiness':
                    (d / 'readiness.json').write_bytes(raw + b' ')
                else:
                    if mutation == 'phase':
                        meta['warmupMs'] += 16
                    else:
                        del meta['captureBinding']
                    (d / 'capture.json').write_text(json.dumps(meta))
                with self.assertRaises(ValueError):
                    score(d)

    def test_score_strict_checks_and_provenance(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        a[10:20, 10:20] = 30

        # Valid capture retains provenance and all original keys.
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'])))
            _write_png(d / 'demo-a-r.png', a)
            _write_png(d / 'demo-a-f.png', a)
            report = score(d)
            for key in (
                'pin', 'theme', 'dpr', 'viewport', 'warmupMs', 'clockStepMs',
                'flutterMainSha256', 'sourceIndexSha256', 'densePhaseOnsetMs',
                'driverSha256', 'motionDriverSha256', 'locale', 'timezoneId',
                'flutterBuildSummary', 'scoring', 'pairs',
            ):
                self.assertIn(key, report)
            self.assertEqual(report['flutterBuildSummary']['fileCount'], 1)
            row = report['pairs'][0]
            self.assertEqual(row['demo'], 'demo-a')
            self.assertEqual(row['stageMAE'], 0.0)
            self.assertEqual(row['overlap'], 1.0)
            self.assertIn('ssimNote', report['scoring'])

        # Missing PNG fails strictly.
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'])))
            _write_png(d / 'demo-a-r.png', a)
            with self.assertRaises(FileNotFoundError):
                score(d)

        # Wrong PNG dimensions fail strictly.
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'])))
            _write_png(d / 'demo-a-r.png', a)
            _write_png(d / 'demo-a-f.png', a[:50, :60])
            with self.assertRaises(ValueError):
                score(d)

        # Invalid pin fails strictly.
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'], pin='not-a-sha')))
            _write_png(d / 'demo-a-r.png', a)
            _write_png(d / 'demo-a-f.png', a)
            with self.assertRaises(ValueError):
                score(d)

        # Non-opaque RGBA fails strictly.
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            rgba = np.full((53, 67, 4), 255, dtype=np.uint8)
            rgba[:, :, :3] = a
            rgba[0, 0, 3] = 200
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'])))
            _write_png(d / 'demo-a-r.png', a)
            _write_png(d / 'demo-a-f.png', rgba, mode='RGBA')
            with self.assertRaises(ValueError):
                score(d)

        # Blank renderer fails strictly in score().
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            blank = np.full((53, 67, 3), 236, dtype=np.uint8)
            (d / 'capture.json').write_text(json.dumps(_base_capture(['demo-a'])))
            _write_png(d / 'demo-a-r.png', a)
            _write_png(d / 'demo-a-f.png', blank)
            with self.assertRaises(ValueError):
                score(d)
