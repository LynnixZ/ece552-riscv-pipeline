`default_nettype none

module regfile (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire [ 4:0] i_rs1_addr,
    input  wire [ 4:0] i_rs2_addr,
    input  wire [ 4:0] i_rd_addr,
    input  wire [31:0] i_rd_wdata,
    input  wire        i_reg_write,
    output wire [31:0] o_rs1_data,
    output wire [31:0] o_rs2_data
);

    reg [31:0] mem [0:31];
    integer i;  // For reset loop

    // Reads always return 0 for x0
    assign o_rs1_data = (i_rs1_addr == 5'd0) ? 32'd0 : mem[i_rs1_addr];
    assign o_rs2_data = (i_rs2_addr == 5'd0) ? 32'd0 : mem[i_rs2_addr];

    // Asynchronous reset to 0, synchronous write (ignore x0)
    always @(posedge i_clk or posedge i_rst) begin
        if (i_rst) begin
            for (i = 0; i < 32; i = i + 1) begin
                mem[i] <= 32'd0;
            end
        end else if (i_reg_write && i_rd_addr != 5'd0) begin
            mem[i_rd_addr] <= i_rd_wdata;
        end
    end

endmodule

`default_nettype wire