#!/usr/bin/env python3
"""Measure retained catalog PNG pairs without alignment or parity inference.

Consumes compare_catalog_evidence.py's independently verified index. Full
viewport differences are descriptive composition diagnostics. A stage crop is
permitted only for its stricter complete common-source/phase/renderer scope.
Never pair interaction frames by names or elapsed time alone.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

from PIL import Image, ImageChops
from compare_catalog_evidence import compare_motion, capture_record_custody, stage_geometry, stage_grid_pair, stage_bracket


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def checked_image(record: dict) -> Image.Image:
    path = Path(record['file'])
    if sha(path) != record['sha256']:
        raise ValueError(f'PNG custody changed: {path}')
    with Image.open(path) as image:
        if image.format != 'PNG' or list(image.size) != record['dimensions']:
            raise ValueError(f'PNG dimensions/format changed: {path}')
        if image.mode not in ('RGB', 'RGBA'):
            raise ValueError(f'Unsupported PNG color mode: {path}: {image.mode}')
        return image.copy()


def metric(a: Image.Image, b: Image.Image) -> dict:
    if a.size != b.size or a.mode != 'RGB' or b.mode != 'RGB':
        raise ValueError('Exact equal RGB extents required; no resampling')
    d = ImageChops.difference(a, b)
    hist = d.histogram()
    counts = [sum(hist[c * 256 + i] for c in range(3)) for i in range(256)]
    n = sum(counts)
    target = math.ceil(.95 * n)
    cum = 0
    p95 = 0
    for i, count in enumerate(counts):
        cum += count
        if cum >= target:
            p95 = i
            break
    maximum = max(i for i, count in enumerate(counts) if count)
    r, g, b = d.split()
    per_pixel = ImageChops.lighter(ImageChops.lighter(r, g), b).histogram()
    pixels = a.width * a.height
    return {'width': a.width, 'height': a.height, 'rgbSamples': n,
            'mae': sum(i * count for i, count in enumerate(counts)) / n,
            'p95': p95, 'max': maximum,
            'changedPixels': pixels - per_pixel[0],
            'pixelsOver8': sum(per_pixel[9:]),
            'changedPixelFraction': (pixels - per_pixel[0]) / pixels}


def crop(image: Image.Image, rect: list) -> Image.Image:
    if len(rect) != 4 or any(type(v) is not int for v in rect):
        raise ValueError('Stage crop needs independently observed integer pixel bounds')
    x, y, w, h = rect
    if min(x, y) < 0 or min(w, h) <= 0 or x+w > image.width or y+h > image.height:
        raise ValueError('Stage crop outside original viewport')
    return image.crop((x, y, x+w, y+h))


def color_diagnostic(a: Image.Image, b: Image.Image, prefix: str) -> dict:
    if a.size != b.size:
        raise ValueError('Exact equal pixel extents required; no resampling')
    a, b = a.convert('RGBA'), b.convert('RGBA')
    aa, ba = a.getchannel('A'), b.getchannel('A')
    if aa.getextrema() == ba.getextrema() == (255, 255):
        return {prefix+'RgbDiagnostic': metric(a.convert('RGB'), b.convert('RGB'))}
    # Preserve transparency rather than silently flattening on an assumed
    # background. Compare actual alpha and integer-premultiplied RGB in
    # separate scopes; hidden RGB in fully transparent pixels is immaterial.
    d = ImageChops.difference(aa, ba)
    h = d.histogram()
    n = sum(h)
    p95 = next(i for i in range(256) if sum(h[:i+1]) >= math.ceil(.95*n))
    def premultiply(image, alpha):
        return Image.merge('RGB', [ImageChops.multiply(image.getchannel(c), alpha)
                                    for c in 'RGB'])
    return {prefix+'AlphaDiagnostic': {
                'referenceNonopaquePixels': n-aa.histogram()[255],
                'flutterNonopaquePixels': n-ba.histogram()[255],
                'referenceAlphaRange': list(aa.getextrema()),
                'flutterAlphaRange': list(ba.getextrema()),
                'mae': sum(i*c for i,c in enumerate(h))/n,
                'p95': p95, 'max': max(i for i,c in enumerate(h) if c),
                'changedPixels': n-h[0], 'pixelsOver8': sum(h[9:]),
            }, prefix+'PremultipliedRgbDiagnostic': metric(premultiply(a,aa),premultiply(b,ba)),
            prefix+'TransparencyLimitation': 'Nonopaque capture; alpha and 8-bit premultiplied RGB are separate diagnostics. No assumed background, opaque RGB equivalence or optical pass.'}


def measure(row: dict) -> dict:
    output = {'key': row['key'], 'mode': row['mode'], 'scope': row['scope'],
              'gaps': row['gaps'], 'normativePass': None, 'rankingAllowed': False}
    if 'motionPhases' in row:
        phases = row['motionPhases']
        output['motionPhases'] = {'unmatched': phases['unmatched'], 'measured': []}
        if phases['matches']:
            # Never trust a candidate label alone. Recheck the exact selected
            # records, contract/source/trace bytes, bracket and uniqueness.
            verified = compare_motion(tuple(row['key']), row['reference'],
                                      row['flutter'], row['mapping'])
            if verified['matches'] != phases['matches']:
                raise ValueError('Motion candidate custody or eligibility changed')
            for match in verified['matches']:
                a = checked_image(match['reference'])
                b = checked_image(match['flutter'])
                ra, fa = match['referenceBracket'], match['flutterBracket']
                measured = {'phase': ra['phase'], 'stateKey': ra['stateKey'],
                            'referenceSha256': match['reference']['sha256'],
                            'flutterSha256': match['flutter']['sha256'],
                            'referenceBracket': ra, 'flutterBracket': fa,
                            'normativePass': None, 'rankingAllowed': False}
                measured.update(color_diagnostic(crop(a, ra['pixelRect']),
                                                 crop(b, fa['pixelRect']), 'motionStage'))
                measured['limitation'] = 'Exact retained stage pixels only; no resampling, temporal or optical parity threshold.'
                output['motionPhases']['measured'].append(measured)
    if row['scope'] == 'unpaired':
        return output
    phase = 'idle' if len(row['key']) == 4 else 'page-top'
    matches = [f for f in row['reference']['frames'] if f['phase'] == phase]
    if len(matches) != 1:
        raise ValueError('Ambiguous reference phase')
    ref, flutter = matches[0], row['flutter']['frame']
    a, b = checked_image(ref), checked_image(flutter)
    output['frames'] = {'reference': ref['sha256'], 'flutter': flutter['sha256'],
                        'referencePhase': phase}
    output.update(color_diagnostic(a,b,'viewport'))
    output['viewportLimitation'] = 'Absolute physical viewport pixels; content, scroll, stage geometry, renderer and actual state may differ. Not optical equivalence.'
    if 'stageGridDiagnostic' in row:
        key = tuple(row['key'])
        mapping = row['mapping']
        rg = stage_geometry(ref,key,mapping['reference'],mapping['normalizedReferenceSha256'])
        fg = stage_geometry(flutter,key,mapping['flutter'],mapping['flutterSha256'])
        if not rg or not fg or stage_grid_pair(rg,fg,key) != row['stageGridDiagnostic']:
            raise ValueError('Stage grid observations changed')
        grid = row['stageGridDiagnostic']
        output['stageGridDiagnostic'] = grid
        if grid['equalInteriorGrid'] and row['scope'] != 'stage-pixel-scope-candidate':
            errors = [error for error in (
                capture_record_custody(ref,row['reference'],'reference',key),
                capture_record_custody(flutter,row['flutter'],'flutter',key)) if error]
            if errors:
                output['stageGridMeasurementBlocked'] = errors
            else:
                output.update(color_diagnostic(crop(a,grid['reference']['interiorRect']),
                                               crop(b,grid['flutter']['interiorRect']), 'stageInterior'))
                output['stageInteriorLimitation'] = 'Geometry-only equal local pixel grid; partially covered edge cells excluded. Source, state and renderer equality unverified; no optical score or parity.'
    if row['scope'] == 'stage-pixel-scope-candidate':
        bounds = row['stagePixelEvidence']
        key = tuple(row['key'])
        mapping = row['mapping']
        actual = dict(reference=stage_bracket(ref,key,mapping['reference'],mapping['normalizedReferenceSha256']),
                      flutter=stage_bracket(flutter,key,mapping['flutter'],mapping['flutterSha256']))
        if actual != bounds or any(not value for value in actual.values()):
            raise ValueError('Idle stage bracket changed')
        if (actual['reference']['pixelRect'][2:] != actual['flutter']['pixelRect'][2:] or
                any(actual['reference'][k]!=actual['flutter'][k] for k in ('stateKey','sourceFrameSha256','renderer'))):
            raise ValueError('Idle stage identities differ')
        errors = [error for error in (
            capture_record_custody(ref,row['reference'],'reference',key),
            capture_record_custody(flutter,row['flutter'],'flutter',key)) if error]
        if errors:
            raise ValueError('Idle stage capture custody changed: '+ '; '.join(errors))
        output.update(color_diagnostic(crop(a, bounds['reference']['pixelRect']),
                                       crop(b, bounds['flutter']['pixelRect']), 'stage'))
        output['stageLimitation'] = 'Observed stage crops only, no resampling, no PRD threshold inference.'
    if 'observedStageSizeDeltaCss' in row:
        output['observedStageSizeDeltaCss'] = row['observedStageSizeDeltaCss']
    if 'stageGeometry' in row:
        output['stageGeometry'] = row['stageGeometry']
    return output


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--index', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    raw = args.index.read_bytes()
    index = json.loads(raw)
    if index['pin'] != '54339a38f2c8df4fd52243ece1e813cc4eeeaa86':
        raise ValueError('Unexpected upstream pin')
    rows = [measure(row) for group in ('routes', 'placements') for row in index[group]]
    result = {'pin': index['pin'], 'indexSha256': hashlib.sha256(raw).hexdigest(),
              'viewportPairs': sum('viewportRgbDiagnostic' in r or 'viewportAlphaDiagnostic' in r for r in rows),
              'nonopaqueViewportPairs': sum('viewportAlphaDiagnostic' in r for r in rows),
              'stagePairs': sum('stageRgbDiagnostic' in r or 'stageAlphaDiagnostic' in r for r in rows),
              'stageInteriorDiagnosticPairs': sum('stageInteriorRgbDiagnostic' in r or 'stageInteriorAlphaDiagnostic' in r for r in rows),
              'motionStagePairs': sum(len(r.get('motionPhases', {}).get('measured', [])) for r in rows),
              'motionUnmatched': sum(len(r.get('motionPhases', {}).get('unmatched', [])) for r in rows),
              'rankingAllowed': False, 'rows': rows}
    with args.out.open('x', encoding='utf-8') as f:
        json.dump(result, f, indent=2, allow_nan=False)
        f.write('\n')
    print(json.dumps({k: v for k, v in result.items() if k != 'rows'}, indent=2))


if __name__ == '__main__':
    main()
