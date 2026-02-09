`default_nettype none

module writeback (
    input  wire [31:0] i_alu_result,
    input  wire [31:0] i_mem_result,
    input  wire [31:0] i_pc_plus_4,
    input  wire [ 1:0] i_mem_to_reg,
    output reg  [31:0] o_wb_data
);

    // Writeback multiplexer
    always @(*) begin
        case (i_mem_to_reg)
            2'b00:   o_wb_data = i_alu_result;  // ALU result
            2'b01:   o_wb_data = i_mem_result;  // Memory data
            2'b10:   o_wb_data = i_pc_plus_4;   // PC+4 (for JAL/JALR)
            default: o_wb_data = i_alu_result;
        endcase
    end

endmodule

`default_nettype wire