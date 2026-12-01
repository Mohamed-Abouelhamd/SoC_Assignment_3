#!/usr/bin/env python3
"""Check clock spacing, successful ROI execution, and built-in miss counters."""
import csv
import json
import re
import sys
from collections import Counter
from pathlib import Path

out = Path(sys.argv[1])
sim = json.loads((out/'simulation.json').read_text())
assert sim['completed'] and sim['exit_code'] == 0, 'Simulation did not complete'
assert sim['roi_begin_seen'] and sim['roi_end_seen'], 'ROI was not executed completely'
assert sim['roi_end_ns'] > sim['roi_begin_ns'], 'Invalid ROI duration'
assert sim['step_events'] == sim['final_time_ns'], 'Clock/step count mismatch'
with (out/'steps_head.csv').open() as stream:
    preview = list(csv.DictReader(stream))
assert len(preview) >= 2, 'Missing instruction-step preview'
for i, row in enumerate(preview, 1):
    assert int(row['step']) == i and int(row['time_ns']) == i, 'Steps are not spaced by 1 ns'

counts = Counter()
roi_count = 0
last_ns = -1
event_count = 0
with (out/'cache_misses.csv').open() as stream:
    for row in csv.DictReader(stream):
        event_count += 1
        timestamp = int(row['time_ns'])
        assert timestamp >= last_ns, 'Non-monotonic miss log'
        assert timestamp == int(row['step']), 'Miss timestamp differs from SystemC step time'
        assert int(row['event']) == event_count, 'Missing or duplicate event ID'
        last_ns = timestamp
        counts[(row['cache'], row['operation'])] += 1
        if row['cache'] == 'D$' and row['roi'] == '1': roi_count += 1
assert roi_count >= 2 and roi_count == sim['roi_data_misses'], 'Missing ROI data misses'
assert event_count == sim['all_cache_misses'], 'Total miss count mismatch'

stdout = (out/'stdout.txt').read_text()
assert 'MESS_KERNEL_COMPLETE' in stdout, 'Benchmark did not report completion'
for cache in ('D$', 'I$'):
    for operation, label in [('read','Read'), ('write','Write')]:
        match = re.search(re.escape(cache) + r'\s+' + label + r' Misses:\s*(\d+)', stdout)
        assert match, f'Missing built-in {cache} {label} statistics'
        assert counts[(cache,operation)] == int(match.group(1)), \
            f'Log does not match built-in {cache} {label} miss counter'
result = dict(passed=True, clock_spacing_ns=1, roi_data_misses=roi_count,
              all_cache_misses=event_count, built_in_cache_counters_match=True)
(out/'validation.json').write_text(json.dumps(result,indent=2)+'\n')
print(f'Validated {out.name}: {roi_count} ROI data misses; clock and cache counters agree.')
