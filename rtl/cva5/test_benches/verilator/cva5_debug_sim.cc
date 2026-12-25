#include <stdlib.h>
#include <iostream>
#include <fstream>
#include <cstring>
#include <string>
#include <vector>
#include "verilated.h"
#include "Vcva5_sim.h"
#include "CVA5Tracer.h"

CVA5Tracer *cva5Tracer;
//For time index on assertions
 double sc_time_stamp () {
            return CVA5Tracer::get_cycle_count();
}

//Default debug ROM address, cva5_debug.mak overrides it with HALT_ADDR
//Retired PCs are compared against it to split the debug ROM from the program
#ifndef DEBUG_HALT_ADDR
#define DEBUG_HALT_ADDR 0x80001000U
#endif

//dcsr fields and encodings, RISC-V Debug Spec v0.13.2
#define DCSR_CAUSE(dcsr) (((dcsr) >> 6) & 0x7)
#define DCSR_PRV(dcsr) ((dcsr) & 0x3)
#define DBG_CAUSE_HALTREQ 3
#define MACHINE_PRIVILEGE 3

//Value of a +name=value argument, or nullptr when it was not given
static const char* plusarg_value(const char* name) {
    const char* match = Verilated::commandArgsPlusMatch(name);
    if (!match || !match[0])
        return nullptr;
    return match + 1 + strlen(name);
}

static int debug_check_failures = 0;
static void debug_check(bool ok, const std::string& message) {
    if (!ok) {
        std::cout << "DEBUG CHECK FAILED: " << message << "\n";
        debug_check_failures++;
    }
}

static std::string hex32(uint32_t value) {
    char buffer[11];
    snprintf(buffer, sizeof(buffer), "0x%08x", value);
    return buffer;
}

