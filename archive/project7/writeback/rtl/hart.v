`default_nettype none

module hart #(
    parameter RESET_ADDR = 32'h00000000
) (
    input  wire        i_clk,
    input  wire        i_rst,
    // Instruction Memory Interface
    input  wire        i_imem_ready,
    output wire [31:0] o_imem_raddr,
    output wire        o_imem_ren,
    input  wire        i_imem_valid,
    input  wire [31:0] i_imem_rdata,
    // Data Memory Interface
    input  wire        i_dmem_ready,
    output wire [31:0] o_dmem_addr,
    output wire        o_dmem_ren,
    output wire        o_dmem_wen,
    output wire [31:0] o_dmem_wdata,
    output wire [ 3:0] o_dmem_mask,
    input  wire        i_dmem_valid,
    input  wire [31:0] i_dmem_rdata,
    // Retire (WB snapshot)
    output wire        o_retire_valid,
    output wire [31:0] o_retire_inst,
    output wire        o_retire_trap,
    output wire        o_retire_halt,
    output wire [ 4:0] o_retire_rs1_raddr,
    output wire [31:0] o_retire_rs1_rdata,
    output wire [ 4:0] o_retire_rs2_raddr,
    output wire [31:0] o_retire_rs2_rdata,
    output wire [ 4:0] o_retire_rd_waddr,
    output wire [31:0] o_retire_rd_wdata,
    output wire [31:0] o_retire_dmem_addr,
    output wire [ 3:0] o_retire_dmem_mask,
    output wire        o_retire_dmem_ren,
    output wire        o_retire_dmem_wen,
    output wire [31:0] o_retire_dmem_rdata,
    output wire [31:0] o_retire_dmem_wdata,
    output wire [31:0] o_retire_pc,
    output wire [31:0] o_retire_next_pc,
    output reg  o_stat_read_bytes,
    output reg  o_stat_write_bytes
`ifdef RISCV_FORMAL
    ,`RVFI_OUTPUTS
`endif
);
    // =================== PC and IF ===================
    reg  [31:0] pc;
    wire [31:0] if_pc_plus_4;

    // ---------- Forward declarations (to satisfy strict compilers) ----------
    // IF/ID control wires used before their drivers are elaborated
    wire pc_en_lu;
    wire if_id_en_lu;
    wire id_ex_flush_lu;
    wire if_id_flush_br;
    wire id_ex_flush_br;
    wire id_ex_flush_stall;  // NEW: flush when IF/ID is stalled
    wire if_id_en;
    wire if_id_flush;
    wire id_ex_flush;
    assign id_ex_flush = id_ex_flush_lu | id_ex_flush_br | id_ex_flush_stall;  // MODIFIED: added id_ex_flush_stall

    // Values needed early (forwarding taps)
    wire [31:0] exmem_alu_res;
    wire [31:0] wb_data;

    // =================== Cache Interface Wires ===================
    // Instruction Cache signals
    wire        icache_busy;
    wire [31:0] icache_res_rdata;
    wire [31:0] icache_mem_addr;
    wire        icache_mem_ren;
    wire        icache_mem_wen;
    wire [31:0] icache_mem_wdata;
    
    // Data Cache signals
    wire        dcache_busy;
    wire [31:0] dcache_res_rdata;
    wire [31:0] dcache_mem_addr;
    wire        dcache_mem_ren;
    wire        dcache_mem_wen;
    wire [31:0] dcache_mem_wdata;

    // =================== IF/ID bundle ===================
    localparam IFID_W = 32+32+32+1;
    wire [IFID_W-1:0] if_id_din, if_id_dout;
    wire [31:0]       ifid_instr, ifid_pc, ifid_pc4;
    wire              ifid_valid;

    assign { ifid_instr, ifid_pc, ifid_pc4, ifid_valid } = if_id_dout;

    // =================== ID ===================
    wire [ 4:0] id_rs1_addr, id_rs2_addr, id_rd_addr;
    wire [31:0] id_rs1_data, id_rs2_data, id_imm;
    wire [ 3:0] id_alu_op;
    wire [ 1:0] id_alu_src_a;
    wire        id_alu_src_b;
    wire        id_reg_write, id_mem_read, id_mem_write;
    wire [ 1:0] id_mem_to_reg, id_mem_size;
    wire        id_mem_unsigned, id_branch, id_jump;
    wire        id_illegal_inst, id_is_ebreak;
    wire [ 2:0] id_funct3;
    wire        id_uses_rs1, id_uses_rs2;

    assign id_funct3 = ifid_instr[14:12];

    // =================== ID/EX ===================
    // {rs1_val, rs2_val, imm, rd, alu_op, alu_src_a, alu_src_b,
    //  branch, jump, funct3, pc, pc_plus4,
    //  reg_write, mem_read, mem_write, mem_to_reg, mem_size, mem_unsigned,
    //  is_ebreak, instr, rs1_addr, rs2_addr, illegal, valid}
    localparam IDEX_W = (32+32+32) +5 +4 +2 +1 +1 +1 +3 +32 +32
                      + (1+1+1) +2 +2 +1 +1 +32 +5 +5 +1 +1;
    wire [IDEX_W-1:0] id_ex_din, id_ex_dout;

    wire [31:0] idex_rs1_val, idex_rs2_val, idex_imm;
    wire [ 4:0] idex_rd;
    wire [ 3:0] idex_alu_op;
    wire [ 1:0] idex_alu_src_a;
    wire        idex_alu_src_b;
    wire        idex_branch, idex_jump;
    wire [ 2:0] idex_funct3;
    wire [31:0] idex_pc, idex_pc4;
    wire        idex_reg_write, idex_mem_read, idex_mem_write;
    wire [ 1:0] idex_mem_to_reg, idex_mem_size;
    wire        idex_mem_unsigned, idex_is_ebreak;
    wire [31:0] idex_instr;
    wire [ 4:0] idex_rs1_addr, idex_rs2_addr;
    wire        idex_illegal, idex_valid;

    assign { idex_rs1_val, idex_rs2_val, idex_imm, idex_rd,
             idex_alu_op, idex_alu_src_a, idex_alu_src_b,
             idex_branch, idex_jump, idex_funct3,
             idex_pc, idex_pc4,
             idex_reg_write, idex_mem_read, idex_mem_write,
             idex_mem_to_reg, idex_mem_size, idex_mem_unsigned,
             idex_is_ebreak, idex_instr,
             idex_rs1_addr, idex_rs2_addr, idex_illegal, idex_valid } = id_ex_dout;

    // =================== EX outputs ===================
    wire [31:0] ex_alu_result, ex_next_pc;
    wire        ex_branch_taken;
    wire [31:0] rs1_ex_raw = idex_rs1_val;
    wire [31:0] rs2_ex_raw = idex_rs2_val;

    // Forwarding operands to ALU and store
    wire [1:0] fwd_sel_a, fwd_sel_b, fwd_sel_rs2;

    wire [31:0] fwd_from_exmem = exmem_alu_res; // ALU result from EX/MEM
    wire [31:0] fwd_from_memwb = wb_data;       // final WB value

    wire [31:0] rs1_ex = (fwd_sel_a == 2'b01) ? fwd_from_exmem :
                         (fwd_sel_a == 2'b10) ? fwd_from_memwb : rs1_ex_raw;

    wire [31:0] rs2_ex = (fwd_sel_b == 2'b01) ? fwd_from_exmem :
                         (fwd_sel_b == 2'b10) ? fwd_from_memwb : rs2_ex_raw;

    wire [31:0] rs2_for_store = (fwd_sel_rs2 == 2'b01) ? fwd_from_exmem :
                                (fwd_sel_rs2 == 2'b10) ? fwd_from_memwb : rs2_ex_raw;

    wire [31:0] ex_mem_wdata;

    // =================== EX/MEM ===================
    // {alu_res, mem_wdata, rd, reg_write, mem_read, mem_write, mem_to_reg, mem_size, mem_unsigned,
    //  is_ebreak, instr, pc, pc_plus4, next_pc,
    //  rs1_addr, rs2_addr, rs1_val, rs2_val, illegal, pc_misaligned, valid}
    localparam EXMEM_W = (32+32) +5 +1+1+1 +2 +2 +1 +1 +32 +32 +32 +32
                       + 5 +5 +32 +32 +1 +1 +1;
    wire [EXMEM_W-1:0] ex_mem_din, ex_mem_dout;

    wire [31:0] exmem_mem_wdata, exmem_next_pc;
    wire [ 4:0] exmem_rd;
    wire        exmem_reg_write, exmem_mem_read, exmem_mem_write;
    wire [ 1:0] exmem_mem_to_reg, exmem_mem_size;
    wire        exmem_mem_unsigned, exmem_is_ebreak;
    wire [31:0] exmem_instr, exmem_pc, exmem_pc4;
    wire [ 4:0] exmem_rs1_addr, exmem_rs2_addr;
    wire [31:0] exmem_rs1_val,  exmem_rs2_val;
    wire        exmem_illegal, exmem_pc_misaligned, exmem_valid;

    assign { exmem_alu_res, exmem_mem_wdata, exmem_rd,
             exmem_reg_write, exmem_mem_read, exmem_mem_write,
             exmem_mem_to_reg, exmem_mem_size, exmem_mem_unsigned,
             exmem_is_ebreak, exmem_instr, exmem_pc, exmem_pc4, exmem_next_pc,
             exmem_rs1_addr, exmem_rs2_addr, exmem_rs1_val, exmem_rs2_val,
             exmem_illegal, exmem_pc_misaligned, exmem_valid } = ex_mem_dout;
    // =================== MEM/WB ===================
    localparam MEMWB_W = (2 +32 +5 +1 +1 +32 +32 +32)
                       + (32 +4 +1 +1 +32 +32 +32)
                       + (5 +5 +32 +32 +1 +1 +1 +1)
                       + (2 +2 +1);
    wire [MEMWB_W-1:0] mem_wb_din, mem_wb_dout;

    wire [ 1:0] memwb_mem_to_reg;
    wire [31:0] memwb_alu_res, memwb_mem_res;
    wire [ 4:0] memwb_rd;
    wire        memwb_reg_write, memwb_is_ebreak;
    wire [31:0] memwb_instr, memwb_pc, memwb_pc4;

    wire [31:0] memwb_ret_daddr;
    wire [ 3:0] memwb_ret_mask;
    wire        memwb_ret_ren, memwb_ret_wen;
    wire [31:0] memwb_ret_rdata, memwb_ret_wdata;
    wire [31:0] memwb_ret_next_pc;

    wire [ 4:0] memwb_rs1_addr, memwb_rs2_addr;
    wire [31:0] memwb_rs1_val,  memwb_rs2_val;
    wire        memwb_illegal, memwb_pc_misaligned, memwb_mem_unaligned;
    wire        memwb_valid;
    wire [1:0]  memwb_mem_size, memwb_addr_offset;
    wire   memwb_mem_unsigned;

    assign {
      memwb_mem_to_reg, memwb_alu_res,
      memwb_rd, memwb_reg_write, memwb_is_ebreak,
      memwb_instr, memwb_pc, memwb_pc4,
      memwb_ret_daddr, memwb_ret_mask, memwb_ret_ren, memwb_ret_wen,
      memwb_ret_rdata, memwb_ret_wdata, memwb_ret_next_pc,
      memwb_rs1_addr, memwb_rs2_addr, memwb_rs1_val, memwb_rs2_val,
      memwb_illegal, memwb_pc_misaligned, memwb_valid, memwb_mem_unaligned,
      memwb_mem_size, memwb_mem_unsigned, memwb_addr_offset
    } = mem_wb_dout;

    // =================== MEM outputs ===================
    wire [31:0] mem_result;
    wire        mem_unaligned;

    // =================== Stall Logic ===================
    // Data cache busy stalls the ENTIRE pipeline (including fetch)
    wire pipeline_stall = dcache_busy;

    // PC stalls on: load-use hazard OR instruction cache busy OR data cache busy
    wire pc_en = pc_en_lu && !icache_busy && !pipeline_stall;

    // Branch/jump taken but PC can't update yet - must stall to preserve branch info
    wire branch_wait = ex_branch_taken & !pc_en;

    // Stall IF/ID when: load-use hazard, icache busy, dcache busy, OR waiting for branch
    assign if_id_en = if_id_en_lu && !icache_busy && !pipeline_stall && !branch_wait;

    // Insert bubble into ID/EX ONLY when IF/ID is stalled but ID/EX can advance
    // This happens during icache stalls, NOT during dcache stalls (where everything holds)
    assign id_ex_flush_stall = !if_id_en && id_ex_en;

    // When data cache is busy, stall the entire pipeline
    // Also stall when branch is waiting (keep branch instruction in EX)
    wire id_ex_en = !pipeline_stall && !branch_wait;
    wire ex_mem_en = !pipeline_stall && !branch_wait;
    wire mem_wb_en = !pipeline_stall && !branch_wait;  // Must also stall to prevent re-retirement
    wire ex_mem_flush = 1'b0;

    // ===== IF stage S0 -> S1 (sync IMEM) =====
    wire hold_pc = i_rst ? 1'b1
                 : ex_branch_taken ? 1'b0
                 : !pc_en ? 1'b1
                 : 1'b0;

    wire [31:0] next_pc_candidate = (i_rst || !ex_branch_taken) ? if_pc_plus_4 : ex_next_pc;

    assign if_id_flush = i_rst | if_id_flush_br;

    // =================== Fetch ===================
    wire [31:0] fetch_imem_raddr;
    
    fetch fetch_stage (
        .i_pc(pc),
        .o_imem_raddr(fetch_imem_raddr),
        .o_pc_plus_4(if_pc_plus_4)
    );

    // =================== Instruction Cache ===================
    cache icache (
        .i_clk(i_clk),
        .i_rst(i_rst),
        // Memory interface - connect directly to instruction memory ports
        .i_mem_ready(i_imem_ready),
        .o_mem_addr(icache_mem_addr),
        .o_mem_ren(icache_mem_ren),
        .o_mem_wen(icache_mem_wen),
        .o_mem_wdata(icache_mem_wdata),
        .i_mem_rdata(i_imem_rdata),
        .i_mem_valid(i_imem_valid),
        // CPU interface
        .o_busy(icache_busy),
        .i_req_addr(fetch_imem_raddr),
        .i_req_ren(1'b1),
        .i_req_wen(1'b0),
        .i_req_mask(4'b1111),
        .i_req_wdata(32'd0),
        .o_res_rdata(icache_res_rdata)
    );

    // Connect instruction cache outputs to instruction memory interface
    assign o_imem_raddr = icache_mem_addr;  // Cache controls memory address, not raw PC
    assign o_imem_ren = icache_mem_ren;

    // =================== IF/ID latch ===================
    assign if_id_din = { icache_res_rdata, pc, if_pc_plus_4, !hold_pc };

    pipe_reg #(.W(IFID_W)) if_id_reg (
        .clk(i_clk), .rst(i_rst),
        .en(if_id_en), .flush(if_id_flush),
        .din(if_id_din), .dout(if_id_dout)
    );

    // =================== Register File ===================
    // Only write back from valid instructions
    wire wb_reg_write_valid = memwb_reg_write & memwb_valid;
    
    regfile #(.BYPASS_EN(1)) rf (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_rs1_addr(id_rs1_addr),
        .i_rs2_addr(id_rs2_addr),
        .i_rd_addr(memwb_rd),
        .i_rd_wdata(wb_data),
        .i_reg_write(wb_reg_write_valid),
        .o_rs1_data(id_rs1_data),
        .o_rs2_data(id_rs2_data)
    );

    // =================== Decode ===================
    decode decode_stage (
        .i_instruction(ifid_instr),
        .i_rs1_data(id_rs1_data),
        .i_rs2_data(id_rs2_data),
        .o_rs1_addr(id_rs1_addr),
        .o_rs2_addr(id_rs2_addr),
        .o_rd_addr(id_rd_addr),
        .o_rs1_data(), .o_rs2_data(),
        .o_imm(id_imm),
        .o_alu_op(id_alu_op),
        .o_alu_src_a(id_alu_src_a),
        .o_alu_src_b(id_alu_src_b),
        .o_reg_write(id_reg_write),
        .o_mem_read(id_mem_read),
        .o_mem_write(id_mem_write),
        .o_mem_to_reg(id_mem_to_reg),
        .o_branch(id_branch),
        .o_jump(id_jump),
        .o_mem_size(id_mem_size),
        .o_mem_unsigned(id_mem_unsigned),
        .o_illegal_inst(id_illegal_inst),
        .o_is_ebreak(id_is_ebreak),
        .o_uses_rs1(id_uses_rs1),
        .o_uses_rs2(id_uses_rs2)
    );

    // =================== Load-use hazard unit (LU only) ===================
    hazard_unit_step3 hu_lu (
      .id_uses_rs1(id_uses_rs1),
      .id_uses_rs2(id_uses_rs2),
      .id_rs1     (id_rs1_addr),
      .id_rs2     (id_rs2_addr),
      .idex_mem_read (idex_mem_read),
      .idex_rd       (idex_rd),
      .pc_en(pc_en_lu),
      .if_id_en(if_id_en_lu),
      .id_ex_flush(id_ex_flush_lu)
    );

    // =================== ID/EX latch ===================
    // MODIFIED: Use ifid_valid directly - bubbles are inserted via id_ex_flush_stall
    wire id_valid = ifid_valid;
    
    assign id_ex_din = { id_rs1_data, id_rs2_data, id_imm, id_rd_addr,
                         id_alu_op, id_alu_src_a, id_alu_src_b,
                         id_branch, id_jump, id_funct3,
                         ifid_pc, ifid_pc4,
                         id_reg_write, id_mem_read, id_mem_write,
                         id_mem_to_reg, id_mem_size, id_mem_unsigned,
                         id_is_ebreak, ifid_instr,
                         id_rs1_addr, id_rs2_addr, id_illegal_inst,
                         id_valid };

    pipe_reg #(.W(IDEX_W)) id_ex_reg (
        .clk(i_clk), .rst(i_rst),
        .en(id_ex_en), .flush(id_ex_flush),
        .din(id_ex_din), .dout(id_ex_dout)
    );

    // =================== Forwarding unit ===================
    // CRITICAL: Only forward from valid instructions (bubbles have reg_write=1 but invalid data)
    wire exmem_reg_write_valid = exmem_reg_write & exmem_valid;
    wire memwb_reg_write_valid = memwb_reg_write & memwb_valid;
    
    forwarding_unit fwd_u (
        .idex_rs1(idex_rs1_addr),
        .idex_rs2(idex_rs2_addr),
        .exmem_reg_write(exmem_reg_write_valid),
        .exmem_is_load  (exmem_mem_read),
        .exmem_rd       (exmem_rd),
        .memwb_reg_write(memwb_reg_write_valid),
        .memwb_rd       (memwb_rd),
        .sel_a(fwd_sel_a),
        .sel_b(fwd_sel_b),
        .sel_rs2_for_store(fwd_sel_rs2)
    );

    // =================== Execute ===================
    assign ex_mem_wdata = rs2_for_store; // store data after forwarding

    execute execute_stage (
        .i_pc(idex_pc),
        .i_pc_plus_4(idex_pc4),
        .i_rs1_data(rs1_ex),
        .i_rs2_data(rs2_ex),
        .i_imm(idex_imm),
        .i_funct3(idex_funct3),
        .i_alu_op(idex_alu_op),
        .i_alu_src_a(idex_alu_src_a),
        .i_alu_src_b(idex_alu_src_b),
        .i_branch(idex_branch),
        .i_jump(idex_jump),
        .o_alu_result(ex_alu_result),
        .o_branch_taken(ex_branch_taken),
        .o_next_pc(ex_next_pc),
        .o_mem_wdata(/* unused here */)
    );

    // Branch/JAL/JALR flush - only flush when branch is actually being taken (PC updating)
    assign if_id_flush_br = ex_branch_taken & pc_en;
    assign id_ex_flush_br = ex_branch_taken & pc_en;

    // =================== EX/MEM latch ===================
    wire ex_pc_misaligned = (ex_next_pc[1:0] != 2'b00);

    assign ex_mem_din = { ex_alu_result, ex_mem_wdata, idex_rd,
                          idex_reg_write, idex_mem_read, idex_mem_write,
                          idex_mem_to_reg, idex_mem_size, idex_mem_unsigned,
                          idex_is_ebreak, idex_instr, idex_pc, idex_pc4, ex_next_pc,
                          idex_rs1_addr, idex_rs2_addr, rs1_ex, rs2_ex,
                          idex_illegal, ex_pc_misaligned, idex_valid };

    pipe_reg #(.W(EXMEM_W)) ex_mem_reg (
        .clk(i_clk), .rst(i_rst),
        .en(ex_mem_en), .flush(ex_mem_flush),
        .din(ex_mem_din), .dout(ex_mem_dout)
    );

    // =================== Memory ===================
    wire [1:0]  o_addr_offset;
    wire [31:0] mem_addr_int;
    wire        mem_ren_int;
    wire        mem_wen_int;
    wire [31:0] mem_wdata_int;
    wire [ 3:0] mem_mask_int;

    memory_proc memory_stage (
        .i_alu_result(exmem_alu_res),
        .i_mem_wdata(exmem_mem_wdata),
        .i_mem_read(exmem_mem_read),
        .i_mem_write(exmem_mem_write),
        .i_mem_size(exmem_mem_size),
        .i_mem_unsigned(exmem_mem_unsigned),
        .o_dmem_addr(mem_addr_int),
        .o_dmem_ren(mem_ren_int),
        .o_dmem_wen(mem_wen_int),
        .o_dmem_wdata(mem_wdata_int),
        .o_dmem_mask(mem_mask_int),
        .o_addr_offset(o_addr_offset),
        .o_unaligned_access(mem_unaligned)
    );

    // =================== Data Cache ===================
    cache dcache (
        .i_clk(i_clk),
        .i_rst(i_rst),
        // Memory interface - connect directly to data memory ports
        .i_mem_ready(i_dmem_ready),
        .o_mem_addr(dcache_mem_addr),
        .o_mem_ren(dcache_mem_ren),
        .o_mem_wen(dcache_mem_wen),
        .o_mem_wdata(dcache_mem_wdata),
        .i_mem_rdata(i_dmem_rdata),
        .i_mem_valid(i_dmem_valid),
        // CPU interface
        .o_busy(dcache_busy),
        .i_req_addr(mem_addr_int),
        .i_req_ren(mem_ren_int),
        .i_req_wen(mem_wen_int),
        .i_req_mask(mem_mask_int),
        .i_req_wdata(mem_wdata_int),
        .o_res_rdata(dcache_res_rdata),
        .o_stat_read_bytes(o_stat_read_bytes),
    .o_stat_write_bytes(o_stat_write_bytes)
    );

    // Connect data cache outputs to data memory interface
    assign o_dmem_addr = dcache_mem_addr;
    assign o_dmem_ren = dcache_mem_ren;
    assign o_dmem_wen = dcache_mem_wen;
    assign o_dmem_wdata = dcache_mem_wdata;
    assign o_dmem_mask = 4'b1111;  // Caches always write full words

    // =================== MEM/WB latch ===================
    assign mem_wb_din = {
      // writeback tuple
      exmem_mem_to_reg, exmem_alu_res,
      exmem_rd, exmem_reg_write, exmem_is_ebreak,
      exmem_instr, exmem_pc, exmem_pc4,
      // retire (dmem + next_pc)
      mem_addr_int, mem_mask_int, exmem_mem_read, exmem_mem_write,
      dcache_res_rdata, mem_wdata_int, exmem_next_pc,
      // rs snapshot
      exmem_rs1_addr, exmem_rs2_addr, exmem_rs1_val, exmem_rs2_val,
      // traps + valid
      exmem_illegal, exmem_pc_misaligned, exmem_valid, mem_unaligned,
      exmem_mem_size, exmem_mem_unsigned, o_addr_offset
    };

    pipe_reg #(.W(MEMWB_W)) mem_wb_reg (
        .clk(i_clk), .rst(i_rst),
        .en(mem_wb_en), .flush(1'b0),
        .din(mem_wb_din), .dout(mem_wb_dout)
    );

    // =================== WB data ===================
    // (forward-declared above)
    // wire [31:0] wb_data;


    // =================== Writeback ===================
    writeback writeback_stage (
        .i_alu_result(memwb_alu_res),
        .i_pc_plus_4(memwb_pc4),
        .i_mem_to_reg(memwb_mem_to_reg),
        .i_dmem_rdata(memwb_ret_rdata),
        .i_mem_size(memwb_mem_size),
        .i_addr_offset(memwb_addr_offset),
        .i_mem_unsigned(memwb_mem_unsigned),
        .o_wb_data(wb_data)
    );

    // =================== PC update ===================
    always @(posedge i_clk or posedge i_rst) begin
        if (i_rst) begin
            pc <= RESET_ADDR;
        end else if (pc_en) begin
            // Only update PC when not stalled
            pc <= ex_branch_taken ? ex_next_pc : if_pc_plus_4;
        end
        // else: hold PC at current value during stalls
    end
    

    // =================== Trap / Retire（WB） ===================
    // CRITICAL: Only retire when WB stage is actually advancing (mem_wb_en=1)
    // When mem_wb_en=0, the register holds old values and would retire the same instruction multiple times
    assign o_retire_valid     = memwb_valid & mem_wb_en;
    assign o_retire_inst      = memwb_instr;
    assign o_retire_trap      = memwb_valid & (memwb_illegal | memwb_pc_misaligned | memwb_mem_unaligned);
    assign o_retire_halt      = memwb_is_ebreak;

    assign o_retire_rs1_raddr = memwb_rs1_addr;
    assign o_retire_rs1_rdata = memwb_rs1_val;
    assign o_retire_rs2_raddr = memwb_rs2_addr;
    assign o_retire_rs2_rdata = memwb_rs2_val;

    assign o_retire_rd_waddr  = memwb_rd;
    assign o_retire_rd_wdata  = wb_data;

    assign o_retire_dmem_addr  = memwb_ret_daddr;
    assign o_retire_dmem_mask  = memwb_ret_mask;
    assign o_retire_dmem_ren   = memwb_ret_ren;
    assign o_retire_dmem_wen   = memwb_ret_wen;
    assign o_retire_dmem_rdata = memwb_ret_rdata;
    assign o_retire_dmem_wdata = memwb_ret_wdata;

    assign o_retire_pc        = memwb_pc;
    assign o_retire_next_pc   = memwb_ret_next_pc;

endmodule

`default_nettype wire