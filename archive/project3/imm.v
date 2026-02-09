`default_nettype none

// The immediate generator is responsible for decoding the 32-bit
// sign-extended immediate from the incoming instruction word. It is a purely
// combinational block that is expected to be embedded in the instruction
// decoder.
module imm (
    // Input instruction word. This is used to extract the relevant immediate
    // bits and assemble them into the final immediate.
    input  wire [31:0] i_inst,
    // Instruction format, determined by the instruction decoder based on the
    // opcode. This is one-hot encoded according to the following format:
    // [0] R-type (don't-care, see below)
    // [1] I-type
    // [2] S-type
    // [3] B-type
    // [4] U-type
    // [5] J-type
    input  wire [ 5:0] i_format,
    // Output 32-bit immediate, sign-extended from the immediate bitstring.
    // Because the R-type format does not have an immediate, the output
    // immediate can be treated as a don't-care under this case. It is
    // included for completeness.
    output wire [31:0] o_immediate
);
// Field slices
    wire [31:0] I_imm = {{20{i_inst[31]}}, i_inst[31:20]}; // imm[11:0] = [31:20]
    wire [31:0] S_imm = {{20{i_inst[31]}}, i_inst[31:25], i_inst[11:7]}; // [31:25]|[11:7]
    wire [31:0] B_imm = {{19{i_inst[31]}},
                         i_inst[31],       // imm[12]
                         i_inst[7],        // imm[11]
                         i_inst[30:25],    // imm[10:5]
                         i_inst[11:8],     // imm[4:1]
                         1'b0};            // imm[0]
    wire [31:0] U_imm = {i_inst[31:12], 12'b0}; // upper 20 bits << 12
    wire [31:0] J_imm = {{11{i_inst[31]}},
                         i_inst[31],       // imm[20]
                         i_inst[19:12],    // imm[19:12]
                         i_inst[20],       // imm[11]
                         i_inst[30:21],    // imm[10:1]
                         1'b0};            // imm[0]

    wire [31:0] sel_I = i_format[1] ? I_imm : 32'd0;
    wire [31:0] sel_S = i_format[2] ? S_imm : 32'd0;
    wire [31:0] sel_B = i_format[3] ? B_imm : 32'd0;
    wire [31:0] sel_U = i_format[4] ? U_imm : 32'd0;
    wire [31:0] sel_J = i_format[5] ? J_imm : 32'd0;
    assign o_immediate = sel_I | sel_S | sel_B | sel_U | sel_J;

    // Fill in your implementation here.
endmodule

`default_nettype wire
