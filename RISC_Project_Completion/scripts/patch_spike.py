#!/usr/bin/env python3
"""Apply checked, deliberately small source edits to the pinned Spike tree."""
from pathlib import Path
import shutil
import sys

source = Path(sys.argv[1]).resolve()
project = Path(__file__).resolve().parents[1]
marker = source / '.risc_project_patched'
if marker.exists():
    print('Spike source is already patched.')
    sys.exit(0)

edits = {}
sim_path = source / 'riscv/sim.cc'
sim = sim_path.read_text()
start = sim.index('void sim_t::idle()')
end = sim.index('\nvoid sim_t::read_chunk', start)
idle = '''void sim_t::idle()
{
  if (done())
    return;
  risc_project_wait_for_edge();
  auto* core = get_core(0);
  risc_project_before_step(core->get_state()->pc, core->get_state()->prv);
  step(1);
  risc_project_after_step();
}
'''
edits[sim_path] = '#include "risc_project_hooks.h"\n' + sim[:start] + idle + sim[end:]

cache_path = source / 'riscv/cachesim.cc'
cache = cache_path.read_text()
needle = '  store ? write_misses++ : read_misses++;'
if cache.count(needle) != 1:
    raise SystemExit('Cache miss location differs from the supported source version.')
cache = cache.replace(needle, needle + '''
  risc_project_cache_miss(name.c_str(), addr, bytes, store);''')
edits[cache_path] = '#include "risc_project_hooks.h"\n' + cache

main_path = source / 'spike_main/spike.cc'
main = main_path.read_text()
needle = 'int main(int argc, char** argv)'
if main.count(needle) != 1:
    raise SystemExit('Spike entry point differs from the supported source version.')
edits[main_path] = main.replace(needle, 'int spike_embedded_main(int argc, char** argv)')

for path, text in edits.items():
    path.write_text(text)
shutil.copy2(project / 'src/risc_project_hooks.h', source / 'riscv/risc_project_hooks.h')
marker.write_text('Single-hart, SystemC-controlled assignment configuration.\n')
print('Patched simulator stepping, cache-miss observation, and entry point.')
