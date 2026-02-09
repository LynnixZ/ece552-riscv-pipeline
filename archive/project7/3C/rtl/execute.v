`default_nettype none

module execute (
    input  wire [31:0] i_pc,
    input  wire [31:0] i_pc_plus_4,
    input  wire [31:0] i_rs1_data,
    input  wire [31:0] i_rs2_data,
    input  wire [31:0] i_imm,
    input  wire [ 2:0] i_funct3,
    input  wire [ 3:0] i_alu_op,
    input  wire [ 1:0] i_alu_src_a,  // 00=rs1, 01=PC, 10=0
    input  wire        i_alu_src_b,
    input  wire        i_branch,
    input  wire        i_jump,
    output wire [31:0] o_alu_result,
    output wire        o_branch_taken,
    output wire [31:0] o_next_pc,
    output wire [31:0] o_mem_wdata
);

    // ALU operand multiplexers
    reg [31:0] alu_operand_a;
    always @(*) begin
        case (i_alu_src_a)
            2'b00: alu_operand_a = i_rs1_data;
            2'b01: alu_operand_a = i_pc;
            2'b10: alu_operand_a = 32'd0;
            default: alu_operand_a = 32'd0;
        endcase
    end
    wire [31:0] alu_operand_b = i_alu_src_b ? i_imm : i_rs2_data;
    
    // ALU
    alu alu_inst (
        .i_operand_a(alu_operand_a),
        .i_operand_b(alu_operand_b),
        .i_alu_op(i_alu_op),
        .o_result(o_alu_result)
    );
    
    // ALU flags for branches
    wire zero = (o_alu_result == 32'd0);
    wire sign = o_alu_result[31];
    wire overflow = (i_rs1_data[31] != i_rs2_data[31]) && (i_rs1_data[31] != o_alu_result[31]);  // Corrected for SUB
    
    // Branch comparator using ALU flags
    reg branch_condition;
    always @(*) begin
        case (i_funct3)
            3'b000: branch_condition = zero;                  // BEQ
            3'b001: branch_condition = ~zero;                 // BNE
            3'b100: branch_condition = sign ^ overflow;       // BLT
            3'b101: branch_condition = ~(sign ^ overflow);    // BGE
            3'b110: branch_condition = o_alu_result[31];      // BLTU (MSB as carry for unsigned)
            3'b111: branch_condition = ~o_alu_result[31];     // BGEU
            default: branch_condition = 1'b0;
        endcase
    end
    wire branch_taken;
    assign branch_taken = i_branch & branch_condition;
    assign o_branch_taken = branch_taken | i_jump;  // Don't signal branch taken if jump
    // Next PC calculation
    wire [31:0] branch_target = i_pc + i_imm;
    wire [31:0] jump_target = i_pc + i_imm;
    wire [31:0] jalr_target = (i_rs1_data + i_imm) & ~32'd1;  // Clear LSB for JALR
    
    reg [31:0] next_pc;
    always @(*) begin
        if (i_jump) begin
            // JAL or JALR
            if (i_alu_src_b)  // JALR uses ALU result
                next_pc = jalr_target;
            else              // JAL uses PC + immediate
                next_pc = jump_target;
            
        end else if (branch_taken) begin
            next_pc = branch_target;
        end else begin
            next_pc = i_pc_plus_4;
        end
    end
    
    assign o_next_pc = next_pc;
    
    // Pass through rs2 data for store instructions
    assign o_mem_wdata = i_rs2_data;

endmodule

`default_nettype wire