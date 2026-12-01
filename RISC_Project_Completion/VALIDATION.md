# Validation performed while preparing this package

The source was compiled and executed on Linux using the pinned Spike and
proxy-kernel commits listed in the Dockerfile. The RISC-V executable was
built with GCC 14 and run successfully on ordinary Spike.

The embedded simulator and the five default experiments were run with both
SystemC 3.0.1 and Ubuntu's SystemC 2.3.4 library. All runs completed normally.
The checks confirmed:

- SystemC step events at 1, 2, 3, ... ns.
- Successful entry into and exit from the benchmark region.
- Monotonically ordered cache-miss timestamps.
- Full-program read/write miss counts matching Spike's built-in instruction
  and data cache statistics.
- Exactly one fewer interval than selected ROI data-cache misses.
- Successful creation of histogram data, summary statistics, PNG/PDF plots,
  and the cross-experiment comparison.

The Docker daemon was not available in the preparation environment, so the
Docker image itself was not built there. The Dockerfile uses Ubuntu 24.04
packages; its GCC version can differ from the native validation environment.
Run the supplied Docker build and experiment commands on your computer to
produce the results you will submit. Exact counts and binaries can differ
when compiler or library versions differ.

The supplied ZIP contains source and instructions, not precomputed experiment
results or native binaries.
