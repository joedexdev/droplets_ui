"""Score a complete static compare_gallery capture. Requires Pillow and NumPy."""
import argparse
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image


def measure(reference, flutter, background, tile):
    """Use both silhouettes so a missing or extra control counts as error."""
    delta = np.abs(reference.astype(np.int16) - flutter).mean(axis=2)
    masks = [np.abs(rgb - np.array(background)).max(axis=2) > 14
             for rgb in (reference, flutter)]
    if not all(mask.any() for mask in masks):
        raise ValueError('empty stage in at least one renderer')
    union = masks[0] | masks[1]
    h, w = delta.shape
    # Include partial tiles at the right and bottom at their actual size.
    def sums(values):
        columns = np.add.reduceat(values, np.arange(0, w, tile), axis=1)
        return np.add.reduceat(columns, np.arange(0, h, tile), axis=0)
    tiles = sums(delta) / sums(np.ones_like(delta))
    y, x = np.unravel_index(tiles.argmax(), tiles.shape)
    return dict(stageMAE=round(float(delta.mean()), 3),
                subjectMAE=round(float(delta[union].mean()), 3),
                overlap=round(float((masks[0] & masks[1]).sum() / union.sum()), 4),
                peakMAE=round(float(tiles.max()), 3),
                peakOrigin=[int(x * tile), int(y * tile)])


def score(directory):
    meta = json.loads((directory / 'capture.json').read_text())
    if meta['traceIntervalMs'] or meta['hover']:
        raise ValueError('expected a static capture')
    if not re.fullmatch('[0-9a-f]{40}', meta['pin']):
        raise ValueError('invalid reference revision')
    demos = meta['demos']
    if not demos or len(set(demos)) != len(demos):
        raise ValueError('empty or duplicate demo list')
    background = {'light': [236, 236, 238], 'dark': [18, 19, 21]}[meta['theme']]
    size = tuple(round(meta['viewport'][k] * meta['dpr']) for k in ('width', 'height'))
    results = []
    for name in demos:
        pair = []
        for side in ('r', 'f'):
            with Image.open(directory / f'{name}-{side}.png') as im:
                if im.size != size:
                    raise ValueError(f'{name}-{side} expected {size}, got {im.size}')
                pair.append(np.array(im.convert('RGB')))
        try:
            results.append(dict(demo=name, **measure(*pair, background, round(40 * meta['dpr']))))
        except ValueError as exc:
            raise ValueError(f'{name}: {exc}') from exc
    report = {k: meta[k] for k in ('pin', 'theme', 'dpr', 'viewport', 'warmupMs',
                                    'clockStepMs', 'flutterMainSha256', 'sourceIndexSha256')}
    report['pairs'] = sorted(results, key=lambda r: -r['subjectMAE'])
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    path = parser.parse_args().directory
    report = score(path)
    (path / 'scores.json').write_text(json.dumps(report, indent=2) + '\n')
    print('Subject MAE | Peak MAE | Demo')
    for row in report['pairs']:
        print(f"{row['subjectMAE']:11.3f} | {row['peakMAE']:8.3f} | {row['demo']}")
