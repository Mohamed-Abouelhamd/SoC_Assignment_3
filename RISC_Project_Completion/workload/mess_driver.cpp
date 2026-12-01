// Finite, single-hart driver for the unmodified BSC MESS RISC-V traffic kernels.
// The upstream MPI launcher is replaced; this is a documented benchmark port.
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <unistd.h>
#include "utils.h"

extern "C" __attribute__((noinline, used)) void roi_begin() {
    asm volatile("nop" ::: "memory");
}
extern "C" __attribute__((noinline, used)) void roi_end() {
    asm volatile("nop" ::: "memory");
}

int main(int argc, char** argv) {
    const int read_percent = argc > 1 ? std::atoi(argv[1]) : 50;
    const int pause = argc > 2 ? std::atoi(argv[2]) : 0;
    ssize_t elements = argc > 3 ? std::atol(argv[3]) : 64000;
    const int passes = argc > 4 ? std::atoi(argv[4]) : 4;
    if ((read_percent != 0 && read_percent != 50 && read_percent != 100) ||
        pause < 0 || pause > 10000 || elements <= 0 ||
        elements > 4000000 || elements % 400 != 0 || passes < 1 || passes > 100) {
        std::fprintf(stderr, "Usage: mess.elf READ_PERCENT PAUSE ELEMENTS PASSES\n"
                     "READ_PERCENT: 0, 50, or 100; ELEMENTS must be a positive multiple of 400.\n");
        return 2;
    }
    double *a = nullptr, *b = nullptr;
    if (posix_memalign(reinterpret_cast<void**>(&a), 64, elements * sizeof(double)) ||
        posix_memalign(reinterpret_cast<void**>(&b), 64, elements * sizeof(double))) {
        std::fprintf(stderr, "Memory allocation failed\n");
        std::free(a);
        std::free(b);
        return 2;
    }
    for (ssize_t i = 0; i < elements; ++i) {
        a[i] = static_cast<double>(i + 1);
        b[i] = -1.0;
    }
    void (*kernel)(double*, double*, ssize_t*, const int*) = nullptr;
    if (read_percent == 0) kernel = STREAM_copy_0;
    if (read_percent == 50) kernel = STREAM_copy_50;
    if (read_percent == 100) kernel = STREAM_copy_100;

    roi_begin();
    for (int p = 0; p < passes; ++p)
        kernel(a, b, &elements, &pause);
    roi_end();

    std::printf("MESS_KERNEL_COMPLETE reads=%d pause=%d elements=%ld passes=%d\n",
                read_percent, pause, static_cast<long>(elements), passes);
    std::free(a);
    std::free(b);
    return 0;
}
