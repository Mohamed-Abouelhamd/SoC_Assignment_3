#ifndef RISC_PROJECT_HOOKS_H
#define RISC_PROJECT_HOOKS_H

#include <cstddef>
#include <cstdint>

// Called only by the embedded simulator, from its SystemC SC_THREAD.
void risc_project_wait_for_edge();
void risc_project_before_step(std::uint64_t pc, unsigned privilege);
void risc_project_after_step();
void risc_project_cache_miss(const char* cache, std::uint64_t address,
                             std::size_t bytes, bool store);

#endif
