// Verilator harness for the SoC (long runs).
//   +hex=<file>        memory image (loaded by ram.v, built with -DSIM_HEX_PLUSARG)
//   +max_cycles=<n>    timeout (default 2,000,000,000)
//   +out=<file>        also write the program's putc output to <file>
// Exit status 0 only if the program writes 0 to the exit register.
// The last line printed is "PASS ..." or "FAIL ...", as in tb_soc.v.
#include <cinttypes>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <string>

#include "Vsoc.h"
#include "verilated.h"

static std::string plusarg(const char *name)
{
    std::string prefix = std::string("+") + name + "=";
    std::string m = Verilated::commandArgsPlusMatch(name);
    if (m.compare(0, prefix.size(), prefix) != 0)
        return "";
    return m.substr(prefix.size());
}

int main(int argc, char **argv)
{
    auto ctx = std::make_unique<VerilatedContext>();
    ctx->commandArgs(argc, argv);
    auto top = std::make_unique<Vsoc>(ctx.get());

    if (plusarg("hex").empty()) {
        std::printf("FAIL no +hex=<file>\n");
        return 1;
    }
    uint64_t max_cycles = 2000000000ull;
    std::string mc = plusarg("max_cycles");
    if (!mc.empty())
        max_cycles = std::strtoull(mc.c_str(), nullptr, 10);

    FILE *out = nullptr;
    std::string outname = plusarg("out");
    if (!outname.empty()) {
        out = std::fopen(outname.c_str(), "w");
        if (!out) {
            std::printf("FAIL cannot open %s\n", outname.c_str());
            return 1;
        }
    }

    auto finish = [&](int code) {
        std::fflush(stdout);
        if (out) std::fclose(out);
        top->final();
        return code;
    };

    top->tx_ready = 1;
    top->clk = 0;
    top->rst = 1;
    top->eval();
    for (int i = 0; i < 4; i++) {
        top->clk = 1; top->eval();
        top->clk = 0; top->eval();
    }
    top->rst = 0;
    top->eval();

    // Outputs are sampled just before each rising edge, i.e. they reflect
    // the state after the previous edge (same as tb_soc.v).
    for (uint64_t cycles = 1;; cycles++) {
        if (top->putc_valid) {
            std::putchar(top->putc_data);
            if (out) std::fputc(top->putc_data, out);
        }
        if (top->exit_valid) {
            if (top->exit_code == 0) {
                std::printf("\nPASS exit code 0 after %" PRIu64 " cycles\n", cycles);
                return finish(0);
            }
            std::printf("\nFAIL exit code %u (0x%08x) after %" PRIu64 " cycles\n",
                        top->exit_code, top->exit_code, cycles);
            return finish(1);
        }
        if (top->trap) {
            std::printf("\nFAIL unexpected trap cause %u at pc %08x\n", top->trap_cause, top->pc);
            return finish(1);
        }
        if (cycles >= max_cycles) {
            std::printf("\nFAIL timeout after %" PRIu64 " cycles (pc %08x)\n", cycles, top->pc);
            return finish(1);
        }
        top->clk = 1; top->eval();
        top->clk = 0; top->eval();
    }
}
