"""Score a complete static compare_gallery capture. Requires Pillow and NumPy."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

import numpy as np
from PIL import Image

DEFAULT_THRESHOLD = 14
DEFAULT_BBOX_PAD = 16
DEFAULT_THRESHOLDS = (2, 7, 14)
DEFAULT_HIGH_ERROR_LEVEL = 40.0
DEFAULT_LOW_OVERLAP_THRESHOLD = 0.30
DEFAULT_TILE_LOGICAL_PX = 40

REQUIRED_CAPTURE_KEYS = (
    'pin',
    'demos',
    'theme',
    'viewport',
    'dpr',
    'hover',
    'warmupMs',
    'clockStepMs',
    'traceIntervalMs',
    'flutterMainSha256',
    'sourceIndexSha256',
)

OPTIONAL_PROVENANCE_KEYS = (
    'densePhaseOnsetMs',
    'traceEndMs',
    'locale',
    'timezoneId',
    'driverSha256',
    'motionDriverSha256',
    'capturedAt',
    'timing',
    'browser',
    'renderer',
)

BACKGROUNDS = {
    'light': [236, 236, 238],
    'dark': [18, 19, 21],
}


def _padded_bbox(mask, pad, height, width):
    """Return half-open [x0, y0, x1, y1] bbox around mask, symmetrically padded."""
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(height, int(ys.max()) + 1 + pad)
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(width, int(xs.max()) + 1 + pad)
    return [x0, y0, x1, y1]


def _centroid(mask):
    """Return (cx, cy) mean pixel coordinates of a non-empty boolean mask."""
    ys, xs = np.nonzero(mask)
    return float(xs.mean()), float(ys.mean())


def _threshold_stats(ref_diff, flt_diff, delta, threshold, bbox_pad, height, width):
    """Compute mask area, overlap, MAE, and padded union bbox stats for one threshold."""
    ref_mask = ref_diff > threshold
    flt_mask = flt_diff > threshold
    union = ref_mask | flt_mask
    intersection = ref_mask & flt_mask
    ref_pixels = int(ref_mask.sum())
    flutter_pixels = int(flt_mask.sum())
    union_pixels = int(union.sum())
    intersection_pixels = int(intersection.sum())
    bbox = _padded_bbox(union, bbox_pad, height, width) if union_pixels else None
    if bbox is None:
        bbox_pixels = 0
        bbox_mae = None
    else:
        x0, y0, x1, y1 = bbox
        bbox_pixels = (x1 - x0) * (y1 - y0)
        bbox_mae = round(float(delta[y0:y1, x0:x1].mean()), 3)
    return dict(
        refPixels=ref_pixels,
        flutterPixels=flutter_pixels,
        unionPixels=union_pixels,
        intersectionPixels=intersection_pixels,
        overlap=round(float(intersection_pixels / union_pixels), 4) if union_pixels else None,
        subjectMAE=round(float(delta[union].mean()), 3) if union_pixels else None,
        overlapMAE=round(float(delta[intersection].mean()), 3) if intersection_pixels else None,
        bbox=bbox,
        bboxPixels=bbox_pixels,
        bboxMAE=bbox_mae,
    )


def measure(
    reference,
    flutter,
    background,
    tile,
    *,
    threshold=DEFAULT_THRESHOLD,
    bbox_pad=DEFAULT_BBOX_PAD,
    thresholds=DEFAULT_THRESHOLDS,
    high_error_level=DEFAULT_HIGH_ERROR_LEVEL,
    low_overlap_threshold=DEFAULT_LOW_OVERLAP_THRESHOLD,
):
    """Measure paired RGB images using both silhouettes and a padded union bbox.

    Does not perform image registration or compute SSIM (no local windowing).
    """
    ref = np.asarray(reference, dtype=np.int16)
    flt = np.asarray(flutter, dtype=np.int16)
    bg = np.asarray(background, dtype=np.int16)
    if ref.shape != flt.shape:
        raise ValueError(f'shape mismatch: reference {ref.shape} vs flutter {flt.shape}')
    if ref.ndim != 3 or ref.shape[2] != 3:
        raise ValueError(f'expected HxWx3 RGB arrays, got shape {ref.shape}')
    h, w, _ = ref.shape
    if h == 0 or w == 0:
        raise ValueError('empty image dimensions')
    if bg.shape != (3,):
        raise ValueError(f'expected 3-element background RGB, got shape {bg.shape}')
    if tile <= 0:
        raise ValueError(f'tile must be positive, got {tile}')
    if threshold < 0:
        raise ValueError(f'threshold must be non-negative, got {threshold}')
    if bbox_pad < 0:
        raise ValueError(f'bbox_pad must be non-negative, got {bbox_pad}')
    if high_error_level < 0:
        raise ValueError(f'high_error_level must be non-negative, got {high_error_level}')
    if not (0.0 <= low_overlap_threshold <= 1.0):
        raise ValueError(f'low_overlap_threshold must be in [0, 1], got {low_overlap_threshold}')
    if any(t < 0 for t in thresholds):
        raise ValueError(f'all thresholds must be non-negative, got {thresholds}')

    diff = ref - flt
    delta = np.abs(diff).mean(axis=2)
    sq_err = (diff.astype(np.float64) ** 2).mean(axis=2)
    over_high = delta > high_error_level

    ref_diff = np.abs(ref - bg).max(axis=2)
    flt_diff = np.abs(flt - bg).max(axis=2)
    masks = [ref_diff > threshold, flt_diff > threshold]
    if not all(mask.any() for mask in masks):
        raise ValueError('empty stage in at least one renderer')

    union = masks[0] | masks[1]
    intersection = masks[0] & masks[1]
    ref_pixels = int(masks[0].sum())
    flutter_pixels = int(masks[1].sum())
    union_pixels = int(union.sum())
    intersection_pixels = int(intersection.sum())
    overlap_raw = float(intersection_pixels / union_pixels)
    overlap = round(overlap_raw, 4)

    bbox = _padded_bbox(union, bbox_pad, h, w)
    x0, y0, x1, y1 = bbox
    bbox_delta = delta[y0:y1, x0:x1]
    bbox_sq = sq_err[y0:y1, x0:x1]
    bbox_over = over_high[y0:y1, x0:x1]
    bbox_pixels = (x1 - x0) * (y1 - y0)

    # Unregistered foreground mask centroid offset (flutter - reference).
    # This is NOT image registration and no images are shifted before scoring.
    ref_cx, ref_cy = _centroid(masks[0])
    flt_cx, flt_cy = _centroid(masks[1])

    # Include partial tiles at the right and bottom at their actual size.
    def sums(values):
        columns = np.add.reduceat(values, np.arange(0, w, tile), axis=1)
        return np.add.reduceat(columns, np.arange(0, h, tile), axis=0)

    tiles = sums(delta) / sums(np.ones_like(delta))
    y, x = np.unravel_index(tiles.argmax(), tiles.shape)

    low_overlap = overlap_raw < low_overlap_threshold
    warnings = ['low_overlap'] if low_overlap else []

    by_threshold = {}
    for t in sorted(set(int(v) for v in thresholds)):
        by_threshold[str(t)] = _threshold_stats(
            ref_diff, flt_diff, delta, t, bbox_pad, h, w
        )

    return dict(
        stageMAE=round(float(delta.mean()), 3),
        subjectMAE=round(float(delta[union].mean()), 3),
        overlap=overlap,
        peakMAE=round(float(tiles.max()), 3),
        peakOrigin=[int(x * tile), int(y * tile)],
        refPixels=ref_pixels,
        flutterPixels=flutter_pixels,
        unionPixels=union_pixels,
        intersectionPixels=intersection_pixels,
        overlapMAE=round(float(delta[intersection].mean()), 3) if intersection_pixels else None,
        bbox=bbox,
        bboxPad=int(bbox_pad),
        bboxPixels=int(bbox_pixels),
        bboxMAE=round(float(bbox_delta.mean()), 3),
        bboxRMSE=round(float(np.sqrt(bbox_sq.mean())), 3),
        stageRMSE=round(float(np.sqrt(sq_err.mean())), 3),
        subjectRMSE=round(float(np.sqrt(sq_err[union].mean())), 3),
        stageErrorOver40Fraction=round(float(over_high.mean()), 6),
        subjectErrorOver40Fraction=round(float(over_high[union].mean()), 4),
        bboxErrorOver40Fraction=round(float(bbox_over.mean()), 4),
        centroidDx=round(flt_cx - ref_cx, 3),
        centroidDy=round(flt_cy - ref_cy, 3),
        lowOverlap=bool(low_overlap),
        warnings=warnings,
        byThreshold=by_threshold,
    )


def _load_rgb(path, expected_size, label):
    """Load an RGB or fully opaque RGBA PNG and verify exact dimensions."""
    if not path.is_file():
        raise FileNotFoundError(f'missing capture image: {path}')
    with Image.open(path) as im:
        if im.mode not in ('RGB', 'RGBA'):
            raise ValueError(f'{label} unsupported mode {im.mode}; expected RGB or RGBA')
        if im.size != expected_size:
            raise ValueError(f'{label} expected {expected_size}, got {im.size}')
        arr = np.array(im)
    if arr.ndim == 3 and arr.shape[2] == 4:
        if int(arr[:, :, 3].min()) < 255:
            raise ValueError(f'{label} contains non-opaque alpha')
        arr = arr[:, :, :3]
    return arr


def _summarize_flutter_build(meta):
    build = meta.get('flutterBuild')
    if not isinstance(build, dict):
        return None
    files = build.get('files')
    return dict(
        pin=build.get('pin'),
        mainSha256=build.get('mainSha256'),
        fileCount=len(files) if isinstance(files, dict) else None,
    )



BINDING_FIELDS = (
    'pin', 'theme', 'viewport', 'dpr', 'hover', 'warmupMs', 'extraWarmupMs',
    'clockStepMs', 'traceIntervalMs', 'strictReadiness', 'readyTimeoutMs',
    'sourceIndexSha256', 'flutterMainSha256', 'driverSha256',
    'readinessDriverSha256', 'motionDriverSha256', 'readinessPolicy',
)


def _canonical_sha(value):
    return hashlib.sha256(json.dumps(
        value, sort_keys=True, separators=(',', ':'), ensure_ascii=False,
    ).encode('utf-8')).hexdigest()


def _capture_readiness(directory, meta):
    path = directory / 'readiness.json'
    data = path.read_bytes() if path.is_file() else None
    evidence = json.loads(data) if data is not None else {}
    if not isinstance(evidence, dict) or not isinstance(evidence.get('records', {}), dict):
        raise ValueError('invalid readiness records')
    bound = ('captureBinding' in meta or 'readinessSha256' in meta or
             'captureBinding' in evidence)
    if not bound:
        return evidence.get('records', {}), 'legacy-unbound' if data else 'absent'
    binding = evidence.get('captureBinding')
    receipt = meta.get('captureBinding')
    if (data is None or not isinstance(binding, dict) or
            not isinstance(receipt, dict) or
            binding.get('schema') != 'gallery-readiness-capture-binding/1' or
            hashlib.sha256(data).hexdigest() != meta.get('readinessSha256')):
        raise ValueError('capture readiness binding is missing or stale')
    unsigned = {k: v for k, v in binding.items() if k != 'bindingSha256'}
    if _canonical_sha(unsigned) != binding.get('bindingSha256'):
        raise ValueError('capture readiness binding digest mismatch')
    for key in ('schema', 'artifactsSha256', 'bindingSha256'):
        if receipt.get(key) != binding.get(key):
            raise ValueError('capture readiness receipt mismatch: ' + key)
    for key in BINDING_FIELDS:
        if key not in binding or key not in meta or binding[key] != meta[key]:
            raise ValueError('capture readiness provenance mismatch: ' + key)
    artifacts = binding.get('artifacts')
    if not isinstance(artifacts, dict) or _canonical_sha(artifacts) != binding.get('artifactsSha256'):
        raise ValueError('capture artifact inventory mismatch')
    expected = {f'{name}-{side}.png' for name in meta['demos'] for side in ('r', 'f')}
    if not expected.issubset(artifacts):
        raise ValueError('capture artifact inventory is incomplete')
    for name, digest in artifacts.items():
        if not isinstance(name, str) or Path(name).name != name or not name.endswith('.png'):
            raise ValueError('invalid capture artifact name')
        image = directory / name
        if not image.is_file() or hashlib.sha256(image.read_bytes()).hexdigest() != digest:
            raise ValueError('capture artifact bytes differ: ' + name)
    return evidence.get('records', {}), 'verified'

def score(
    directory,
    *,
    threshold=DEFAULT_THRESHOLD,
    bbox_pad=DEFAULT_BBOX_PAD,
    thresholds=DEFAULT_THRESHOLDS,
    high_error_level=DEFAULT_HIGH_ERROR_LEVEL,
    low_overlap_threshold=DEFAULT_LOW_OVERLAP_THRESHOLD,
):
    directory = Path(directory)
    capture_path = directory / 'capture.json'
    if not capture_path.is_file():
        raise FileNotFoundError(f'missing capture metadata: {capture_path}')
    meta = json.loads(capture_path.read_text())
    missing = [k for k in REQUIRED_CAPTURE_KEYS if k not in meta]
    if missing:
        raise ValueError(f'capture.json missing required keys: {", ".join(missing)}')
    if meta['traceIntervalMs'] or meta['hover']:
        raise ValueError('expected a static capture')
    pin = meta['pin']
    if not isinstance(pin, str) or not re.fullmatch('[0-9a-f]{40}', pin):
        raise ValueError('invalid reference revision')
    demos = meta['demos']
    if not isinstance(demos, list) or not demos or len(set(demos)) != len(demos):
        raise ValueError('empty or duplicate demo list')
    if any(not isinstance(name, str) or not name or Path(name).name != name for name in demos):
        raise ValueError('invalid demo name in demo list')
    theme = meta['theme']
    if theme not in BACKGROUNDS:
        raise ValueError(f'invalid theme: {theme!r}')
    dpr = meta['dpr']
    if not isinstance(dpr, (int, float)) or isinstance(dpr, bool) or not math.isfinite(dpr) or dpr <= 0:
        raise ValueError(f'invalid dpr: {dpr!r}')
    viewport = meta['viewport']
    if (
        not isinstance(viewport, dict)
        or any(
            not isinstance(viewport.get(k), (int, float))
            or isinstance(viewport.get(k), bool)
            or viewport.get(k) <= 0
            for k in ('width', 'height')
        )
    ):
        raise ValueError(f'invalid viewport: {viewport!r}')

    background = BACKGROUNDS[theme]
    size = tuple(round(viewport[k] * dpr) for k in ('width', 'height'))
    tile_px = max(1, round(DEFAULT_TILE_LOGICAL_PX * dpr))
    bbox_pad_px = round(bbox_pad * dpr)
    readiness_records, binding_status = _capture_readiness(directory, meta)
    results = []
    for name in demos:
        pair = [
            _load_rgb(directory / f'{name}-{side}.png', size, f'{name}-{side}')
            for side in ('r', 'f')
        ]
        try:
            results.append(
                dict(
                    demo=name,
                    **measure(
                        *pair,
                        background,
                        tile_px,
                        threshold=threshold,
                        bbox_pad=bbox_pad_px,
                        thresholds=thresholds,
                        high_error_level=high_error_level,
                        low_overlap_threshold=low_overlap_threshold,
                    ),
                )
            )
        except ValueError as exc:
            raise ValueError(f'{name}: {exc}') from exc

    for row in results:
        source = readiness_records.get(row['demo'] + ':r', {})
        flutter = readiness_records.get(row['demo'] + ':f', {})
        # Retain pixel diagnostics even for fallback renders, but never present
        # them as accepted reference captures. Missing evidence stays unknown.
        failed = (source.get('fallback') is True or
                  source.get('status') == 'fallback' or
                  source.get('webgl2') is False or
                  flutter.get('canvasReady') is False or
                  flutter.get('webgl2') is False)
        ready = (source.get('status') in ('ready', 'no-glass-host') and
                 source.get('webgl2') is True and
                 flutter.get('canvasReady') is True and
                 flutter.get('webgl2') is True)
        row['captureReadiness'] = 'failed' if failed else 'passed' if ready else 'unknown'
        if failed:
            row['warnings'].append('capture_readiness_failed')

    report = {
        k: meta[k]
        for k in (
            'pin',
            'theme',
            'dpr',
            'viewport',
            'warmupMs',
            'clockStepMs',
            'flutterMainSha256',
            'sourceIndexSha256',
        )
    }
    for key in OPTIONAL_PROVENANCE_KEYS:
        if key in meta:
            report[key] = meta[key]
    build_summary = _summarize_flutter_build(meta)
    if build_summary is not None:
        report['flutterBuildSummary'] = build_summary
    report['scoring'] = dict(
        primaryThreshold=int(threshold),
        thresholds=[int(t) for t in sorted(set(thresholds))],
        bboxPadLogicalPx=int(bbox_pad),
        bboxPadPx=int(bbox_pad_px),
        tileLogicalPx=DEFAULT_TILE_LOGICAL_PX,
        tilePx=int(tile_px),
        highErrorLevel=float(high_error_level),
        lowOverlapThreshold=float(low_overlap_threshold),
        centroidNote=(
            'Unregistered foreground mask centroid offset (flutter - reference); '
            'not image registration.'
        ),
        rmseNote='RGB channel RMSE sqrt(mean((r_c - f_c)^2)) over 0..255.',
        errorOver40Note='Fraction of pixels where mean RGB abs delta > highErrorLevel.',
        ssimNote='Not implemented (omitted rather than reporting unwindowed similarity).',
    )
    report['captureBindingStatus'] = binding_status
    report['captureReadiness'] = {
        state: sum(row['captureReadiness'] == state for row in results)
        for state in ('passed', 'failed', 'unknown')
    }
    report['captureReadinessNote'] = (
        'Fallback scores are diagnostics only. Readiness does not establish '
        'pixel parity or per-widget Flutter shader activation.'
    )
    report['pairs'] = sorted(results, key=lambda r: -r['subjectMAE'])
    return report


def _parse_thresholds(raw):
    try:
        values = tuple(int(part.strip()) for part in raw.split(',') if part.strip())
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f'invalid threshold list: {raw!r}') from exc
    if not values or any(v < 0 for v in values):
        raise argparse.ArgumentTypeError(f'thresholds must be non-negative integers: {raw!r}')
    return values


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--threshold', type=int, default=DEFAULT_THRESHOLD)
    parser.add_argument('--bbox-pad', type=int, default=DEFAULT_BBOX_PAD)
    parser.add_argument('--thresholds', type=_parse_thresholds, default=DEFAULT_THRESHOLDS)
    parser.add_argument('--low-overlap', type=float, default=DEFAULT_LOW_OVERLAP_THRESHOLD)
    parser.add_argument('--output', type=Path, default=None)
    args = parser.parse_args()
    report = score(
        args.directory,
        threshold=args.threshold,
        bbox_pad=args.bbox_pad,
        thresholds=args.thresholds,
        low_overlap_threshold=args.low_overlap,
    )
    output_path = args.output if args.output is not None else args.directory / 'scores.json'
    output_path.write_text(json.dumps(report, indent=2) + '\n')
    print('Subject MAE | Overlap MAE | BBox MAE | RMSE | >40% | Peak MAE | Flags | Demo')
    for row in report['pairs']:
        ov_mae = f"{row['overlapMAE']:11.3f}" if row['overlapMAE'] is not None else '        n/a'
        flags = ','.join(row['warnings']) or '-'
        print(
            f"{row['subjectMAE']:11.3f} | {ov_mae} | {row['bboxMAE']:8.3f} | "
            f"{row['stageRMSE']:4.2f} | {row['stageErrorOver40Fraction'] * 100:4.2f}% | "
            f"{row['peakMAE']:8.3f} | {flags} | {row['demo']}"
        )
