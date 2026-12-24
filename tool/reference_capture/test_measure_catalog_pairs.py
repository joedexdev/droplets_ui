import unittest
import tempfile
from pathlib import Path
from PIL import Image
from measure_catalog_pairs import color_diagnostic, measure
from compare_catalog_evidence import compare
from test_compare_catalog_evidence import synthetic_motion, KEY, MAPPING


class ColorDiagnostics(unittest.TestCase):
    def test_opaque_rgb_unchanged(self):
        a = Image.new('RGB', (2, 1), (0, 0, 0))
        b = Image.new('RGBA', (2, 1), (9, 0, 0, 255))
        report = color_diagnostic(a, b, 'viewport')
        self.assertEqual(set(report), {'viewportRgbDiagnostic'})
        self.assertEqual(report['viewportRgbDiagnostic']['mae'], 3)
        self.assertEqual(report['viewportRgbDiagnostic']['pixelsOver8'], 2)

    def test_alpha_is_not_flattened(self):
        a = Image.new('RGBA', (2, 1))
        b = Image.new('RGBA', (2, 1))
        a.putdata([(255, 0, 0, 0), (255, 0, 0, 128)])
        b.putdata([(0, 255, 0, 0), (255, 0, 0, 255)])
        r = color_diagnostic(a, b, 'viewport')
        self.assertNotIn('viewportRgbDiagnostic', r)
        self.assertEqual(r['viewportAlphaDiagnostic']['changedPixels'], 1)
        self.assertEqual(r['viewportAlphaDiagnostic']['referenceNonopaquePixels'], 2)
        self.assertEqual(r['viewportAlphaDiagnostic']['flutterNonopaquePixels'], 1)
        self.assertEqual(r['viewportAlphaDiagnostic']['max'], 127)
        self.assertEqual(r['viewportPremultipliedRgbDiagnostic']['changedPixels'], 1)
        self.assertEqual(r['viewportPremultipliedRgbDiagnostic']['max'], 127)

    def test_synthetic_motion_stage_alpha_and_candidate_revalidation(self):
        with tempfile.TemporaryDirectory() as td:
            reference, flutter = synthetic_motion(Path(td))
            row = dict(mode='canonical', **compare(KEY,reference,flutter,MAPPING))
            measured = measure(row)['motionPhases']['measured']
            self.assertEqual(len(measured),1)
            self.assertEqual(measured[0]['motionStageAlphaDiagnostic']['max'],127)
            self.assertEqual(measured[0]['motionStageAlphaDiagnostic']['changedPixels'],300*200)
            self.assertNotIn('motionStageRgbDiagnostic',measured[0])
            self.assertIsNone(measured[0]['normativePass'])
            row['motionPhases']['matches'][0]['referenceBracket']['frameTime'] = 0
            with self.assertRaisesRegex(ValueError,'custody or eligibility'):
                measure(row)

    def test_synthetic_fractional_stage_interior_preserves_alpha_and_excludes_edges(self):
        with tempfile.TemporaryDirectory() as td:
            reference, flutter = synthetic_motion(Path(td),
                idle_grid={'reference':(20.5,100.25),'flutter':(25.5,110.25)})
            row = dict(mode='canonical', **compare(KEY,reference,flutter,MAPPING))
            self.assertNotEqual(row['scope'],'stage-pixel-scope-candidate')
            grid = row['stageGridDiagnostic']
            self.assertTrue(grid['equalInteriorGrid'])
            self.assertEqual(grid['reference']['interiorRect'],[21,101,299,199])
            result = measure(row)
            self.assertEqual(result['stageInteriorAlphaDiagnostic']['changedPixels'],299*199)
            self.assertNotIn('stageAlphaDiagnostic',result)
            Path(reference['manifest']).write_text('{}')
            # Remove independent phase candidates to isolate the idle grid check.
            row['motionPhases']['matches']=[]
            blocked=measure(row)
            self.assertIn('stageGridMeasurementBlocked',blocked)
            self.assertNotIn('stageInteriorAlphaDiagnostic',blocked)

    def test_synthetic_different_fractional_grid_never_cropped(self):
        with tempfile.TemporaryDirectory() as td:
            reference, flutter = synthetic_motion(Path(td),
                idle_grid={'reference':(20.5,100.25),'flutter':(25.5,110)})
            row = dict(mode='canonical', **compare(KEY,reference,flutter,MAPPING))
            self.assertFalse(row['stageGridDiagnostic']['equalInteriorGrid'])
            self.assertIn('stage subpixel origins differ; no translation/resampling',
                          row['stageGridDiagnostic']['gaps'])
            self.assertNotIn('stageInteriorAlphaDiagnostic',measure(row))


if __name__ == '__main__':
    unittest.main()
