`default_nettype none

module alu (
    input  wire [31:0] i_operand_a,
    input  wire [31:0] i_operand_b,
    input  wire [ 3:0] i_alu_op,
    output reg  [31:0] o_result
);

    // ALU Operation Codes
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

    wire [4:0] shamt;
    assign shamt = i_operand_b[4:0];  // Shift amount is lower 5 bits

    always @(*) begin
        case (i_alu_op)
            ALU_ADD:  o_result = i_operand_a + i_operand_b;
            ALU_SUB:  o_result = i_operand_a - i_operand_b;
            ALU_AND:  o_result = i_operand_a & i_operand_b;
            ALU_OR:   o_result = i_operand_a | i_operand_b;
            ALU_XOR:  o_result = i_operand_a ^ i_operand_b;
            ALU_SLL:  o_result = i_operand_a << shamt;
            ALU_SRL:  o_result = i_operand_a >> shamt;
            ALU_SRA:  o_result = $signed(i_operand_a) >>> shamt;
            ALU_SLT:  o_result = ($signed(i_operand_a) < $signed(i_operand_b)) ? 32'd1 : 32'd0;
            ALU_SLTU: o_result = (i_operand_a < i_operand_b) ? 32'd1 : 32'd0;
            default:  o_result = 32'd0;
        endcase
    end

endmodule

`default_nettype wire