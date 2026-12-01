# RISC Project: Spike + SystemC + MESS

This project runs the BSC MESS RISC-V memory-traffic kernels using an embedded
Spike instance controlled by a 1 GHz SystemC clock. It records cache-miss
timestamps and produces histograms of consecutive data-cache-miss intervals.

The benchmark is a **finite, single-hart port of the MESS traffic generator**.
It uses the original `utils.c`, `utils.h`, and `nop.c` kernels. The original
MPI launcher is retained as `vendor/mess/upstream_stream_mpi.c` for comparison;
`workload/mess_driver.cpp` supplies a bounded driver that works under `pk`.
This does not run the complete multicore, hardware-counter-based MESS
bandwidth-latency characterization workflow.

## Windows PowerShell commands

Keep Docker Desktop running with its Linux engine. Save
`RISC_Project_Completion.zip` in:

```text
C:\Users\20112\Desktop\SoC_Project
```

Extract it and enter the directory containing the supplied Dockerfile:

```powershell
Set-Location "$env:USERPROFILE\Desktop\SoC_Project"
Expand-Archive -Path .\RISC_Project_Completion.zip -DestinationPath . -Force
Set-Location .\RISC_Project_Completion
Get-Content .\Dockerfile
```

Build the image. This compiles Spike from source and can take several minutes.
The default is two parallel compiler jobs; with limited Docker memory use
`--build-arg JOBS=1`.

```powershell
docker build --progress=plain -t risc_project .
```

Confirm that the MESS binary runs on ordinary Spike:

```powershell
docker run --rm risc_project spike --isa=rv64gc /opt/riscv/bin/pk /opt/risc-project/bin/mess.elf 50 0 64000 1
```

Expected application message:

```text
MESS_KERNEL_COMPLETE reads=50 pause=0 elements=64000 passes=1
```

Run all five SystemC experiments and save the outputs to the Windows folder:

```powershell
docker run --rm --mount "type=bind,source=$($PWD.Path),target=/work" risc_project bash /opt/risc-project/scripts/run_experiments.sh /work/results
```

Read the table and open the plots:

```powershell
Import-Csv .\results\summary.csv | Format-Table
Invoke-Item .\results\r50_p0\histogram.png
Invoke-Item .\results\comparison.png
```

Check a run's validation record:

```powershell
Get-Content .\results\r50_p0\validation.json
```

It must show `"passed": true` and `"built_in_cache_counters_match": true`.

Regenerate a histogram using the saved log, without running the simulation:

```powershell
docker run --rm --mount "type=bind,source=$($PWD.Path),target=/work" risc_project python3 /opt/risc-project/scripts/plot_histogram.py /work/results/r50_p0
```

Create the submission archive, including your locally generated results:

```powershell
Set-Location ..
Compress-Archive -Path .\RISC_Project_Completion -DestinationPath .\RISC_Project_Submission.zip -Force
```

These commands start disposable containers from the newly built image.
You do not need to start the earlier named container `RISC_Project`.
The bind mount keeps result files in the Windows project directory.

## Run one custom experiment

Run this while PowerShell is inside `RISC_Project_Completion`:

```powershell
docker run --rm --mount "type=bind,source=$($PWD.Path),target=/work" risc_project bash /opt/risc-project/scripts/run_one.sh /work/results/custom 50 20 64000 4
```

The arguments after the output directory are:

1. Percentage of read operations: `0`, `50`, or `100`.
2. MESS pause-loop parameter: `0` to `10000`; it is not a duration in ns.
3. Number of double elements in each of two arrays; must be a multiple of 400.
4. Number of complete passes over the arrays.

The working set should exceed the cache capacity when you want sustained
misses. At least two measured misses are required to produce an interval
histogram. Runs stop with an error after 50 million step events by default.
Use Docker `-e MAX_STEPS=...` before the image name if a larger bound is needed.

## Default experiments

| Directory | Reads | Pause |
|---|---:|---:|
| `r100_p0` | 100% | 0 |
| `r50_p0` | 50% | 0 |
| `r0_p0` | 0% | 0 |
| `r50_p10` | 50% | 10 |
| `r50_p100` | 50% | 100 |

Each experiment uses 64,000 doubles per array and four passes. Each array
occupies 512,000 bytes. The separate instruction and data caches each use
64 sets, eight ways, and 64-byte lines: **32 KiB per cache**. No L2 is configured.

You can set `-e DCACHE=128:8:64` before the image name to select a 64 KiB data
cache. The format is `sets:ways:line_bytes`. Record changes in your discussion;
the run script saves the selected values in `configuration.json`.

## What each source file does

| File | Role |
|---|---|
| `Dockerfile` | Installs dependencies and builds pinned upstream source versions |
| `scripts/build_all.sh` | Builds ordinary Spike, embedded Spike, `pk`, and the workload |
| `scripts/patch_spike.py` | Applies checked edits to three Spike source files |
| `src/systemc_entry.cpp` | Defines `sc_main`, a 1 ns clock, `SpikeModule`, and logging callbacks |
| `src/risc_project_hooks.h` | Declares the interface between Spike and SystemC |
| `workload/mess_driver.cpp` | Allocates arrays, chooses a MESS kernel, and runs a fixed number of passes |
| `vendor/mess/utils.c` | Original MESS RISC-V load/store kernels |
| `vendor/mess/nop.c` | Original pause routine called by the traffic kernels |
| `scripts/run_one.sh` | Resolves ROI marker addresses, runs the simulator, validates and plots |
| `scripts/run_experiments.sh` | Executes the default experiments and creates the comparison |
| `scripts/verify_run.py` | Checks timing, completion, and agreement with built-in cache counters |
| `scripts/plot_histogram.py` | Filters the measured miss stream and computes consecutive intervals |
| `scripts/compare_runs.py` | Writes a CSV comparison and a mean/p95 figure |

