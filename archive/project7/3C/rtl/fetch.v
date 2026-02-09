`default_nettype none

module fetch (
    input  wire [31:0] i_pc,
    output wire [31:0] o_imem_raddr,
    output wire [31:0] o_pc_plus_4
);

    // Instruction memory address is just the PC
    assign o_imem_raddr = i_pc;
    
    // Calculate PC + 4 for next instruction
    assign o_pc_plus_4 = i_pc + 32'd4;

endmodule

`default_nettype wire