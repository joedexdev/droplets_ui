"""Read-only raster audit of retained optical-motion PNGs (Pillow required)."""
import argparse
import json
import math
from pathlib import Path

from PIL import Image


def audit(path, dpr, phase, samples):
    left, top, right, bottom = [a + (b - a) * phase for a, b in zip(
        (51, 64, 239, 160), (58, 58, 268, 166))]
    cx, cy = (left + right) / 2, (top + bottom) / 2
    hw, hh = (right - left) / 2, (bottom - top) / 2
    radius = 47.5 + 6 * phase

    def sdf(x, y):
        qx = abs(x - cx) - hw + radius
        qy = abs(y - cy) - hh + radius
        return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - radius

    image = Image.open(path).convert('RGBA')
    assert image.size == (320 * dpr, 224 * dpr), image.size
    alpha = image.getchannel('A').load()
    moments = {k: [0., 0., 0.] for k in ('actual127', 'actual128', 'actual129',
                                            'pointMask', 'areaCoverage', 'alpha')}

    def add(key, weight, x, y):
        m = moments[key]
        m[0] += weight
        m[1] += weight * (x - cx)
        m[2] += weight * (y - cy)

    absolute_coverage_error = 0.
    edge_count = 0
    # A signed distance is 1-Lipschitz, so only cells within half a pixel
    # diagonal of the ideal boundary need numerical area integration.
    half_diagonal = math.sqrt(.5) / dpr
    for j in range(image.height):
        y = (j + .5) / dpr
        for i in range(image.width):
            x = (i + .5) / dpr
            a = alpha[i, j]
            distance = sdf(x, y)
            if distance < -half_diagonal:
                coverage = 1.
            elif distance > half_diagonal:
                coverage = 0.
            else:
                coverage = sum(sdf((i + (u + .5) / samples) / dpr,
                                   (j + (v + .5) / samples) / dpr) <= 0
                               for u in range(samples) for v in range(samples)) / samples**2
                edge_count += 1
            for threshold in (127, 128, 129):
                if a >= threshold:
                    add(f'actual{threshold}', 1., x, y)
            if distance <= 0:
                add('pointMask', 1., x, y)
            if a:
                add('alpha', a / 255., x, y)
            if coverage:
                add('areaCoverage', coverage, x, y)
            absolute_coverage_error += abs(a / 255. - coverage)

    def describe(m):
        mass, mx, my = m
        return {'areaPixels': mass, 'dx': mx / mass, 'dy': my / mass,
                'errorLogical': math.hypot(mx, my) / mass}

    # Midline near each horizontal edge, enough to expose half-pixel ties.
    i = int(cx * dpr)
    edge_rows = {label: [(j, alpha[i, j]) for j in range(int(edge * dpr) - 2,
                                                        int(edge * dpr) + 3)]
                 for label, edge in [('top', top), ('bottom', bottom)]}
    edge_errors = []
    for edge in (top, bottom):
        for fraction in (.375, .5, .625):
            i = int((left + fraction * (right - left)) * dpr)
            assert left + radius <= i / dpr <= (i + 1) / dpr <= right - radius
            for j in range(int(edge * dpr) - 1, int(edge * dpr) + 2):
                height = min(bottom, (j + 1) / dpr) - max(top, j / dpr)
                expected = 255 * min(1., max(0., height * dpr))
                edge_errors.append(abs(alpha[i, j] - expected))
    return {'dpr': dpr, 'phase': phase, 'moments': {k: describe(m) for k, m in moments.items()},
            'coverageL1Pixels': absolute_coverage_error, 'integratedEdgeCells': edge_count,
            'midlineAlpha': edge_rows, 'straightEdgeAlphaMaxError': max(edge_errors)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--samples', type=int, default=16)
    args = parser.parse_args()
    if not 1 <= args.samples <= 64:
        parser.error('samples must be in [1, 64]')
    rows = [audit(args.directory / f'trajectory-{dpr}x-{step}.png', dpr, phase, args.samples)
            for dpr in (1, 2) for step, phase in enumerate((0, .25, .5, .75, 1))]
    print(json.dumps(rows, indent=2))


if __name__ == '__main__':
    main()