## Integration details you should be able to explain

1. The original native `main()` is renamed `spike_embedded_main()`. The
   SystemC module calls that function directly inside an `SC_THREAD`.
   Spike is therefore embedded in the same process; it is not launched with
   `system()`, a shell, or a subprocess during the SystemC simulation.
2. The original `sim_t::run()` and HTIF lifecycle remain. Program loading,
   proxy-kernel I/O, and normal exit handling still work.
3. The modified `sim_t::idle()` waits for the next SystemC positive clock edge,
   samples the PC and privilege level, calls `step(1)`, and returns to HTIF.
   The first step is at 1 ns; subsequent steps occur at 2 ns, 3 ns, and so on.
4. A callback is inserted in the miss branch of `cache_sim_t::access()`.
   It records `sc_time_stamp()` converted to integer ns. Its timestamps are
   simulation times, not wall-clock times and not reconstructed timestamps.
5. The driver calls two non-inlined marker functions around its workload loop.
   `run_one.sh` obtains their virtual addresses using RISC-V `nm`.
   The SystemC callback recognizes those PCs while the processor is in user
   mode and marks the region of interest (ROI).
6. All instruction/data misses are logged, including startup. The main
   histogram selects user-mode **data-cache** misses with `roi=1`. Cache state
   is retained across initialization; the ROI is not a forced cold-cache run.
7. For selected times `t[0], ..., t[N-1]`, the script computes
   `interval[i] = t[i+1] - t[i]`. There are `N-1` intervals. Equal timestamps,
   if present, give zero-length intervals and are retained.

The integration is deliberately limited to a single hart with no interactive
debugger or remote-bitbang interface. The original autonomous stepping logic
in `idle()` is replaced for this assignment configuration. Use the separate
ordinary `spike` executable when you want the unmodified baseline.

## Timing interpretation

The model schedules one Spike `step(1)` request per 1 ns clock edge. A step
event should not be equated blindly to a retired instruction when traps,
serialization, or waits occur. The timing checks validate the requests and
the timestamps, while the scalar workload runs normally through Spike.

This is a functional instruction-stepping model with an explicit instruction
timing assumption. Spike's cache model does not insert DRAM service time or
miss stalls. **Inter-miss time is time between detected misses; it is not the
latency for servicing one miss.** Results do not establish the bandwidth or
latency of a fabricated 1 GHz processor.

## Generated outputs

Each experiment directory contains:

| File | Contents |
|---|---|
| `cache_misses.csv` | Event ID, SystemC ns, step event, PC, privilege, ROI flag, cache, read/write, physical address, bytes |
| `steps_head.csv` | First 64 step events for checking the 1 ns spacing |
| `simulation.json` | Completion status, total steps/time, ROI bounds, and miss counts |
| `configuration.json` | Workload, cache, clock, and measurement settings |
| `validation.json` | Results of the automatic checks |
| `stdout.txt`, `stderr.txt` | Target output, Spike cache statistics, and SystemC output |
| `intervals_ns.csv` | Individual selected consecutive-miss intervals |
| `histogram_counts.csv` | Exact integer interval values and their counts |
| `statistics.json` | Mean, median, population standard deviation, min/max, p95, and p99 |
| `histogram.png`, `histogram.pdf` | Histogram with a logarithmic count axis and a time axis linear through 2 ns, then logarithmic |

The top-level results directory also contains `summary.csv`, `comparison.png`,
`comparison.pdf`, `build_info.json`, and `spike.patch`.

Full-program CSV counts are checked against the built-in Spike cache
statistics. ROI counts are checked separately. Do not compare an ROI-only
count directly against a full-program counter.

## Explaining the findings

Describe the experiment parameters before discussing the figure. Report the
miss and interval counts and the mean/median/p95. Inspect the exact histogram
CSV to identify common gaps. Increasing the pause parameter should generally
increase gaps between groups of memory accesses. Consecutive scalar accesses
can still generate misses one ns apart, so a high pause value does not require
the median interval to increase. Include long gaps rather than silently
discarding them, and distinguish read/write mix from overall traffic intensity.

Use the results created on your computer for your submitted discussion. No
precomputed experiment results are bundled as if they were your measurements.

## Reproduction and upstream sources

- Spike: https://github.com/riscv-software-src/riscv-isa-sim
  at commit `982f078e65ab52d5d9a91248c2178f5399df7783`.
- Proxy kernel: https://github.com/riscv-software-src/riscv-pk
  at commit `9c61d29846d8521d9487a57739330f9682d5b542`.
- MESS artifact: https://github.com/bsc-mem/Mess-benchmark
  at commit `bdf1beb8f7619e7bdff5b5a58f2dc78a6bd1830a`.
- MESS source directory:
  `CPU/Actual-hardware/RISC-V/SiFive-HiFive-Unmatched-FU740-C000/mess/src/stream_mpi/src`.

The MESS repository is the original MICRO 2024 artifact and is now deprecated
in favor of the newer MESS framework. This project deliberately pins the
original RISC-V assembly kernels. Upstream BSD notices and license are
retained. The build adds `-include cstdint` to provide a required integer type
without changing the vendored source. The kernels retain the upstream `-O0`
build setting; the finite driver is compiled at `-O2`.

Source revisions are fixed. Ubuntu package versions follow the Ubuntu 24.04
repositories; `build_info.json` records the compiler versions used in a build.
Reproducing identical machine code across future package updates requires
pinning the base-image digest and package versions as well.
