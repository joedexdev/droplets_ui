"""Small offline checks; test inputs are never evidence of a native run."""
import unittest
from pathlib import Path
from compare_composite_preflight import (
    measure, regions, wrap_source, classify, proxy_matches,
    reference_image, read_json, rgb_metric,
)
from compare_fixture_phases import measure as original_measure


class CompositePreflightTest(unittest.TestCase):
    def test_wrap_at_2x(self):
        size = (8, 2)
        data = bytes(range(64))
        self.assertEqual(wrap_source(data, size, 1, 2),
                         data[8:32]+data[:8]+data[40:64]+data[32:40])
        self.assertEqual(wrap_source(data, size, 4, 2), data)

    def test_freshness_noise_guard_and_atlas(self):
        self.assertEqual(classify(0, .2, .2, 0), 'indeterminate')
        self.assertEqual(classify(9, 0, 9, 0), 'closerCurrent')
        self.assertEqual(classify(0, 9, 9, 0), 'closerOld')
        self.assertEqual(classify(9, 0, 9, 2), 'indeterminate')
        p = dict(available=True, oldMae=30, currentMae=1,
                 classification='closerCurrent', publicationTaggedShift=34,
                 generation=2, atlasPixelRatio=1, atlasWidth=320, atlasHeight=224)
        self.assertTrue(proxy_matches(p, 34))
        self.assertFalse(proxy_matches(p, 0))
        self.assertFalse(proxy_matches(dict(p, classification='closerOld'), 34))
        self.assertFalse(proxy_matches({}, 34))

    def test_original_metrics_and_stock_control(self):
        root = Path(__file__).resolve().parents[3]/'reference/captures'
        manifest = read_json(root/'manifest.json')
        cap = next(c for c in manifest['captures'] if c['id']=='edge-isolated-1x')
        size = cap['width'], cap['height']
        v = cap['layers'][0]['values']
        source, expected, layer = (reference_image(root,cap[k],size)
                                   for k in ('source','composite','layer'))
        masks = regions(size,v,1)
        # Existing real reference pixels are the oracle; no generated layer.
        exact = measure(source, expected, expected, size, masks)
        original = original_measure(source, expected, expected, layer, layer,
                                    size, v, 1)
        for key in ('interior','fullFrame','interiorSsim','ssimWindowChannels',
                    'outsideVsSource','upstreamOutsideVsSource',
                    'changedInteriorChannels'):
            self.assertEqual(exact[key], original[key], key)
        self.assertTrue(exact['passedCompositeMetrics'])
        self.assertIsNone(exact['silhouetteIou'])
        self.assertIsNone(exact['layerAlphaMae'])
        stock = measure(source, expected, source, size, masks)
        self.assertFalse(stock['passedCompositeMetrics'])
        self.assertEqual(stock['changedInteriorChannels'], 0)
        changed = bytearray(expected)
        outside = masks[2][0]*4
        changed[outside] = (source[outside]+128)%256
        self.assertEqual(rgb_metric(source,changed,masks[2])['max'],128)
        self.assertFalse(measure(source,expected,changed,size,masks)['passedCompositeMetrics'])


if __name__ == '__main__':
    unittest.main()
