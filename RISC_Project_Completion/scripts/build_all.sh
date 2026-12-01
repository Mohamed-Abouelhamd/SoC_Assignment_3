#!/usr/bin/env bash
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
spike_source=${SPIKE_SOURCE:-/opt/src/riscv-isa-sim}
pk_source=${PK_SOURCE:-/opt/src/riscv-pk}
prefix=${RISC_PREFIX:-/opt/riscv}
jobs=${JOBS:-2}
expected_spike=982f078e65ab52d5d9a91248c2178f5399df7783
expected_pk=9c61d29846d8521d9487a57739330f9682d5b542

test "$(git -C "$spike_source" rev-parse HEAD)" = "$expected_spike" || {
    echo 'Spike source revision differs. Use the supplied Dockerfile.' >&2; exit 2;
}
test "$(git -C "$pk_source" rev-parse HEAD)" = "$expected_pk" || {
    echo 'Proxy-kernel source revision differs. Use the supplied Dockerfile.' >&2; exit 2;
}
mkdir -p "$prefix/bin" "$project/bin" "$project/build"
export PATH="$prefix/bin:$PATH"

mkdir -p "$spike_source/build"
cd "$spike_source/build"
if [[ ! -f Makefile ]]; then
    ../configure --prefix="$prefix"
fi
if [[ ! -f "$spike_source/.risc_project_patched" ]]; then
    echo 'Building the unmodified Spike baseline...'
    make -j"$jobs" spike
    install -m 0755 spike "$prefix/bin/spike"
    python3 "$project/scripts/patch_spike.py" "$spike_source"
fi

echo 'Building the SystemC entry point...'
g++ -std=c++17 -O2 -Wall -Wextra -I"$project/src" \
    -c "$project/src/systemc_entry.cpp" -o systemc_entry.o
# Spike expands LIBS while generating its link recipes, so add this to the
# original assignment before those recipes are evaluated.
python3 - <<'PY'
import re
from pathlib import Path
p=Path('Makefile')
text=p.read_text()
match=re.search(r'^LIBS\s*:=.*$',text,re.M)
if not match: raise SystemExit('Cannot locate the generated Spike LIBS setting')
if '-lsystemc' not in match.group():
    text=text[:match.end()]+' -lsystemc -pthread'+text[match.end():]
    p.write_text(text)
PY
if ! grep -q 'RISC_PROJECT_SYSTEMC_LINK' Makefile; then
    cat >> Makefile <<'MAKE'

# RISC_PROJECT_SYSTEMC_LINK
spike_main_LDFLAGS += systemc_entry.o
spike: systemc_entry.o
MAKE
fi
make -j"$jobs" spike
install -m 0755 spike "$prefix/bin/spike-systemc"
git -C "$spike_source" diff -- riscv/sim.cc riscv/cachesim.cc spike_main/spike.cc \
    > "$project/build/spike.patch"

echo 'Building the proxy kernel...'
mkdir -p "$pk_source/build"
cd "$pk_source/build"
if [[ ! -f Makefile ]]; then
    ../configure --prefix="$prefix" --host=riscv64-linux-gnu \
        --with-arch=rv64gc --with-abi=lp64d
fi
make -j"$jobs"
install -m 0755 pk "$prefix/bin/pk"

echo 'Compiling the upstream MESS traffic kernels and finite driver...'
bash "$project/scripts/build_workload.sh"
python3 - "$project" "$spike_source" "$pk_source" <<'PY'
import json, platform, subprocess, sys
from pathlib import Path
p, spike, pk = map(Path, sys.argv[1:])
def version(command):
    return subprocess.check_output(command, text=True).splitlines()[0]
info = {
    'spike_commit': subprocess.check_output(['git','-C',str(spike),'rev-parse','HEAD'],text=True).strip(),
    'pk_commit': subprocess.check_output(['git','-C',str(pk),'rev-parse','HEAD'],text=True).strip(),
    'mess_commit': 'bdf1beb8f7619e7bdff5b5a58f2dc78a6bd1830a',
    'native_compiler': version(['g++','--version']),
    'riscv_compiler': version(['riscv64-linux-gnu-g++','--version']),
    'host': platform.platform(),
    'timing': 'SystemC positive edge every 1 ns; sim_t::step(1) per edge',
}
(p/'build/build_info.json').write_text(json.dumps(info,indent=2)+'\n')
PY
echo 'Build complete: spike, spike-systemc, pk, and bin/mess.elf.'
