#!/usr/bin/env bash
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
out=${1:-/work/results/r50_p0}
read_percent=${2:-50}
pause=${3:-0}
elements=${4:-64000}
passes=${5:-4}
prefix=${RISC_PREFIX:-/opt/riscv}
dcache=${DCACHE:-64:8:64}
icache=${ICACHE:-64:8:64}
elf="$project/bin/mess.elf"
mkdir -p "$out"
out=$(cd "$out" && pwd)
begin=$(riscv64-linux-gnu-nm -n "$elf" | awk '$3 == "roi_begin" { print "0x" $1 }')
end=$(riscv64-linux-gnu-nm -n "$elf" | awk '$3 == "roi_end" { print "0x" $1 }')
[[ -n "$begin" && -n "$end" ]] || { echo 'ROI symbols are missing' >&2; exit 2; }
echo "Running MESS: reads=$read_percent%, pause=$pause, elements=$elements, passes=$passes"
ROI_BEGIN="$begin" ROI_END="$end" MAX_STEPS="${MAX_STEPS:-50000000}" \
MISS_LOG="$out/cache_misses.csv" STEP_LOG="$out/steps_head.csv" \
SIM_SUMMARY="$out/simulation.json" \
"$prefix/bin/spike-systemc" -p1 --isa=rv64gc --ic="$icache" --dc="$dcache" \
    "$prefix/bin/pk" "$elf" "$read_percent" "$pause" "$elements" "$passes" \
    > "$out/stdout.txt" 2> "$out/stderr.txt"

python3 - "$out" "$read_percent" "$pause" "$elements" "$passes" "$dcache" "$icache" <<'PY'
import json, sys
from pathlib import Path
out=Path(sys.argv[1])
keys=['read_percent','pause','elements_per_array','passes']
config=dict(zip(keys,map(int,sys.argv[2:6])))
config.update(data_cache=sys.argv[6],instruction_cache=sys.argv[7],clock_hz=1000000000,
              cache_format='sets:ways:line_bytes',
              measurement='User-mode instructions between roi_begin and roi_end; warm cache state retained')
(out/'configuration.json').write_text(json.dumps(config,indent=2)+'\n')
PY
python3 "$project/scripts/verify_run.py" "$out"
python3 "$project/scripts/plot_histogram.py" "$out"
