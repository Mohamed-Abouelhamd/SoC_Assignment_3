#!/usr/bin/env python3
import csv
import json
import sys
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

out=Path(sys.argv[1])
rows=[]
for folder in sorted(out.glob('r*_p*')):
    if not (folder/'statistics.json').exists(): continue
    config=json.loads((folder/'configuration.json').read_text())
    stats=json.loads((folder/'statistics.json').read_text())
    rows.append(dict(experiment=folder.name,read_percent=config['read_percent'],
                     pause=config['pause'],misses=stats['misses'],
                     intervals=stats['intervals'],mean_ns=stats['mean_ns'],
                     median_ns=stats['median_ns'],p95_ns=stats['p95_ns'],
                     p99_ns=stats['p99_ns'],maximum_ns=stats['maximum_ns']))
if not rows: raise SystemExit('No completed experiments were found.')
with (out/'summary.csv').open('w',newline='') as stream:
    writer=csv.DictWriter(stream,fieldnames=list(rows[0]))
    writer.writeheader()
    writer.writerows(rows)
fig,ax=plt.subplots(figsize=(8,4.5),constrained_layout=True)
x=list(range(len(rows)))
ax.bar([n-0.18 for n in x],[r['mean_ns'] for r in rows],width=0.36,label='Mean')
ax.bar([n+0.18 for n in x],[r['p95_ns'] for r in rows],width=0.36,label='p95')
ax.set_xticks(x,[f'{r["read_percent"]}% reads\npause {r["pause"]}' for r in rows])
ax.set_ylabel('Inter-miss time (ns)')
ax.set_title('MESS data-cache-miss intervals at 1 GHz')
ax.spines[['top','right']].set_visible(False)
ax.legend()
fig.savefig(out/'comparison.png',dpi=180)
fig.savefig(out/'comparison.pdf')
plt.close(fig)
print(f'Comparison table: {out / "summary.csv"}')
