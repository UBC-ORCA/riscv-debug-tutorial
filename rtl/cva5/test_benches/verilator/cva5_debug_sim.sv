/*
 * Copyright © 2017 Eric Matthews, Chris Keilbart, Lesley Shannon
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 * Initial code developed under the supervision of Dr. Lesley Shannon,
 * Reconfigurable Computing Lab, Simon Fraser University.
 *
 * Author(s):
 *             Eric Matthews <ematthew@sfu.ca>
 */

module cva5_debug_sim

    import cva5_config::*;
    import riscv_types::*;
    import cva5_types::*;
    import csr_types::*;

    (
        input logic clk,
        input logic rst,

        //DDR AXI
        output logic [31:0]ddr_axi_araddr,
        output logic [1:0]ddr_axi_arburst,
        output logic [3:0]ddr_axi_arcache,
        output logic [5:0]ddr_axi_arid,
        output logic [7:0]ddr_axi_arlen,
        output logic [0:0]ddr_axi_arlock,
        output logic [2:0]ddr_axi_arprot,
        output logic [3:0]ddr_axi_arqos,
        input logic ddr_axi_arready,
        output logic [3:0]ddr_axi_arregion,
        output logic [2:0]ddr_axi_arsize,
        output logic ddr_axi_arvalid,
        output logic [31:0]ddr_axi_awaddr,
        output logic [1:0]ddr_axi_awburst,
        output logic [3:0]ddr_axi_awcache,
        output logic [5:0]ddr_axi_awid,
        output logic [7:0]ddr_axi_awlen,
        output logic [0:0]ddr_axi_awlock,
        output logic [2:0]ddr_axi_awprot,
        output logic [3:0]ddr_axi_awqos,
        input logic ddr_axi_awready,
        output logic [3:0]ddr_axi_awregion,
        output logic [2:0]ddr_axi_awsize,
        output logic ddr_axi_awvalid,
        output logic [5:0]ddr_axi_bid,
        output logic ddr_axi_bready,
        input logic [1:0]ddr_axi_bresp,
        input logic ddr_axi_bvalid,
        input logic [31:0]ddr_axi_rdata,
        input logic [5:0]ddr_axi_rid,
        input logic ddr_axi_rlast,
        output logic ddr_axi_rready,
        input logic [1:0]ddr_axi_rresp,
        input logic ddr_axi_rvalid,
        output logic [31:0]ddr_axi_wdata,
        output logic ddr_axi_wlast,
        input logic ddr_axi_wready,
        output logic [3:0]ddr_axi_wstrb,
        output logic ddr_axi_wvalid,
        output logic [5:0]ddr_axi_wid,

        //Local Memory
        output logic [29:0] instruction_bram_addr,
        output logic instruction_bram_en,
        output logic [3:0] instruction_bram_be,
        output logic [31:0] instruction_bram_data_in,
        input logic [31:0] instruction_bram_data_out,

        output logic [29:0] data_bram_addr,
        output logic data_bram_en,
        output logic [3:0] data_bram_be,
        output logic [31:0] data_bram_data_in,
        input logic [31:0] data_bram_data_out,

        //Used by verilator
        output logic write_uart,
        output logic [7:0] uart_byte,

        //Trace Interface
        output integer NUM_RETIRE_PORTS,
        output logic [31:0] retire_ports_instruction [RETIRE_PORTS],
        output logic [31:0] retire_ports_pc [RETIRE_PORTS],
        output logic retire_ports_valid [RETIRE_PORTS],
        output logic store_queue_empty,

        //Debug
        input logic debug_req,
        input logic [31:0] test_param,
        input logic timeline,
        output logic debug_halted,
        output logic [31:0] debug_dpc,
        output logic [31:0] debug_dcsr,

        //Final register check
        output logic [31:0] arch_registers [32]
    );

    //Peripheral busses
    local_memory_interface instruction_bram();
    local_memory_interface data_bram();
    axi_interface m_axi();
    avalon_interface m_avalon();
    wishbone_interface dwishbone();
    wishbone_interface iwishbone();

    //Primary memory busses
    axi_interface axi();
    mem_interface mem[0:0]();

    //Additional CPU signals
    interrupt_t s_interrupt;
    interrupt_t m_interrupt;
    logic[63:0] mtime;

    ////////////////////////////////////////////////////
    //Debug simulation config
    //Same as EXAMPLE_CONFIG, with the debug ROM moved into simulated memory
    //Fetch only reaches simulated memory between 0x80000000 and 0x8FFFFFFF, the ICACHE_ADDR range
    function automatic cpu_config_t debug_sim_config();
        cpu_config_t cfg;
        cfg = EXAMPLE_CONFIG;
        cfg.DEBUG.HALT_ADDR = 32'h80001000;
        cfg.DEBUG.EXCEPTION_ADDR = 32'h80001008;
        return cfg;
    endfunction

    localparam cpu_config_t DEBUG_SIM_CONFIG = debug_sim_config();

    //Halt request from the C++ harness or from the test program
    logic core_debug_req;

    ////////////////////////////////////////////////////
    //CPU instantiation and mapping
    cva5 #(.CONFIG(DEBUG_SIM_CONFIG)) cpu(.mem(mem[0]), .debug_req(core_debug_req), .*);
    axi_adapter #(.NUM_CORES(1)) arb(.mems(mem), .axi(axi), .*);

    //Local memory port mapping
    assign instruction_bram_addr = instruction_bram.addr;
    assign instruction_bram_en = instruction_bram.en;
    assign instruction_bram_be = instruction_bram.be;
    assign instruction_bram_data_in = instruction_bram.data_in;
    assign instruction_bram.data_out = instruction_bram_data_out;

    assign data_bram_addr = data_bram.addr;
    assign data_bram_en = data_bram.en;
    assign data_bram_be = data_bram.be;
    assign data_bram_data_in = data_bram.data_in;
    assign data_bram.data_out = data_bram_data_out;

    //Main memory port mapping
    assign ddr_axi_araddr = axi.araddr;
    assign ddr_axi_arburst = axi.arburst;
    assign ddr_axi_arcache = axi.arcache;
    assign ddr_axi_arid = axi.arid;
    assign ddr_axi_arlen = axi.arlen;
    assign axi.arready = ddr_axi_arready;
    assign ddr_axi_arsize = axi.arsize;
    assign ddr_axi_arvalid = axi.arvalid;

    assign ddr_axi_awaddr = axi.awaddr;
    assign ddr_axi_awburst = axi.awburst;
    assign ddr_axi_awcache = axi.awcache;
    assign ddr_axi_awid = axi.awid;
    assign ddr_axi_awlen =  axi.awlen;
    assign axi.awready = ddr_axi_awready;
    assign ddr_axi_awvalid = axi.awvalid;
    
    assign axi.bid = ddr_axi_bid;
    assign ddr_axi_bready = axi.bready;
    assign axi.bresp = ddr_axi_bresp;
    assign axi.bvalid = ddr_axi_bvalid;

    assign axi.rdata = ddr_axi_rdata;
    assign axi.rid = ddr_axi_rid;
    assign axi.rlast = ddr_axi_rlast;
    assign ddr_axi_rready = axi.rready;
    assign axi.rresp = ddr_axi_rresp;
    assign axi.rvalid = ddr_axi_rvalid;

    assign ddr_axi_wdata = axi.wdata;
    assign ddr_axi_wlast = axi.wlast;
    assign axi.wready = ddr_axi_wready;
    assign ddr_axi_wstrb = axi.wstrb;
    assign ddr_axi_wvalid = axi.wvalid;

    //Other CPU signals
    assign s_interrupt = '{default: 0};
    assign m_interrupt = '{external : test_irq, default: 0};

    always_ff @(posedge clk) begin
        if (rst)
            mtime <= '0;
        else
            mtime <= mtime + 1;
    end

    ////////////////////////////////////////////////////
    //Test control registers on the peripheral bus, so a program times its own events
    //0x60000010 halt request, 0x60000014 machine external interrupt, 0x6000001C both on the same edge
    //  bits 15:0 delay in cycles, bits 23:16 pulse length, 0 holds until debug_halted or an interrupt clear
    //0x60000018 clears the interrupt, 0x60000020 reads +param
    logic test_control_addr;
    logic test_param_read;
    logic [31:0] test_awaddr;
    logic test_write;
    logic test_req_write;
    logic test_irq_write;
    logic test_req;
    logic test_req_armed;
    logic test_irq;
    logic test_irq_armed;
    logic [15:0] test_req_delay;
    logic [15:0] test_irq_delay;
    logic [7:0] test_req_length;
    logic [7:0] test_irq_length;
    logic [7:0] test_req_count;
    logic [7:0] test_irq_count;

    assign core_debug_req = debug_req | test_req;
    assign test_control_addr = test_awaddr[5:4] != 0;
    assign test_write = m_axi.wvalid & m_axi.wready & test_control_addr;
    assign test_req_write = test_write & (test_awaddr[5:0] inside {6'h10, 6'h1C});
    assign test_irq_write = test_write & (test_awaddr[5:0] inside {6'h14, 6'h1C});

    always_ff @(posedge clk) begin
        if (m_axi.awvalid & m_axi.awready)
            test_awaddr <= m_axi.awaddr;
        if (m_axi.arvalid & m_axi.arready)
            test_param_read <= m_axi.araddr[5:0] == 6'h20;

        if (test_req_write) begin
            test_req_armed <= 1;
            test_req_delay <= m_axi.wdata[15:0];
            test_req_length <= m_axi.wdata[23:16];
        end
        else if (test_req_armed) begin
            test_req_delay <= test_req_delay - 1;
            if (test_req_delay == 0) begin
                test_req_armed <= 0;
                test_req <= 1;
                test_req_count <= test_req_length;
            end
        end
        else if (test_req) begin
            test_req_count <= test_req_count - 1;
            if (test_req_length == 0 ? debug_halted : test_req_count == 1)
                test_req <= 0;
        end

        if (test_irq_write) begin
            test_irq_armed <= 1;
            test_irq_delay <= m_axi.wdata[15:0];
            test_irq_length <= m_axi.wdata[23:16];
        end
        else if (test_write & test_awaddr[5:0] == 6'h18) begin
            test_irq_armed <= 0;
            test_irq <= 0;
        end
        else if (test_irq_armed) begin
            test_irq_delay <= test_irq_delay - 1;
            if (test_irq_delay == 0) begin
                test_irq_armed <= 0;
                test_irq <= 1;
                test_irq_count <= test_irq_length;
            end
        end
        else if (test_irq & test_irq_length != 0) begin
            test_irq_count <= test_irq_count - 1;
            if (test_irq_count == 1)
                test_irq <= 0;
        end

        if (rst) begin
            test_awaddr <= 0;
            test_param_read <= 0;
            test_req <= 0;
            test_req_armed <= 0;
            test_irq <= 0;
            test_irq_armed <= 0;
        end
    end

    //Simulate a UART on the peripheral AXI bus
    //Write channels
    always_ff @(posedge clk) begin
        if (rst) begin
            m_axi.awready <= 1;
            m_axi.wready <= 0;
            m_axi.bvalid <= 0;
            write_uart <= 0;
        end
        else begin
            write_uart <= 0;
            if (m_axi.awvalid & m_axi.awready) begin
                m_axi.awready <= 0;
                m_axi.wready <= 1;
            end
            else if (m_axi.wvalid & m_axi.wready) begin
                m_axi.wready <= 0;
                m_axi.bvalid <= 1;
                write_uart <= ~test_control_addr;
            end
            else if (m_axi.bvalid & m_axi.bready) begin
                m_axi.bvalid <= 0;
                m_axi.awready <= 1;
            end
        end
        uart_byte <= m_axi.wdata[7:0];
    end

    //Read channels
    assign m_axi.rdata = test_param_read ? test_param : 32'hFFFFFF21;
    always_ff @(posedge clk) begin
        if (rst) begin
            m_axi.arready <= 1;
            m_axi.rvalid <= 0;
        end
        else begin
            if (m_axi.arvalid & m_axi.arready) begin
                m_axi.arready <= 0;
                m_axi.rvalid <= 1;
            end
            else if (m_axi.rvalid & m_axi.rready) begin
                m_axi.rvalid <= 0;
                m_axi.arready <= 1;
            end
        end
    end

    ////////////////////////////////////////////////////
    //Performs the lookups to provide the speculative architectural register file with
    //standard register names for simulation purposes
    logic [31:0][31:0] sim_registers_unamed_groups[DEBUG_SIM_CONFIG.NUM_WB_GROUPS];
    logic [31:0][31:0] sim_registers_unamed;

    simulation_named_regfile sim_register;
    typedef struct packed{
        phys_addr_t phys_addr;
        logic [$clog2(DEBUG_SIM_CONFIG.NUM_WB_GROUPS)-1:0] wb_group;
    } spec_table_t;
    spec_table_t translation [32];
    genvar i, j;
    generate  for (i = 0; i < 32; i++) begin : gen_reg_file_sim
        for (j = 0; j < DEBUG_SIM_CONFIG.NUM_WB_GROUPS; j++) begin
            if (FPGA_VENDOR == XILINX) begin
                assign translation[i] = cpu.renamer_block.spec_table_ram.xilinx_gen.ram[i];
                assign sim_registers_unamed_groups[j][i] = 
                cpu.register_file_block.register_file_gen[j].register_file_bank.xilinx_gen.ram[translation[i].phys_addr];
            end else if (FPGA_VENDOR == INTEL) begin
                assign translation[i] = cpu.renamer_block.spec_table_ram.intel_gen.lutrams[0].write_port.ram[i];
                assign sim_registers_unamed_groups[j][i] = 
                cpu.register_file_block.register_file_gen[j].register_file_bank.intel_gen.lutrams[0].write_port.ram[translation[i].phys_addr];
            end
        end
        assign sim_registers_unamed[31-i] = sim_registers_unamed_groups[translation[i].wb_group][i];
        assign arch_registers[i] = sim_registers_unamed[31-i];
    end
    endgenerate

    //FPU
    logic [31:0][FLEN-1:0] fp_sim_registers_unamed_groups[2];
    logic [31:0][FLEN-1:0] fp_sim_registers_unamed;
    fp_simulation_named_regfile fp_sim_register;
    typedef struct packed{
        phys_addr_t fp_phys_addr;
        logic fp_wb_group;
    } fp_spec_table_t;
    fp_spec_table_t fp_translation [32];

    generate if (DEBUG_SIM_CONFIG.INCLUDE_UNIT.FPU) begin : gen_fp_reg_file_sim
        for (i = 0; i < 32; i++) begin
            for (j = 0; j < 2; j++) begin
                if (FPGA_VENDOR == XILINX) begin
                    assign fp_translation[i] = cpu.gen_fpu.fp_renamer_block.spec_table_ram.xilinx_gen.ram[i];
                    assign fp_sim_registers_unamed_groups[j][i] = cpu.gen_fpu.fp_register_file_block.register_file_gen[j].register_file_bank.xilinx_gen.ram[fp_translation[i].fp_phys_addr];
                end else if (FPGA_VENDOR == INTEL) begin
                    assign fp_translation[i] = cpu.gen_fpu.fp_renamer_block.spec_table_ram.intel_gen.lutrams[0].write_port.ram[i];
                    assign fp_sim_registers_unamed_groups[j][i] = cpu.gen_fpu.fp_register_file_block.register_file_gen[j].register_file_bank.intel_gen.lutrams[0].write_port.ram[fp_translation[i].fp_phys_addr];
                end
            end
            assign fp_sim_registers_unamed[31-i] = fp_sim_registers_unamed_groups[fp_translation[i].fp_wb_group][i];
        end
    end
    endgenerate

    ////////////////////////////////////////////////////
    //Trace Interface
    assign NUM_RETIRE_PORTS = RETIRE_PORTS;
    generate for (genvar i = 0; i < RETIRE_PORTS; i++) begin
        assign retire_ports_pc[i] = cpu.id_block.pc_table.ram[cpu.retire_ids[i]];
        assign retire_ports_instruction[i] = cpu.id_block.instruction_table.ram[cpu.retire_ids[i]];
        assign retire_ports_valid[i] = cpu.retire_port_valid[i];
    end endgenerate

    assign store_queue_empty = ~cpu.load_store_status.outstanding_store;

    ////////////////////////////////////////////////////
    //Debug CSRs, read by the C++ checks on debug entry
    assign debug_dpc = cpu.dpc;
    assign debug_dcsr = cpu.gen_csrs.csr_unit_block.dcsr;

    ////////////////////////////////////////////////////
    //Debug properties, checked every cycle of every run
    //Each check compares this cycle with the previous one
    `define GC cpu.gc_unit_block
    `define CSR cpu.gen_csrs.csr_unit_block
    //gc_state encodings
    localparam ST_IDLE = 3;
    localparam ST_WAIT_NO_EXCEPTION = 5;
    localparam ST_DBG_TAKEN = 6;
    localparam ST_PRE_ISSUE_FLUSH = 7;

    typedef struct packed {
        logic [3:0] state;
        logic debug_mode;
        logic debug_taken;
        logic dret;
        logic req;
        logic irq;
        logic trigger;
        logic ebreak;
        logic step;
        logic exception;
        logic csr_write;
        logic [1:0] prv;
        logic [31:0] dcsr;
        logic [31:0] dpc;
        logic [31:0] mepc;
        logic [31:0] mcause;
        logic [31:0] mtval;
        logic [31:0] mstatus;
    } debug_sample_t;
    debug_sample_t now;
    debug_sample_t prev;
    logic prev_valid;
    logic after_dret;
    logic [31:0] after_dret_pc;
    logic [7:0] step_count;
    logic [3:0] next_state;
    logic pre_issue_exception;

    assign next_state = 4'(`GC.next_state);
    assign pre_issue_exception = `GC.exception_valid[PRE_ISSUE_EXCEPTION];
    assign now = '{
        state : 4'(`GC.state),
        debug_mode : cpu.debug_mode,
        debug_taken : cpu.debug_taken,
        dret : cpu.dret,
        req : core_debug_req,
        irq : `CSR.mip.meip,
        trigger : `GC.trigger_match,
        ebreak : `GC.ebreak_to_debug,
        step : `GC.do_single_step_d,
        exception : `GC.gc.exception.valid,
        csr_write : `CSR.mwrite | `CSR.swrite | `CSR.commit,
        prv : `CSR.privilege_level,
        dcsr : `CSR.dcsr,
        dpc : cpu.dpc,
        mepc : `CSR.mepc,
        mcause : `CSR.mcause,
        mtval : `CSR.mtval,
        mstatus : `CSR.mstatus
    };

    always_ff @(posedge clk) begin
        prev <= now;
        prev_valid <= ~rst;
        if (~rst & prev_valid) begin
            //DBG-FV-01
            if (now.debug_mode & ~prev.debug_mode & prev.state != ST_DBG_TAKEN) $error("a_fv01_rise");
            if (~now.debug_mode & prev.debug_mode & ~prev.dret) $error("a_fv01_fall");
            //DBG-FV-02
            if (now.debug_mode & prev.debug_mode & ~prev.csr_write & {now.mepc, now.mcause, now.mtval, now.mstatus} != {prev.mepc, prev.mcause, prev.mtval, prev.mstatus}) $error("a_fv02_trap_csrs");
            //DBG-FV-03
            if (now.dpc != prev.dpc & ~(prev.debug_taken & ~prev.debug_mode) & ~(prev.debug_mode & prev.csr_write)) $error("a_fv03_dpc");
            //DBG-FV-04, DBG-DMODE-07
            if ((prev.state == ST_DBG_TAKEN) != (`GC.gc_pc == DEBUG_SIM_CONFIG.DEBUG.HALT_ADDR & prev.state == ST_DBG_TAKEN)) $error("a_fv04_halt_addr");
            //DBG-DMODE-06
            if (prev.exception & prev.debug_mode & now.state != ST_DBG_TAKEN & prev.state != ST_DBG_TAKEN & `GC.gc_pc != DEBUG_SIM_CONFIG.DEBUG.EXCEPTION_ADDR) $error("a_exception_addr");
            //DBG-PRIV-01
            if (prev.debug_taken & ~prev.debug_mode & (now.prv != MACHINE_PRIVILEGE | now.dcsr[1:0] != prev.prv)) $error("a_entry_privilege");
            //DBG-PRIV-02
            if (prev.dret & now.prv != prev.dcsr[1:0]) $error("a_dret_privilege");
            //DBG-PRIO-01, for every combination a run reaches
            if (prev.debug_taken & ~prev.debug_mode & now.dcsr[8:6] != (prev.trigger ? 3'd2 : prev.ebreak ? 3'd1 : prev.req ? 3'd3 : 3'd4)) $error("a_cause_priority");
            if (prev.debug_taken & ~prev.debug_mode & ~(prev.trigger | prev.ebreak | prev.req | prev.step)) $error("a_entry_without_cause");
        end
        if (~rst) begin
            //DBG-DRET-01
            if (now.dret & ~now.debug_mode) $error("a_dret_outside_debug");
            //DBG-STEP-04
            if (now.dret & `GC.do_single_step_q) $error("a_step_flag_clear_at_dret");
            //DBG-DMODE-02, DBG-STEP-13
            if (cpu.interrupt_taken & (now.debug_mode | now.dcsr[2])) $error("a_no_interrupt");
            //DBG-HALT-05
            if (cpu.interrupt_taken & now.req) $error("a_halt_beats_interrupt");
            //DBG-DMODE-05
            if (`CSR.trap_valid & now.debug_mode) $error("a_no_trap_in_debug");
            //DBG-TRIG-10
            if (now.trigger & ~cpu.issue.stage_valid) $error("a_trigger_needs_valid");
            if (cpu.instruction_issued & now.trigger & ~now.debug_mode) $error("a_trigger_target_issued");
            //DBG-FV-05, DBG-STEP-01, DBG-STEP-02, DBG-STEP-03
            if (now.debug_taken & ~now.debug_mode & now.dcsr[2] & ~now.trigger & ~now.ebreak & ~now.req & step_count + 8'(pre_issue_exception) != 1) $error("a_one_instruction_per_step");
            if (now.dcsr[2] & ~now.debug_mode & step_count > 1) $error("a_step_issue_count");
            //DBG-DRET-02, DBG-DRET-03
            if (after_dret & cpu.instruction_issued & (now.debug_mode | cpu.issue.pc != after_dret_pc)) $error("a_first_issue_after_dret");
        end

        if (rst | now.debug_mode)
            step_count <= 0;
        else
            step_count <= step_count + 8'(1'(cpu.instruction_issued | pre_issue_exception));

        if (rst | cpu.instruction_issued | now.exception | cpu.interrupt_taken | now.debug_taken)
            after_dret <= 0;
        if (now.dret & ~rst) begin
            after_dret <= 1;
            after_dret_pc <= now.dpc;
        end
    end

    ////////////////////////////////////////////////////
    //Coverage, each point is printed the first time it is hit
    logic [31:0] cover_seen;
    logic [8:0] req_state_seen;
    logic [31:0] entry_seen;
    logic [4:0] entry_index;
    assign entry_index = {prev.trigger ? 3'd2 : prev.ebreak ? 3'd1 : prev.req ? 3'd3 : 3'd4, prev.prv};

    task automatic cover_point(input int index, input logic hit, input string name);
        if (hit & ~cover_seen[index]) begin
            cover_seen[index] <= 1;
            $display("COVER %s", name);
        end
    endtask

    always_ff @(posedge clk) begin
        if (rst) begin
            cover_seen <= 0;
            entry_seen <= 0;
        end
        else if (prev_valid) begin
            if (prev.debug_taken & ~prev.debug_mode & ~entry_seen[entry_index]) begin
                entry_seen[entry_index] <= 1;
                $display("COVER entry_cause_%0d_prv_%0d", entry_index[4:2], entry_index[1:0]);
            end
            cover_point(0, prev.debug_taken & ~prev.debug_mode & prev.trigger & prev.ebreak, "pair_trigger_ebreak");
            cover_point(1, prev.debug_taken & ~prev.debug_mode & prev.trigger & prev.req, "pair_trigger_halt");
            cover_point(2, prev.debug_taken & ~prev.debug_mode & prev.trigger & prev.step, "pair_trigger_step");
            cover_point(3, prev.debug_taken & ~prev.debug_mode & prev.ebreak & prev.req, "pair_ebreak_halt");
            cover_point(4, prev.debug_taken & ~prev.debug_mode & prev.ebreak & prev.step, "pair_ebreak_step");
            cover_point(5, prev.debug_taken & ~prev.debug_mode & prev.req & prev.step, "pair_halt_step");
            cover_point(6, now.irq & ~prev.irq & now.req & ~prev.req & ~now.debug_mode, "irq_and_debug_req_same_edge");
            cover_point(7, now.debug_taken & ~now.debug_mode & now.irq, "irq_and_debug_req");
            cover_point(8, now.debug_mode & now.irq, "irq_in_debug");
            cover_point(9, prev.req & ~now.req & now.state == ST_WAIT_NO_EXCEPTION & ~now.debug_mode, "debug_req_drop_in_wait");
            cover_point(10, prev.req & ~now.req & now.state == ST_IDLE & ~now.debug_mode, "debug_req_lost_in_idle");
            cover_point(11, now.debug_taken & now.debug_mode, "ebreak_in_debug");
            cover_point(12, now.exception & now.debug_mode & ~now.ebreak, "exception_in_debug");
            cover_point(13, now.state == ST_WAIT_NO_EXCEPTION & now.exception & ~now.ebreak & now.req, "halt_with_exception");
            cover_point(15, now.state == ST_WAIT_NO_EXCEPTION & `GC.possible_exception & now.req, "halt_waits_for_drain");
            cover_point(16, now.state == ST_WAIT_NO_EXCEPTION & cpu.branch_flush & now.req, "halt_with_mispredict");
        end
        prev_req <= rst ? 1'b0 : core_debug_req;
    end
    //Also covers the reset states, so it does not wait for prev_valid
    logic prev_req;
    always_ff @(posedge clk) begin
        if (rst)
            req_state_seen <= 0;
        else if (core_debug_req & ~prev_req & ~now.debug_mode & ~req_state_seen[now.state]) begin
            req_state_seen[now.state] <= 1;
            $display("COVER debug_req_in_state_%0d", now.state);
        end
    end

    ////////////////////////////////////////////////////
    //Cycle by cycle log for the timing items, +timeline
    int timeline_cycle;
    always_ff @(posedge clk) begin
        timeline_cycle <= rst ? 0 : timeline_cycle + 1;
        if (timeline & ~rst)
            $display("TL %0d state=%0d next=%0d req=%b hold=%b possible=%b issue_pc=%h valid=%b issued=%b exc=%b ebreak=%b trig=%b taken=%b mode=%b dret=%b override=%b gc_pc=%h fetch_pc=%h dpc=%h dcsr=%h prv=%0d",
                timeline_cycle, now.state, next_state, core_debug_req, `GC.gc_issue_hold, `GC.possible_exception, cpu.issue.pc, cpu.issue.stage_valid, cpu.instruction_issued,
                now.exception, now.ebreak, now.trigger, now.debug_taken, now.debug_mode, now.dret, `GC.gc_pc_override, `GC.gc_pc, cpu.fetch_block.pc, now.dpc, now.dcsr, now.prv);
    end

endmodule
