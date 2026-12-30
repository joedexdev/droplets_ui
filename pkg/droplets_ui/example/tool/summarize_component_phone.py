#!/usr/bin/env python3
"""Render sanitized markdown tables from component_phone_profile.py JSON."""
import argparse
import json
from pathlib import Path

STATES = {
    'carousel-basic': ['idle', 'rebuild', 'autoplay', 'selection', 'pointer'],
    'carousel-vertical': ['idle', 'rebuild', 'autoplay', 'selection', 'pointer'],
    'tab-bar-basic': ['idle', 'rebuild', 'selection', 'pointer'],
    'tab-bar-lens': ['idle', 'rebuild', 'selection', 'pointer'],
    'tabs-vertical': ['idle', 'rebuild', 'selection', 'pointer'],
    'select-search': ['idle', 'rebuild', 'open', 'query', 'selection'],
}


def ms(us):
    return '—' if us is None else f'{us / 1000:.2f}'


def frames_text(entry):
    counts = entry.get('framesByRound') or []
    if not counts:
        return '—'
    return '/'.join(str(value) for value in counts)


def native_tables(report):
    summary = {(row['component'], row['state']): row for row in report['summary']}
    lines = [
        '| Component / state | Frames per round | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol) | PSS/RSS (KiB) | GED median |',
        '| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |',
    ]
    for component, states in STATES.items():
        for state in states:
            row = summary.get((component, state))
            if not row:
                continue
            gpu = '—'
            gpu_mhz = row.get('gpuMedianMHz', row.get('gpuMedianMHzMedian'))
            gpu_load = row.get(
                'gpuMedianLoadingPercent',
                row.get('gpuMedianLoadingPercentMedian'),
            )
            if gpu_mhz is not None or gpu_load is not None:
                gpu = f"{gpu_load if gpu_load is not None else '—'}% @ {gpu_mhz if gpu_mhz is not None else '—'} MHz"
            ui = '/'.join(ms(row.get(f'buildP{k}UsMedian')) for k in (50, 95, 99))
            raster = '/'.join(ms(row.get(f'rasterP{k}UsMedian')) for k in (50, 95, 99))
            total = '/'.join(ms(row.get(f'totalP{k}UsMedian')) for k in (50, 95, 99))
            misses = f"{row['missedBudgetTotal']} ({row['missedToleranceTotal']})"
            pss = f"{row.get('pssKiBMedian', '—')}/{row.get('rssKiBMedian', '—')}"
            lines.append(
                f"| `{component}/{state}` | {frames_text(row)} | {ui} | {raster} | {total} | {misses} | {pss} | {gpu} |"
            )
    return '\n'.join(lines)


def chrome_tables(report):
    lines = [
        '| Demo | Samples | Passive frames | Passive p50/p95/p99 (ms) | Interaction p50/p95/p99 (ms) | Interaction > tol | JS heap after (KiB) | Hosts median |',
        '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
    ]
    summary = {row['demo']: row for row in report['summary']}
    for demo, row in summary.items():
        passive = '/'.join(
            '—' if row.get(f'passiveP{k}MedianMs') is None else f"{row[f'passiveP{k}MedianMs']:.2f}"
            for k in (50, 95, 99)
        )
        interaction = '/'.join(
            '—' if row.get(f'interactionP{k}MedianMs') is None else f"{row[f'interactionP{k}MedianMs']:.2f}"
            for k in (50, 95, 99)
        )
        heap = row.get('jsHeapUsedAfterMedianKiB')
        heap_text = '—' if heap is None else f'{heap:.0f}'
        lines.append(
            f"| `{demo}` | {row['samples']} | {row['passiveFramesMedian']} | {passive} | {interaction} | "
            f"{row['interactionOverToleranceMedian']} | {heap_text} | {row['readyHostsMedian']} |"
        )
    return '\n'.join(lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('native', type=Path)
    parser.add_argument('--chrome', type=Path, default=None)
    args = parser.parse_args()
    report = json.loads(args.native.read_text())
    print(native_tables(report))
    if args.chrome:
        print()
        print(chrome_tables(json.loads(args.chrome.read_text())))


if __name__ == '__main__':
    main()
