// Compile this translation unit with the same C++ standard as libsystemc
// (C++17 for the Ubuntu 24.04 package). Spike itself uses C++20.
#include <systemc>
#include "risc_project_hooks.h"

#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <stdexcept>
#include <string>

int spike_embedded_main(int argc, char** argv);

namespace {
const sc_core::sc_event* clock_edge = nullptr;
std::ofstream misses, preview;
std::uint64_t steps = 0, events = 0, roi_misses = 0;
std::uint64_t current_pc = 0, roi_begin_pc = 0, roi_end_pc = 0;
std::uint64_t max_steps = 50000000, ticks_per_ns = 0;
std::uint64_t roi_begin_ns = 0, roi_end_ns = 0;
unsigned current_privilege = 3;
bool in_step = false, roi = false, saw_begin = false, saw_end = false;
std::map<std::string, std::uint64_t> counts;

std::uint64_t env_u64(const char* name, std::uint64_t fallback) {
    const char* value = std::getenv(name);
    return value ? std::stoull(value, nullptr, 0) : fallback;
}

std::string env_string(const char* name, const char* fallback) {
    const char* value = std::getenv(name);
    return value ? value : fallback;
}

std::uint64_t now_ns() {
    return sc_core::sc_time_stamp().value() / ticks_per_ns;
}

struct SpikeModule : sc_core::sc_module {
    sc_core::sc_in<bool> clk{"clk"};
    int argc;
    char** argv;
    int result = 1;
    bool completed = false;

    SC_HAS_PROCESS(SpikeModule);
    SpikeModule(sc_core::sc_module_name name, int ac, char** av)
        : sc_core::sc_module(name), argc(ac), argv(av) {
        SC_THREAD(run);
        set_stack_size(8 * 1024 * 1024);
    }

    void run() {
        clock_edge = &clk.posedge_event();
        try {
            // Calls the original Spike entry-point logic in this process.
            // HTIF loading, system-call handling, and exit processing remain.
            result = spike_embedded_main(argc, argv);
            completed = true;
        } catch (const std::exception& e) {
            std::cerr << "Embedded simulator error: " << e.what() << '\n';
            result = 2;
        }
        sc_core::sc_stop();
    }
};
} // namespace

void risc_project_wait_for_edge() {
    if (!clock_edge)
        throw std::runtime_error("Spike is outside its SystemC process");
    if (steps >= max_steps)
        throw std::runtime_error("maximum step count reached; run is incomplete");
    sc_core::wait(*clock_edge);
}

void risc_project_before_step(std::uint64_t pc, unsigned privilege) {
    ++steps;
    current_pc = pc;
    current_privilege = privilege;
    in_step = true;
    if (privilege == 0 && pc == roi_begin_pc && roi_begin_pc != 0) {
        roi = true;
        saw_begin = true;
        roi_begin_ns = now_ns();
    }
    if (privilege == 0 && pc == roi_end_pc && roi_end_pc != 0) {
        roi = false;
        saw_end = true;
        roi_end_ns = now_ns();
    }
    if (steps <= 64) {
        preview << steps << ',' << now_ns() << ",0x" << std::hex << pc
                << std::dec << ',' << privilege << '\n';
    }
}

void risc_project_after_step() {
    in_step = false;
}

void risc_project_cache_miss(const char* cache, std::uint64_t address,
                             std::size_t bytes, bool store) {
    if (!in_step)
        throw std::runtime_error("cache miss detected outside an instruction step");
    ++events;
    const bool measured = roi && current_privilege == 0;
    if (measured && std::string(cache) == "D$") ++roi_misses;
    ++counts[std::string(cache) + (store ? ":write" : ":read")];
    misses << events << ',' << now_ns() << ',' << steps << ",0x"
           << std::hex << current_pc << std::dec << ',' << current_privilege
           << ',' << (measured ? 1 : 0) << ',' << cache << ','
           << (store ? "write" : "read") << ",0x" << std::hex << address
           << std::dec << ',' << bytes << '\n';
}

int sc_main(int argc, char** argv) {
    sc_core::sc_set_time_resolution(1, sc_core::SC_PS);
    ticks_per_ns = sc_core::sc_time(1, sc_core::SC_NS).value();
    roi_begin_pc = env_u64("ROI_BEGIN", 0);
    roi_end_pc = env_u64("ROI_END", 0);
    max_steps = env_u64("MAX_STEPS", max_steps);
    misses.open(env_string("MISS_LOG", "cache_misses.csv"));
    preview.open(env_string("STEP_LOG", "steps_head.csv"));
    if (!misses || !preview) {
        std::cerr << "Cannot open log output files\n";
        return 2;
    }
    misses << "event,time_ns,step,pc,privilege,roi,cache,operation,address,bytes\n";
    preview << "step,time_ns,pc,privilege\n";

    // First positive edge is at 1 ns; each subsequent edge is 1 ns later.
    sc_core::sc_clock clk("clk", sc_core::sc_time(1, sc_core::SC_NS),
                          0.5, sc_core::sc_time(1, sc_core::SC_NS), true);
    SpikeModule cpu("cpu", argc, argv);
    cpu.clk(clk);
    sc_core::sc_start();
    misses.close();
    preview.close();

    std::ofstream summary(env_string("SIM_SUMMARY", "simulation.json"));
    summary << "{\n"
            << "  \"completed\": " << (cpu.completed ? "true" : "false") << ",\n"
            << "  \"exit_code\": " << cpu.result << ",\n"
            << "  \"clock_hz\": 1000000000,\n"
            << "  \"step_events\": " << steps << ",\n"
            << "  \"final_time_ns\": " << now_ns() << ",\n"
            << "  \"roi_begin_seen\": " << (saw_begin ? "true" : "false") << ",\n"
            << "  \"roi_end_seen\": " << (saw_end ? "true" : "false") << ",\n"
            << "  \"roi_begin_ns\": " << roi_begin_ns << ",\n"
            << "  \"roi_end_ns\": " << roi_end_ns << ",\n"
            << "  \"roi_data_misses\": " << roi_misses << ",\n"
            << "  \"all_cache_misses\": " << events << ",\n"
            << "  \"counts\": {";
    bool first = true;
    for (const auto& item : counts) {
        if (!first) summary << ',';
        summary << "\n    \"" << item.first << "\": " << item.second;
        first = false;
    }
    summary << "\n  }\n}\n";
    return cpu.result;
}
