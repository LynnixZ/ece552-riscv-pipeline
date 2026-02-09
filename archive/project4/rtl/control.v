`default_nettype none

module control (
    input  wire [ 6:0] i_opcode,
    input  wire [ 2:0] i_funct3,
    input  wire [ 6:0] i_funct7,
    output reg  [ 3:0] o_alu_op,
    output reg  [ 1:0] o_alu_src_a,      // 00=rs1, 01=PC, 10=0
    output reg         o_alu_src_b,      // 0=rs2, 1=imm
    output reg         o_reg_write,
    output reg         o_mem_read,
    output reg         o_mem_write,
    output reg  [ 1:0] o_mem_to_reg,     // 00=ALU, 01=MEM, 10=PC+4
    output reg         o_branch,
    output reg         o_jump,
    output reg  [ 1:0] o_mem_size,       // 00=byte, 01=half, 10=word
    output reg         o_mem_unsigned,
    output reg  [ 2:0] o_imm_type,
    output reg         o_illegal_inst,
    output reg         o_is_ebreak
);

    // Opcodes
    localparam OP_LUI    = 7'b0110111;
    localparam OP_AUIPC  = 7'b0010111;
    localparam OP_JAL    = 7'b1101111;
    localparam OP_JALR   = 7'b1100111;
    localparam OP_BRANCH = 7'b1100011;
    localparam OP_LOAD   = 7'b0000011;
    localparam OP_STORE  = 7'b0100011;
    localparam OP_IMM    = 7'b0010011;
    localparam OP_REG    = 7'b0110011;
    localparam OP_SYSTEM = 7'b1110011;

    // ALU operations
    localparam ALU_ADD  = 4'b0000;
    localparam ALU_SUB  = 4'b0001;
    localparam ALU_AND  = 4'b0010;
    localparam ALU_OR   = 4'b0011;
    localparam ALU_XOR  = 4'b0100;
    localparam ALU_SLL  = 4'b0101;
    localparam ALU_SRL  = 4'b0110;
    localparam ALU_SRA  = 4'b0111;
    localparam ALU_SLT  = 4'b1000;
    localparam ALU_SLTU = 4'b1001;

    // Immediate types
    localparam IMM_I = 3'b000;
    localparam IMM_S = 3'b001;
    localparam IMM_B = 3'b010;
    localparam IMM_U = 3'b011;
    localparam IMM_J = 3'b100;

    always @(*) begin
        // Default values
        o_alu_op = ALU_ADD;
        o_alu_src_a = 2'b00;  // rs1
        o_alu_src_b = 1'b0;     // rs2
        o_reg_write = 1'b0;
        o_mem_read = 1'b0;
        o_mem_write = 1'b0;
        o_mem_to_reg = 2'b00;   // ALU
        o_branch = 1'b0;
        o_jump = 1'b0;
        o_mem_size = 2'b10;     // word
        o_mem_unsigned = 1'b0;
        o_imm_type = IMM_I;
        o_illegal_inst = 1'b0;
        o_is_ebreak = 1'b0;

        case (i_opcode)
            OP_LUI: begin
                o_reg_write = 1'b1;
                o_alu_src_a = 2'b10;  // 0 + imm
                o_alu_src_b = 1'b1;
                o_alu_op = ALU_ADD;
                o_imm_type = IMM_U;
            end

            OP_AUIPC: begin
                o_reg_write = 1'b1;
                o_alu_src_a = 2'b01;  // PC + imm
                o_alu_src_b = 1'b1;
                o_alu_op = ALU_ADD;
                o_imm_type = IMM_U;
            end

            OP_JAL: begin
                o_reg_write = 1'b1;
                o_mem_to_reg = 2'b10;   // Write PC+4
                o_jump = 1'b1;
                o_imm_type = IMM_J;
            end

            OP_JALR: begin
                if (i_funct3 == 3'b000) begin
                    o_reg_write = 1'b1;
                    o_mem_to_reg = 2'b10;   // Write PC+4
                    o_jump = 1'b1;
                    o_alu_src_b = 1'b1;     // Use immediate
                    o_alu_op = ALU_ADD;     // rs1 + imm
                    o_imm_type = IMM_I;
                end else begin
                    o_illegal_inst = 1'b1;
                end
            end

            OP_BRANCH: begin
                o_reg_write = 1'b0;
                o_alu_op = ALU_SUB;  // Add this: rs1 - rs2 for flags
                o_alu_src_a = 2'b00;  // rs1
                o_alu_src_b = 1'b0;   // rs2
                o_branch = 1'b1;
                o_imm_type = IMM_B;
                case (i_funct3)
                    3'b000,  // BEQ
                    3'b001,  // BNE
                    3'b100,  // BLT
                    3'b101,  // BGE
                    3'b110,  // BLTU
                    3'b111:  // BGEU
                        ; // Valid branch
                    default: o_illegal_inst = 1'b1;
                endcase
            end

            OP_LOAD: begin
                o_reg_write = 1'b1;
                o_mem_read = 1'b1;
                o_mem_to_reg = 2'b01;   // Write from memory
                o_alu_src_b = 1'b1;     // Use immediate for address
                o_alu_op = ALU_ADD;     // rs1 + imm
                o_imm_type = IMM_I;
                
                case (i_funct3)
                    3'b000: begin // LB
                        o_mem_size = 2'b00;
                        o_mem_unsigned = 1'b0;
                    end
                    3'b001: begin // LH
                        o_mem_size = 2'b01;
                        o_mem_unsigned = 1'b0;
                    end
                    3'b010: begin // LW
                        o_mem_size = 2'b10;
                        o_mem_unsigned = 1'b0;
                    end
                    3'b100: begin // LBU
                        o_mem_size = 2'b00;
                        o_mem_unsigned = 1'b1;
                    end
                    3'b101: begin // LHU
                        o_mem_size = 2'b01;
                        o_mem_unsigned = 1'b1;
                    end
                    default: o_illegal_inst = 1'b1;
                endcase
            end

            OP_STORE: begin
                o_reg_write = 1'b0;
                o_mem_write = 1'b1;
                o_alu_src_b = 1'b1;     // Use immediate for address
                o_alu_op = ALU_ADD;     // rs1 + imm
                o_imm_type = IMM_S;
                
                case (i_funct3)
                    3'b000: o_mem_size = 2'b00;  // SB
                    3'b001: o_mem_size = 2'b01;  // SH
                    3'b010: o_mem_size = 2'b10;  // SW
                    default: o_illegal_inst = 1'b1;
                endcase
            end

            OP_IMM: begin
                o_reg_write = 1'b1;
                o_alu_src_b = 1'b1;     // Use immediate
                o_imm_type = IMM_I;
                
                case (i_funct3)
                    3'b000: o_alu_op = ALU_ADD;   // ADDI
                    3'b010: o_alu_op = ALU_SLT;   // SLTI
                    3'b011: o_alu_op = ALU_SLTU;  // SLTIU
                    3'b100: o_alu_op = ALU_XOR;   // XORI
                    3'b110: o_alu_op = ALU_OR;    // ORI
                    3'b111: o_alu_op = ALU_AND;   // ANDI
                    3'b001: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_SLL;   // SLLI
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b101: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_SRL;   // SRLI
                        else if (i_funct7 == 7'b0100000)
                            o_alu_op = ALU_SRA;   // SRAI
                        else
                            o_illegal_inst = 1'b1;
                    end
                endcase
            end

            OP_REG: begin
                o_reg_write = 1'b1;
                
                case (i_funct3)
                    3'b000: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_ADD;   // ADD
                        else if (i_funct7 == 7'b0100000)
                            o_alu_op = ALU_SUB;   // SUB
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b001: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_SLL;   // SLL
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b010: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_SLT;   // SLT
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b011: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_SLTU;  // SLTU
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b100: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_XOR;   // XOR
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b101: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_SRL;   // SRL
                        else if (i_funct7 == 7'b0100000)
                            o_alu_op = ALU_SRA;   // SRA
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b110: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_OR;    // OR
                        else
                            o_illegal_inst = 1'b1;
                    end
                    3'b111: begin
                        if (i_funct7 == 7'b0000000)
                            o_alu_op = ALU_AND;   // AND
                        else
                            o_illegal_inst = 1'b1;
                    end
                endcase
            end

            OP_SYSTEM: begin
                o_reg_write = 1'b0;
                if (i_funct3 == 3'b000 && i_funct7 == 7'b0000000) begin
                    o_is_ebreak = 1'b1;
                end else begin
                    o_illegal_inst = 1'b1;
                end
            end

            default: begin
                o_illegal_inst = 1'b1;
            end
        endcase
    end

endmodule

`default_nettype wire