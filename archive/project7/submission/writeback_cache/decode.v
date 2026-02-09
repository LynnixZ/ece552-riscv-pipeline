`default_nettype none

module decode (
    input  wire [31:0] i_instruction,
    input  wire [31:0] i_rs1_data,
    input  wire [31:0] i_rs2_data,
    output wire [ 4:0] o_rs1_addr,
    output wire [ 4:0] o_rs2_addr,
    output wire [ 4:0] o_rd_addr,
    output wire [31:0] o_rs1_data,
    output wire [31:0] o_rs2_data,
    output wire [31:0] o_imm,
    output wire [ 3:0] o_alu_op,
    output wire [ 1:0] o_alu_src_a,
    output wire        o_alu_src_b,
    output wire        o_reg_write,
    output wire        o_mem_read,
    output wire        o_mem_write,
    output wire [ 1:0] o_mem_to_reg,
    output wire        o_branch,
    output wire        o_jump,
    output wire [ 1:0] o_mem_size,
    output wire        o_mem_unsigned,
    output wire        o_illegal_inst,
    output wire        o_is_ebreak,
    output wire        o_uses_rs1,
    output wire        o_uses_rs2
);

    // Extract instruction fields
    wire [6:0] opcode = i_instruction[6:0];
    wire [2:0] funct3 = i_instruction[14:12];
    wire [6:0] funct7 = i_instruction[31:25];
    
    wire [4:0] raw_rs1_addr = i_instruction[19:15];
    wire [4:0] raw_rs2_addr = i_instruction[24:20];
    wire [4:0] raw_rd_addr = i_instruction[11:7];
    
    assign o_rs1_addr = raw_rs1_addr;
    assign o_rs2_addr = raw_rs2_addr;
    
    // Pass through register data
    assign o_rs1_data = i_rs1_data;
    assign o_rs2_data = i_rs2_data;
    
    // Control signals from control unit
    wire [2:0] imm_type;
    
    control ctrl (
        .i_opcode(opcode),
        .i_funct3(funct3),
        .i_funct7(funct7),
        .o_alu_op(o_alu_op),
        .o_alu_src_a(o_alu_src_a),
        .o_alu_src_b(o_alu_src_b),
        .o_reg_write(o_reg_write),
        .o_mem_read(o_mem_read),
        .o_mem_write(o_mem_write),
        .o_mem_to_reg(o_mem_to_reg),
        .o_branch(o_branch),
        .o_jump(o_jump),
        .o_mem_size(o_mem_size),
        .o_mem_unsigned(o_mem_unsigned),
        .o_imm_type(imm_type),
        .o_illegal_inst(o_illegal_inst),
        .o_is_ebreak(o_is_ebreak),
        .o_uses_rs1(o_uses_rs1),
        .o_uses_rs2(o_uses_rs2)
    );
    
    // Gate rd_addr: 0 if no reg write (for testbench to skip printing w[])
    assign o_rd_addr = o_reg_write ? raw_rd_addr : 5'd0;
    
    // Generate immediate value
    imm_gen imm_generator (
        .i_instruction(i_instruction),
        .i_imm_type(imm_type),
        .o_imm(o_imm)
    );

endmodule

`default_nettype wire