`default_nettype none

// The arithmetic logic unit (ALU) is responsible for performing the core
// calculations of the processor. It takes two 32-bit operands and outputs
// a 32 bit result based on the selection operation - addition, comparison,
// shift, or logical operation. This ALU is a purely combinational block, so
// you should not attempt to add any registers or pipeline it in phase 3.
module alu (
    // Major operation selection.
    // NOTE: In order to simplify instruction decoding in phase 4, both 3'b010
    // and 3'b011 are used for set less than (they are equivalent).
    // Unsigned comparison is controlled through the `i_unsigned` signal.
    //
    // 3'b000: addition/subtraction if `i_sub` asserted
    // 3'b001: shift left logical
    // 3'b010,
    // 3'b011: set less than/unsigned if `i_unsigned` asserted
    // 3'b100: exclusive or
    // 3'b101: shift right logical/arithmetic if `i_arith` asserted
    // 3'b110: or
    // 3'b111: and
    input  wire [ 2:0] i_opsel,
    // When asserted, addition operations should subtract instead.
    // This is only used for `i_opsel == 3'b000` (addition/subtraction).
    input  wire        i_sub,
    // When asserted, comparison operations should be treated as unsigned.
    // This is only used for branch comparisons and set less than.
    // For branch operations, the ALU result is not used, only the comparison
    // results.
    input  wire        i_unsigned,
    // When asserted, right shifts should be treated as arithmetic instead of
    // logical. This is only used for `i_opsel == 3'b011` (shift right).
    input  wire        i_arith,
    // First 32-bit input operand.
    input  wire [31:0] i_op1,
    // Second 32-bit input operand.
    input  wire [31:0] i_op2,
    // 32-bit output result. Any carry out (from addition) should be ignored.
    output wire [31:0] o_result,
    // Equality result. This is used downstream to determine if a
    // branch should be taken.
    output wire        o_eq,
    // Set less than result. This is used downstream to determine if a
    // branch should be taken.
    output wire        o_slt
);

    wire [31:0] add_res = i_op1 + i_op2;
    wire [31:0] sub_res = i_op1 - i_op2;
    wire [31:0] addsub  = i_sub ? sub_res : add_res;

    // Shifts
    wire [4:0] shamt = i_op2[4:0];
    wire [31:0] sll_res = i_op1 << shamt;
    wire [31:0] srl_res = i_op1 >> shamt;
    wire [31:0] sra_res = $signed(i_op1) >>> shamt;
    wire [31:0] shr_res = i_arith ? sra_res : srl_res;

    // Logic
    wire [31:0] xor_res = i_op1 ^ i_op2;
    wire [31:0] or_res  = i_op1 | i_op2;
    wire [31:0] and_res = i_op1 & i_op2;

    // Compares
    wire        lt_signed   = $signed(i_op1) < $signed(i_op2);
    wire        lt_unsigned = i_op1 < i_op2;
    wire        slt_bit     = i_unsigned ? lt_unsigned : lt_signed;

    // Equality flag always available
    assign o_eq  = (i_op1 == i_op2);
    assign o_slt = slt_bit;

    // Result mux. For SLT opcodes (010/011), return 0/1 in o_result.
    reg [31:0] res_r;
    always @* begin
        case (i_opsel)
            3'b000: res_r = addsub;
            3'b001: res_r = sll_res;
            3'b010: res_r = {31'd0, slt_bit}; // SLT
            3'b011: res_r = {31'd0, slt_bit}; // SLT (alias)
            3'b100: res_r = xor_res;
            3'b101: res_r = shr_res;
            3'b110: res_r = or_res;
            3'b111: res_r = and_res;
            default: res_r = 32'd0;
        endcase
    end
    assign o_result = res_r;

    // Fill in your implementation here.
endmodule

`default_nettype wire
