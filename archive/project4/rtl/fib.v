`default_nettype none
module fib (
    input  wire        clk,
    input  wire        rst,
    output wire [15:0] led
);
    // CPU interface signals
    wire [31:0] imem_raddr, imem_rdata;
    wire [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    wire        dmem_ren, dmem_wen;
    wire [3:0]  dmem_mask;

    // Slow down the CPU clock so LEDs update visibly (~24 Hz)
    reg [20:0] clk_div_cnt;
    always @(posedge clk) begin
        if (rst) clk_div_cnt <= 21'b0;
        else     clk_div_cnt <= clk_div_cnt + 21'b1;
    end
    wire hart_clk = clk_div_cnt[20];

    // RISC-V processor
    hart dut (
        .i_clk(hart_clk),
        .i_rst(rst),
        .o_imem_raddr(imem_raddr),
        .i_imem_rdata(imem_rdata),
        .o_dmem_addr(dmem_addr),
        .o_dmem_ren(dmem_ren),
        .o_dmem_wen(dmem_wen),
        .o_dmem_wdata(dmem_wdata),
        .o_dmem_mask(dmem_mask),
        .i_dmem_rdata(dmem_rdata),
        // Debug outputs unused in this demo
        .o_retire_valid(), .o_retire_inst(), .o_retire_trap(),
        .o_retire_halt(), .o_retire_rs1_raddr(), .o_retire_rs2_raddr(),
        .o_retire_rs1_rdata(), .o_retire_rs2_rdata(), .o_retire_rd_waddr(),
        .o_retire_rd_wdata(), .o_retire_pc(), .o_retire_next_pc()
    );

    // Program ROM - computes 10 iterations of fibonacci
    reg [31:0] imem_rdata_reg;
    always @(*) begin
        case (imem_raddr[6:2])
            5'd0:  imem_rdata_reg = 32'h00000093;  // x1 = 0
            5'd1:  imem_rdata_reg = 32'h00100113;  // x2 = 1
            5'd2:  imem_rdata_reg = 32'h00a00193;  // x3 = 10
            5'd3:  imem_rdata_reg = 32'h00208233;  // x4 = x1 + x2
            5'd4:  imem_rdata_reg = 32'h00402023;  // mem[0] = x4
            5'd5:  imem_rdata_reg = 32'h00010093;  // x1 = x2
            5'd6:  imem_rdata_reg = 32'h00020113;  // x2 = x4
            5'd7:  imem_rdata_reg = 32'hfff18193;  // x3--
            5'd8:  imem_rdata_reg = 32'hfe019b63;  // loop back if x3 != 0
            default: imem_rdata_reg = 32'h00000000;
        endcase
    end
    assign imem_rdata = imem_rdata_reg;

    // No actual data memory needed - just return zeros
    assign dmem_rdata = 32'h00000000;

    // Grab the result when CPU writes to address 0 and display on LEDs
    reg [15:0] led_reg;
    always @(posedge hart_clk) begin
        if (rst) 
            led_reg <= 16'h0000;
        else if (dmem_wen && dmem_addr == 32'h0 && dmem_mask == 4'hf)
            led_reg <= dmem_wdata[15:0];
    end
    assign led = led_reg;

endmodule
`default_nettype wire