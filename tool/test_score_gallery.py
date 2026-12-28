"""Checks for visual comparison metrics. Optional capture dependencies required."""
import unittest

try:
    import numpy as np
    from score_gallery import measure
except ImportError:
    np = None


@unittest.skipIf(np is None, 'Pillow and NumPy are only needed for visual captures')
class MetricTest(unittest.TestCase):
    def test_identical_subject_has_zero_error(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        a[10:20, 8:19] = 30
        result = measure(a, a, [236, 236, 236], 40)
        self.assertEqual(result['subjectMAE'], 0)
        self.assertEqual(result['overlap'], 1)

    def test_shift_counts_both_silhouettes(self):
        a = np.full((53, 67, 3), 236, dtype=np.uint8)
        b = a.copy()
        a[10:20, 8:18] = 30
        b[10:20, 18:28] = 30
        result = measure(a, b, [236, 236, 236], 40)
        self.assertEqual(result['overlap'], 0)
        self.assertEqual(result['subjectMAE'], 206)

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