using namespace std;
int main(int argc, char **argv) {
    ofstream logFile, pcFile;
    ifstream programFile[1];

    // Initialize Verilators variables
    Verilated::commandArgs(argc, argv);

    if (!argv[1]) {
        cout << "Missing log file name.\n";
        exit(EXIT_FAILURE);
    }

    if (!argv[2]) {
        cout << "Missing program file name.\n";
        exit(EXIT_FAILURE);
    }

    if (!argv[3]) {
        cout << "Missing trace log file name.\n";
        exit(EXIT_FAILURE);
    }

    logFile.open (argv[1]);
    programFile[0].open (argv[2]);

    if (!logFile.is_open()) {
        cout << "Failed to open logfile: " << argv[1] << endl;
        exit(EXIT_FAILURE);
    }

    // Create an instance of our module under test
    cva5Tracer = new CVA5Tracer(programFile);
    cva5Tracer->set_log_file(&logFile);

    if (argv[4]) {
        pcFile.open (argv[4]);
    }
    if (pcFile.is_open()) {
        cva5Tracer->set_pc_file(&pcFile);
    }

    #ifdef TRACE_ON
        cva5Tracer->start_tracer(argv[3]);
    #endif
    //Self-checking tests: +selfcheck, +param=N is read by the program, +timeline logs every cycle
    //+halt_at_reset holds debug_req through reset until the first debug entry
    bool selfcheck = plusarg_value("selfcheck") != nullptr;
    bool halt_at_reset = plusarg_value("halt_at_reset") != nullptr;
    const char* param_arg = plusarg_value("param=");
    cva5Tracer->tb->test_param = param_arg ? strtoul(param_arg, nullptr, 0) : 0;
    cva5Tracer->tb->timeline = plusarg_value("timeline") != nullptr;
    cva5Tracer->tb->debug_req = halt_at_reset;
    cva5Tracer->reset();
    cout << "--------------------------------------------------------------\n";
    cout << "   Starting Simulation, logging to " << argv[1] << "\n";
    cout << "--------------------------------------------------------------\n";
    cout << flush;

    //Halt request: +halt_cycle=N raises debug_req N cycles after reset
    const char* halt_cycle_arg = plusarg_value("halt_cycle=");
    bool halt_test = halt_cycle_arg != nullptr;
    // Convert text to number if halt_test
    uint64_t halt_cycle = halt_test ? strtoull(halt_cycle_arg, nullptr, 0) : 0;

    //Expected dcsr.prv: +expect_prv=N, the privilege the program runs in when halted
    const char* expect_prv_arg = plusarg_value("expect_prv=");
    uint32_t expect_prv = expect_prv_arg ? strtoul(expect_prv_arg, nullptr, 0) : MACHINE_PRIVILEGE;

    //Expected number of debug entries: +expect_entries=N, the halt request plus any step, trigger or ebreak entries after it
    const char* expect_entries_arg = plusarg_value("expect_entries=");
    int expect_entries = expect_entries_arg ? strtol(expect_entries_arg, nullptr, 0) : 1;

    //Reference trace: +reference=pc.log from a run of the same program with no halt
    //Growable list
    vector<uint32_t> reference_pcs;
    const char* reference_arg = plusarg_value("reference=");
    if (reference_arg) {
        ifstream reference_file(reference_arg);
        if (!reference_file.is_open()) {
            cout << "Failed to open reference trace: " << reference_arg << endl;
            exit(EXIT_FAILURE);
        }
        string line;
        while (getline(reference_file, line))
            if (!line.empty())
                reference_pcs.push_back(stoul(line, nullptr, 16));
    }

    //Final registers: +regs_out=regs.txt writes x0 to x31 at termination, one hex value per line
    //+regs_ref=regs.txt from a run with no halt must then match them exactly
    const char* regs_out_arg = plusarg_value("regs_out=");
    vector<uint32_t> reference_regs;
    const char* regs_ref_arg = plusarg_value("regs_ref=");
    if (regs_ref_arg) {
        ifstream regs_ref_file(regs_ref_arg);
        if (!regs_ref_file.is_open()) {
            cout << "Failed to open reference registers: " << regs_ref_arg << endl;
            exit(EXIT_FAILURE);
        }
        string line;
        while (getline(regs_ref_file, line))
            if (!line.empty())
                reference_regs.push_back(stoul(line, nullptr, 16));
        if (reference_regs.size() != 32) {
            cout << "Reference registers " << regs_ref_arg << " has " << reference_regs.size() << " values, expected 32" << endl;
            exit(EXIT_FAILURE);
        }
    }

    uint64_t cycle = 0;
    bool was_halted = false;
    int debug_entries = 0;
    uint64_t entry_cycle = 0;
    uint32_t entry_dpc = 0;
    uint32_t entry_dcsr = 0;
    uint32_t current_dcsr = 0;
    bool rom_retired = false;
    size_t program_retired_before_rom = 0;
    bool resumed = false;
    uint32_t resume_pc = 0;
    bool dcsr_changed = false;
    uint64_t dcsr_changed_cycle = 0;
    uint32_t dcsr_changed_value = 0;
    vector<uint32_t> program_pcs;

    // Tick the clock until we are done
    while(!(cva5Tracer->has_stalled() || cva5Tracer->has_terminated())) {
        //Debug Module model: hold the halt request until the core reports it has halted
        cva5Tracer->tb->debug_req = ((halt_test && (cycle >= halt_cycle)) || halt_at_reset) && (debug_entries == 0);

        cva5Tracer->tick();
        cycle++;

        //Debug entry, captured on the rising edge of debug_halted
        bool halted = cva5Tracer->tb->debug_halted;
        //The entry_ values keep the first entry, the halt request
        if (halted && !was_halted) {
            debug_entries++;
            current_dcsr = cva5Tracer->tb->debug_dcsr;
            if (debug_entries == 1) {
                entry_cycle = cycle;
                entry_dpc = cva5Tracer->tb->debug_dpc;
                entry_dcsr = current_dcsr;
            }
        }
        //While halted, an ebreak re-entry must not save dcsr.cause or dcsr.prv again
        else if (halted && !dcsr_changed) {
            uint32_t dcsr = cva5Tracer->tb->debug_dcsr;
            if (DCSR_CAUSE(dcsr) != DCSR_CAUSE(current_dcsr) || DCSR_PRV(dcsr) != DCSR_PRV(current_dcsr)) {
                dcsr_changed = true;
                dcsr_changed_cycle = cycle;
                dcsr_changed_value = dcsr;
            }
        }
        was_halted = halted;

        //Split retired instructions into debug ROM and test program
        for (int i = 0; i < cva5Tracer->tb->NUM_RETIRE_PORTS; i++) {
            if (!cva5Tracer->tb->retire_ports_valid[i])
                continue;
            uint32_t pc = cva5Tracer->tb->retire_ports_pc[i];
            if (pc >= DEBUG_HALT_ADDR) {
                if (!rom_retired)
                    program_retired_before_rom = program_pcs.size();
                rom_retired = true;
            }
            else {
                if (rom_retired && !resumed) {
                    resumed = true;
                    resume_pc = pc;
                }
                program_pcs.push_back(pc);
            }
        }
    }

    cout << "--------------------------------------------------------------\n";
    cout << "   Simulation Completed\n";
    cout << "--------------------------------------------------------------\n";

    cout << "DEBUG: " << cycle << " cycles, " << program_pcs.size() << " program instructions retired\n";

    if (selfcheck) {
        cout << "DEBUG: " << debug_entries << " debug entries\n";
        if (cva5Tracer->has_terminated())
            cout << "DEBUG: terminated\n";
    }

    if (halt_test) {
        debug_check(debug_entries == expect_entries,
            "expected " + to_string(expect_entries) + " debug entries, saw " + to_string(debug_entries));
        if (debug_entries >= 1) {
            cout << "DEBUG: halt requested at cycle " << halt_cycle << ", halted at cycle " << entry_cycle
                 << ", dpc " << hex32(entry_dpc) << ", dcsr " << hex32(entry_dcsr) << "\n";
            debug_check(DCSR_CAUSE(entry_dcsr) == DBG_CAUSE_HALTREQ,
                "dcsr.cause is " + to_string(DCSR_CAUSE(entry_dcsr)) + ", expected 3, halt request");
            debug_check(DCSR_PRV(entry_dcsr) == expect_prv,
                "dcsr.prv is " + to_string(DCSR_PRV(entry_dcsr)) + ", expected " + to_string(expect_prv));
            debug_check(!dcsr_changed, "dcsr changed to " + hex32(dcsr_changed_value) + " at cycle "
                + to_string(dcsr_changed_cycle) + " while halted, entry dcsr was " + hex32(current_dcsr));
            debug_check(rom_retired, "no debug ROM instruction retired");
            debug_check(resumed, "no program instruction retired after the debug ROM");
            if (resumed)
                debug_check(resume_pc == entry_dpc, "resumed at " + hex32(resume_pc) + ", but dpc was " + hex32(entry_dpc));
            if (!reference_pcs.empty() && rom_retired) {
                bool in_range = program_retired_before_rom < reference_pcs.size();
                debug_check(in_range, "halted after the reference program had already finished");
                if (in_range)
                    debug_check(entry_dpc == reference_pcs[program_retired_before_rom],
                        "dpc " + hex32(entry_dpc) + " is not the next program PC " + hex32(reference_pcs[program_retired_before_rom])
                        + ", after " + to_string(program_retired_before_rom) + " program instructions");
            }
        }
    }

    //With the ROM removed, the program must retire exactly the reference trace: nothing skipped, nothing run twice
    if (!reference_pcs.empty()) {
        size_t mismatch = 0;
        while (mismatch < program_pcs.size() && mismatch < reference_pcs.size() && program_pcs[mismatch] == reference_pcs[mismatch])
            mismatch++;
        bool same = mismatch == program_pcs.size() && mismatch == reference_pcs.size();
        if (!same) {
            string got = mismatch < program_pcs.size() ? hex32(program_pcs[mismatch]) : "end of trace";
            string expected = mismatch < reference_pcs.size() ? hex32(reference_pcs[mismatch]) : "end of trace";
            debug_check(false, "program trace differs from reference at instruction " + to_string(mismatch)
                + ": got " + got + ", expected " + expected);
        }
    }

    //Registers a halt lost or wrote twice show up here even when the PC trace matches
    if (regs_out_arg) {
        ofstream regs_out_file(regs_out_arg);
        for (int i = 0; i < 32; i++)
            regs_out_file << hex32(cva5Tracer->tb->arch_registers[i]) << "\n";
    }
    if (!reference_regs.empty()) {
        for (int i = 0; i < 32; i++) {
            uint32_t value = cva5Tracer->tb->arch_registers[i];
            if (value != reference_regs[i]) {
                debug_check(false, "final x" + to_string(i) + " is " + hex32(value) + ", expected " + hex32(reference_regs[i])
                    + " from the reference registers");
                break;
            }
        }
    }

    logFile.close();
    programFile[0].close();
    pcFile.close();

    delete cva5Tracer;

    exit(debug_check_failures ? EXIT_FAILURE : EXIT_SUCCESS);
}
