#!/usr/bin/env python3
"""Plot consecutive data-cache-miss intervals inside the benchmark ROI."""
import csv
import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np

out = Path(sys.argv[1])
times = []
with (out/'cache_misses.csv').open() as stream:
    for row in csv.DictReader(stream):
        if row['cache'] == 'D$' and row['roi'] == '1':
            times.append(int(row['time_ns']))
if len(times) < 2:
    raise SystemExit('At least two ROI data-cache misses are required.')
intervals = np.diff(np.asarray(times, dtype=np.int64))
if np.any(intervals < 0):
    raise SystemExit('Timestamps are not in chronological order.')
values, counts = np.unique(intervals, return_counts=True)
statistics = {
    'cache': 'D$', 'region': 'ROI user mode',
    'misses': len(times), 'intervals': int(intervals.size),
    'first_miss_ns': times[0], 'last_miss_ns': times[-1],
    'mean_ns': float(np.mean(intervals)),
    'median_ns': float(np.median(intervals)),
    'std_population_ns': float(np.std(intervals)),
    'minimum_ns': int(intervals.min()), 'maximum_ns': int(intervals.max()),
    'p95_ns': float(np.percentile(intervals,95)),
    'p99_ns': float(np.percentile(intervals,99)),
    'zero_intervals': int(np.count_nonzero(intervals == 0)),
}
(out/'statistics.json').write_text(json.dumps(statistics,indent=2)+'\n')
np.savetxt(out/'intervals_ns.csv', intervals, fmt='%d',
           header='inter_miss_time_ns', comments='')
np.savetxt(out/'histogram_counts.csv', np.column_stack((values,counts)),
           fmt='%d', delimiter=',', header='inter_miss_time_ns,count', comments='')
config = json.loads((out/'configuration.json').read_text())
plt.rcParams.update({'font.size':10, 'axes.spines.top':False, 'axes.spines.right':False})
fig, ax = plt.subplots(figsize=(8,4.6), constrained_layout=True)
if intervals.max() <= 10000:
    bins = np.arange(int(intervals.min()), int(intervals.max())+2) - 0.5
else:
    bins = 'fd'
ax.hist(intervals, bins=bins, color='#2166ac', edgecolor='none')
ax.set_yscale('log')
ax.set_xscale('symlog', linthresh=2)
ax.set_xlim(left=-0.1)
ax.set_xlabel('Time between consecutive data-cache misses (ns)\n'
              'Linear scale through 2 ns; logarithmic scale above 2 ns')
ax.set_ylabel('Number of intervals (log scale)')
ax.set_title(f'MESS: {config["read_percent"]}% reads, pause={config["pause"]}; 1 GHz')
ax.grid(axis='y', alpha=0.2)
fig.savefig(out/'histogram.png', dpi=180)
fig.savefig(out/'histogram.pdf')
plt.close(fig)
print(f'Histogram: {out / "histogram.png"}; mean={statistics["mean_ns"]:.3f} ns, '
      f'p95={statistics["p95_ns"]:.3f} ns')
