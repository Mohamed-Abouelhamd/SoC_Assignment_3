#!/usr/bin/env bash
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
mkdir -p "$project/bin" "$project/build"
flags=(-march=rv64gc -mabi=lp64d -std=gnu++14 -fno-pie -I"$project/vendor/mess")
# Preserve the upstream kernel's -O0 compilation convention.
riscv64-linux-gnu-g++ "${flags[@]}" -include cstdint -O0 -c "$project/vendor/mess/utils.c" \
    -o "$project/build/mess_utils.o"
riscv64-linux-gnu-g++ "${flags[@]}" -O0 -c "$project/vendor/mess/nop.c" \
    -o "$project/build/mess_nop.o"
riscv64-linux-gnu-g++ "${flags[@]}" -O2 -c "$project/workload/mess_driver.cpp" \
    -o "$project/build/mess_driver.o"
riscv64-linux-gnu-g++ -march=rv64gc -mabi=lp64d -static -no-pie \
    "$project/build/mess_driver.o" "$project/build/mess_utils.o" \
    "$project/build/mess_nop.o" -o "$project/bin/mess.elf"
riscv64-linux-gnu-objdump -d "$project/bin/mess.elf" > "$project/build/mess_disassembly.txt"
file "$project/bin/mess.elf"
