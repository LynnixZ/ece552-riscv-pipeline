`default_nettype none

module hart #(
    parameter RESET_ADDR = 32'h00000000
) (
    input  wire        i_clk,
    input  wire        i_rst,
    output wire [31:0] o_imem_raddr,
    input  wire [31:0] i_imem_rdata,
    output wire [31:0] o_dmem_addr,
    output wire        o_dmem_ren,
    output wire        o_dmem_wen,
    output wire [31:0] o_dmem_wdata,
    output wire [ 3:0] o_dmem_mask,
    input  wire [31:0] i_dmem_rdata,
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
    output wire [31:0] o_retire_pc,
    output wire [31:0] o_retire_next_pc
);

    // ==================== SEQUENTIAL ELEMENTS ====================
    // PC Register
    reg [31:0] pc;
    
    // ==================== INTER-STAGE WIRES ====================
    
    // IF stage outputs
    wire [31:0] if_pc_plus_4;
    
    // ID stage outputs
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
    
    // EX stage outputs
    wire [31:0] ex_alu_result, ex_next_pc, ex_mem_wdata;
    wire        ex_branch_taken;
    
    // MEM stage outputs
    wire [31:0] mem_result;
    wire        mem_unaligned;
    
    // WB stage outputs
    wire [31:0] wb_data;
    
    // Register file outputs
    wire [31:0] rf_rs1_data, rf_rs2_data;
    
    // ==================== INSTRUCTION FIELDS ====================
    assign id_funct3 = i_imem_rdata[14:12];
    
    // ==================== STAGE INSTANTIATIONS ====================
    
    // Fetch Stage
    fetch fetch_stage (
        .i_pc(pc),
        .o_imem_raddr(o_imem_raddr),
        .o_pc_plus_4(if_pc_plus_4)
    );
    
    // Register File
    regfile rf (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_rs1_addr(id_rs1_addr),
        .i_rs2_addr(id_rs2_addr),
        .i_rd_addr(id_rd_addr),
        .i_rd_wdata(wb_data),
        .i_reg_write(id_reg_write & ~o_retire_trap & ~id_is_ebreak),
        .o_rs1_data(rf_rs1_data),
        .o_rs2_data(rf_rs2_data)
    );
    
    // Decode Stage
    decode decode_stage (
        .i_instruction(i_imem_rdata),
        .i_rs1_data(rf_rs1_data),
        .i_rs2_data(rf_rs2_data),
        .o_rs1_addr(id_rs1_addr),
        .o_rs2_addr(id_rs2_addr),
        .o_rd_addr(id_rd_addr),
        .o_rs1_data(id_rs1_data),
        .o_rs2_data(id_rs2_data),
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
        .o_is_ebreak(id_is_ebreak)
    );
    
    // Execute Stage
    execute execute_stage (
        .i_pc(pc),
        .i_pc_plus_4(if_pc_plus_4),
        .i_rs1_data(id_rs1_data),
        .i_rs2_data(id_rs2_data),
        .i_imm(id_imm),
        .i_funct3(id_funct3),
        .i_alu_op(id_alu_op),
        .i_alu_src_a(id_alu_src_a),
        .i_alu_src_b(id_alu_src_b),
        .i_branch(id_branch),
        .i_jump(id_jump),
        .o_alu_result(ex_alu_result),
        .o_branch_taken(ex_branch_taken),
        .o_next_pc(ex_next_pc),
        .o_mem_wdata(ex_mem_wdata)
    );
    
    // Memory Stage
    memory memory_stage (
        .i_alu_result(ex_alu_result),
        .i_mem_wdata(ex_mem_wdata),
        .i_mem_read(id_mem_read),
        .i_mem_write(id_mem_write),
        .i_mem_size(id_mem_size),
        .i_mem_unsigned(id_mem_unsigned),
        .i_dmem_rdata(i_dmem_rdata),
        .o_dmem_addr(o_dmem_addr),
        .o_dmem_ren(o_dmem_ren),
        .o_dmem_wen(o_dmem_wen),
        .o_dmem_wdata(o_dmem_wdata),
        .o_dmem_mask(o_dmem_mask),
        .o_mem_result(mem_result),
        .o_unaligned_access(mem_unaligned)
    );
    
    // Writeback Stage
    writeback writeback_stage (
        .i_alu_result(ex_alu_result),
        .i_mem_result(mem_result),
        .i_pc_plus_4(if_pc_plus_4),
        .i_mem_to_reg(id_mem_to_reg),
        .o_wb_data(wb_data)
    );
    
    // ==================== PC UPDATE (SEQUENTIAL) ====================
    always @(posedge i_clk) begin
        if (i_rst) begin
            pc <= RESET_ADDR;
        end else if (~id_is_ebreak & ~o_retire_trap) begin
            pc <= ex_next_pc;
        end
        // else: hold PC on halt or trap
    end
    
    // ==================== TRAP LOGIC ====================
    wire unaligned_pc = (ex_next_pc[1:0] != 2'b00);
    wire trap = id_illegal_inst | mem_unaligned | unaligned_pc;
    
    // ==================== RETIREMENT INTERFACE ====================
    assign o_retire_valid = ~i_rst;
    assign o_retire_inst = i_imem_rdata;
    assign o_retire_trap = trap;
    assign o_retire_halt = id_is_ebreak;
    assign o_retire_rs1_raddr = id_rs1_addr;
    assign o_retire_rs2_raddr = id_rs2_addr;
    assign o_retire_rs1_rdata = rf_rs1_data;
    assign o_retire_rs2_rdata = rf_rs2_data;
    assign o_retire_rd_waddr = id_rd_addr;
    assign o_retire_rd_wdata = wb_data;
    assign o_retire_pc = pc;
    assign o_retire_next_pc = ex_next_pc;

endmodule

`default_nettype wire