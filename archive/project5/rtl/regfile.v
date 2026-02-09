`default_nettype none

module regfile #(
    parameter BYPASS_EN = 1
)(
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
    integer i;

    always @(posedge i_clk or posedge i_rst) begin
        if (i_rst) begin
            for (i = 0; i < 32; i = i + 1)
                mem[i] <= 32'd0;
        end else if (i_reg_write && (i_rd_addr != 5'd0)) begin
            mem[i_rd_addr] <= i_rd_wdata;
        end
    end

    wire [31:0] rs1_raw = (i_rs1_addr == 5'd0) ? 32'd0 : mem[i_rs1_addr];
    wire [31:0] rs2_raw = (i_rs2_addr == 5'd0) ? 32'd0 : mem[i_rs2_addr];

    wire bypass_rs1 = (BYPASS_EN != 0) && i_reg_write && (i_rd_addr != 5'd0) && (i_rd_addr == i_rs1_addr);
    wire bypass_rs2 = (BYPASS_EN != 0) && i_reg_write && (i_rd_addr != 5'd0) && (i_rd_addr == i_rs2_addr);

    assign o_rs1_data = bypass_rs1 ? i_rd_wdata : rs1_raw;
    assign o_rs2_data = bypass_rs2 ? i_rd_wdata : rs2_raw;

endmodule

`default_nettype wire
