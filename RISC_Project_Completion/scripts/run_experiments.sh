#!/usr/bin/env bash
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
out=${1:-/work/results}
mkdir -p "$out"
for experiment in '100 0' '50 0' '0 0' '50 10' '50 100'; do
    read -r ratio pause <<< "$experiment"
    bash "$project/scripts/run_one.sh" "$out/r${ratio}_p${pause}" "$ratio" "$pause"
done
python3 "$project/scripts/compare_runs.py" "$out"
cp "$project/build/build_info.json" "$out/build_info.json"
cp "$project/build/spike.patch" "$out/spike.patch"
echo "Experiments complete. Plots and raw measurements: $out"
