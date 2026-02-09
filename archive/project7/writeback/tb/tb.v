module hart_tb ();
    // Signal definitions
    reg         clk, rst;
    wire [31:0] imem_rdata, dmem_rdata;
    wire [31:0] imem_raddr, dmem_addr;
    wire        dmem_ren, dmem_wen;
    wire [31:0] dmem_wdata;
    wire [ 3:0] dmem_mask;
    wire        valid, trap, halt;
    wire [31:0] inst;
    wire [ 4:0] rs1_raddr, rs2_raddr;
    wire [31:0] rs1_rdata, rs2_rdata;
    wire [ 4:0] rd_waddr;
    wire [31:0] rd_wdata;
    wire [31:0] pc, next_pc;
    wire [31:0] retire_dmem_addr;
    wire        retire_dmem_ren, retire_dmem_wen;
    wire [ 3:0] retire_dmem_mask;
    wire [31:0] retire_dmem_rdata;
    wire [31:0] retire_dmem_wdata;
    wire imem_ready, imem_ren, imem_valid;
    wire dmem_ready, dmem_valid;

    // =========================================================
    // 1. Statistics variables
    // =========================================================
    reg [63:0] total_read_bytes;
    reg [63:0] total_write_bytes;
    
    // Pulse signals connected to DUT
    wire tb_perf_read_pulse;
    wire tb_perf_write_pulse;

    // Memory instantiation
    memory #(.SIZE(1024), .LATENCY(4), .INTERVAL(2)) imem (
        .i_clk(clk), .i_rst(rst), .o_ready(imem_ready), .i_addr(imem_raddr),
        .i_ren(imem_ren), .i_wen(1'b0), .i_mask(4'b1111), .i_wdata(32'hxxxxxxxx),
        .o_valid(imem_valid), .o_rdata(imem_rdata)
    );

    memory #(.SIZE(1024), .LATENCY(4), .INTERVAL(2)) dmem (
        .i_clk(clk), .i_rst(rst), .o_ready(dmem_ready), .i_addr(dmem_addr),
        .i_ren(dmem_ren), .i_wen(dmem_wen), .i_mask(dmem_mask), .i_wdata(dmem_wdata),
        .o_valid(dmem_valid), .o_rdata(dmem_rdata)
    );

    // =========================================================
    // 2. DUT instantiation
    // =========================================================
    hart #(
        .RESET_ADDR (32'h0)
    ) dut (
        // Port connections
        .i_clk        (clk),
        .i_rst        (rst),
        .i_imem_ready (imem_ready),
        .o_imem_raddr (imem_raddr),
        .o_imem_ren   (imem_ren),
        .i_imem_valid (imem_valid),
        .i_imem_rdata (imem_rdata),
        .i_dmem_ready (dmem_ready),
        .o_dmem_addr  (dmem_addr),
        .o_dmem_ren   (dmem_ren),
        .o_dmem_wen   (dmem_wen),
        .o_dmem_wdata (dmem_wdata),
        .o_dmem_mask  (dmem_mask),
        .i_dmem_valid (dmem_valid),
        .i_dmem_rdata (dmem_rdata),
        .o_retire_valid     (valid),
        .o_retire_inst      (inst),
        .o_retire_trap      (trap),
        .o_retire_halt      (halt),
        .o_retire_rs1_raddr (rs1_raddr),
        .o_retire_rs1_rdata (rs1_rdata),
        .o_retire_rs2_raddr (rs2_raddr),
        .o_retire_rs2_rdata (rs2_rdata),
        .o_retire_rd_waddr  (rd_waddr),
        .o_retire_rd_wdata  (rd_wdata),
        .o_retire_dmem_addr (retire_dmem_addr),
        .o_retire_dmem_ren  (retire_dmem_ren),
        .o_retire_dmem_wen  (retire_dmem_wen),
        .o_retire_dmem_mask (retire_dmem_mask),
        .o_retire_dmem_wdata(retire_dmem_wdata),
        .o_retire_dmem_rdata(retire_dmem_rdata),
        .o_retire_pc        (pc),
        .o_retire_next_pc   (next_pc),
        
        // Cache performance pulse signals
        .o_stat_read_bytes  (tb_perf_read_pulse), 
        .o_stat_write_bytes (tb_perf_write_pulse)
    );

    // =========================================================
    // 3. Statistics logic (must be outside initial block)
    // =========================================================
    always @(posedge clk) begin
        if (rst) begin
            total_read_bytes <= 0;
            total_write_bytes <= 0;
        end else begin
            // Increment by 4 bytes on each cache pulse
            if (tb_perf_read_pulse)  total_read_bytes <= total_read_bytes + 4;
            if (tb_perf_write_pulse) total_write_bytes <= total_write_bytes + 4;
        end
    end

    // =========================================================
    // 4. Main simulation flow
    // =========================================================
    integer cycles, run;
    integer num_instructions;
    
    initial begin
        clk = 1;
        rst = 0;
        
        // Initialize statistics variables
        total_read_bytes = 0;
        total_write_bytes = 0;

        $dumpfile("hart.vcd");
        $dumpvars(0, hart_tb);

        $display("Loading program.");
        $readmemh("program.mem", imem.mem);

        $display("Resetting hart.");
        @(negedge clk); rst = 1;
        @(negedge clk);
        @(negedge clk);
        @(negedge clk); rst = 0;

        // Print header

        cycles = 0;
        run = 1;
        num_instructions = 0;

        while (run) begin
            @(posedge clk);
            cycles = cycles + 1;

            if (valid) begin
                num_instructions = num_instructions + 1;

                if (halt) run = 0;
            end
            if (cycles > 400000) begin
                $display("Program did not halt after 40000 cycles, aborting.");
                run = 0;
            end
        end

        $display("Program halted after %d cycles.", cycles);
        $display("Total instructions retired: %d", num_instructions);
        if (num_instructions == 0)
            $display("CPI: invalid (no instructions retired)");
        else
            $display("CPI: %f", cycles / (1.0 * num_instructions));
        $display("\n--- Write-Back Cache Statistics (Table 4) ---");
        $display("Total Bytes Read from Mem:    %d", total_read_bytes);
        $display("Total Bytes Written to Mem:   %d", total_write_bytes);
        $display("---------------------------------------------\n");

        $finish;
    end

    always #5 clk = ~clk;

endmodule