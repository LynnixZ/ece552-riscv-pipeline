`default_nettype none

module imm_gen (
    input  wire [31:0] i_instruction,
    input  wire [ 2:0] i_imm_type,
    output reg  [31:0] o_imm
);

    // Immediate Type Encoding
    localparam IMM_I = 3'b000;  // I-type: 12-bit immediate
    localparam IMM_S = 3'b001;  // S-type: store offset
    localparam IMM_B = 3'b010;  // B-type: branch offset
    localparam IMM_U = 3'b011;  // U-type: upper immediate
    localparam IMM_J = 3'b100;  // J-type: jump offset

    always @(*) begin
        case (i_imm_type)
            IMM_I: begin
                // I-type: inst[31:20]
                o_imm = {{20{i_instruction[31]}}, i_instruction[31:20]};
            end
            
            IMM_S: begin
                // S-type: {inst[31:25], inst[11:7]}
                o_imm = {{20{i_instruction[31]}}, i_instruction[31:25], i_instruction[11:7]};
            end
            
            IMM_B: begin
                // B-type: {inst[31], inst[7], inst[30:25], inst[11:8], 1'b0}
                o_imm = {{19{i_instruction[31]}}, i_instruction[31], i_instruction[7], 
                         i_instruction[30:25], i_instruction[11:8], 1'b0};
            end
            
            IMM_U: begin
                // U-type: {inst[31:12], 12'b0}
                o_imm = {i_instruction[31:12], 12'b0};
            end
            
            IMM_J: begin
                // J-type: {inst[31], inst[19:12], inst[20], inst[30:21], 1'b0}
                o_imm = {{11{i_instruction[31]}}, i_instruction[31], i_instruction[19:12], 
                         i_instruction[20], i_instruction[30:21], 1'b0};
            end
            
            default: o_imm = 32'd0;
        endcase
    end

endmodule

`default_nettype wire