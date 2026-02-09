`default_nettype none

module cache (
    input  wire        i_clk,
    input  wire        i_rst,
    // External memory interface
    input  wire        i_mem_ready,
    output wire [31:0] o_mem_addr,
    output wire        o_mem_ren,
    output wire        o_mem_wen,
    output wire [31:0] o_mem_wdata,
    input  wire [31:0] i_mem_rdata,
    input  wire        i_mem_valid,
    // CPU interface
    output wire        o_busy,
    input  wire [31:0] i_req_addr,
    input  wire        i_req_ren,
    input  wire        i_req_wen,
    input  wire [ 3:0] i_req_mask,
    input  wire [31:0] i_req_wdata,
    output wire [31:0] o_res_rdata,
    output wire        o_miss
);

    // =========================================================================
    // Parameters
    // =========================================================================
    localparam O = 4;            
    localparam S = 5;            
    localparam DEPTH = 2 ** S;   
    localparam W = 2;            
    localparam T = 32 - O - S;   
    localparam D = 2 ** O / 4;   

    // =========================================================================
    // Internal Arrays
    // =========================================================================
    reg [31:0] datas0 [DEPTH - 1:0][D - 1:0];
    reg [31:0] datas1 [DEPTH - 1:0][D - 1:0];
    reg [T - 1:0] tags0  [DEPTH - 1:0];
    reg [T - 1:0] tags1  [DEPTH - 1:0];
    reg [1:0] valid [DEPTH - 1:0];
    reg       lru   [DEPTH - 1:0]; 

    // =========================================================================
    // FSM & Registers
    // =========================================================================
    localparam S_IDLE       = 2'd0;
    localparam S_ALLOCATE   = 2'd1;
    localparam S_WRITE_WAIT = 2'd2;
    localparam S_PREFETCH   = 2'd3; // [NEW] Prefetch State

    reg [1:0] state;
    reg [1:0] refill_cnt;     
    reg       victim_latched; 
    reg       read_req_sent;  
    
    // Pending write buffer
    reg        pending_write;
    reg [31:0] pending_addr;
    reg [31:0] pending_data;
    
    // Latched info
    reg        miss_is_write;
    reg [1:0]  miss_offset;
    reg [31:0] miss_wdata;
    reg [3:0]  miss_mask;

    // [NEW] Prefetch Target Address Register
    reg [31:0] prefetch_addr;

    // =========================================================================
    // Logic: Address Muxing & Decoding
    // =========================================================================
    
    // [KEY CHANGE] Mux the address used for Tag Check / Victim Selection
    // If we are prefetching, we check the prefetch_addr. Otherwise CPU req.
    wire [31:0] active_addr = (state == S_PREFETCH) ? prefetch_addr : i_req_addr;

    wire [T-1:0] req_tag;
    wire [S-1:0] req_set;
    wire [1:0]   req_offset;

    assign req_tag    = active_addr[31 : 32-T];
    assign req_set    = active_addr[32-T-1 : O];
    assign req_offset = active_addr[O-1 : 2];

    // =========================================================================
    // Hit Detection & Victim Selection (Shared Logic)
    // =========================================================================
    // This logic now dynamically serves either the CPU request OR the Prefetch check
    wire hit0 = valid[req_set][0] && (tags0[req_set] == req_tag);
    wire hit1 = valid[req_set][1] && (tags1[req_set] == req_tag);
    wire hit  = hit0 | hit1;

    // Read Data Output (Only valid for CPU hits in IDLE)
    assign o_res_rdata = hit0 ? datas0[req_set][req_offset] : 
                         hit1 ? datas1[req_set][req_offset] : 32'd0;

    wire victim_way;
    assign victim_way = (!valid[req_set][0]) ? 1'b0 :
                        (!valid[req_set][1]) ? 1'b1 :
                        ~lru[req_set];

    // =========================================================================
    // Write Masking
    // =========================================================================
    wire [31:0] current_cache_data = hit0 ? datas0[req_set][req_offset] : datas1[req_set][req_offset];
    wire [31:0] wdata_masked;
    assign wdata_masked[ 7: 0] = i_req_mask[0] ? i_req_wdata[ 7: 0] : current_cache_data[ 7: 0];
    assign wdata_masked[15: 8] = i_req_mask[1] ? i_req_wdata[15: 8] : current_cache_data[15: 8];
    assign wdata_masked[23:16] = i_req_mask[2] ? i_req_wdata[23:16] : current_cache_data[23:16];
    assign wdata_masked[31:24] = i_req_mask[3] ? i_req_wdata[31:24] : current_cache_data[31:24];

    // Write Allocate Merge (Only for S_ALLOCATE, not Prefetch)
    wire [31:0] alloc_data_to_write;
    // Note: Prefetch is always a READ, so miss_is_write is ignored during S_PREFETCH filling
    wire alloc_merge = (state == S_ALLOCATE) && miss_is_write && (refill_cnt == miss_offset);
    
    assign alloc_data_to_write[ 7: 0] = alloc_merge && miss_mask[0] ? miss_wdata[ 7: 0] : i_mem_rdata[ 7: 0];
    assign alloc_data_to_write[15: 8] = alloc_merge && miss_mask[1] ? miss_wdata[15: 8] : i_mem_rdata[15: 8];
    assign alloc_data_to_write[23:16] = alloc_merge && miss_mask[2] ? miss_wdata[23:16] : i_mem_rdata[23:16];
    assign alloc_data_to_write[31:24] = alloc_merge && miss_mask[3] ? miss_wdata[31:24] : i_mem_rdata[31:24];

    integer i;

    // =========================================================================
    // FSM
    // =========================================================================
    always @(posedge i_clk) begin
        if (i_rst) begin
            state <= S_IDLE;
            refill_cnt <= 0;
            victim_latched <= 0;
            read_req_sent <= 0;
            pending_write <= 0;
            pending_addr <= 0;
            pending_data <= 0;
            miss_is_write <= 0;
            miss_offset <= 0;
            miss_wdata <= 0;
            miss_mask <= 0;
            prefetch_addr <= 0;
            for (i = 0; i < DEPTH; i = i + 1) begin
                valid[i] <= 2'b00;
                lru[i]   <= 1'b0;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    if (pending_write && i_mem_ready) begin
                        pending_write <= 1'b0;
                    end
                    
                    if (i_req_ren || i_req_wen) begin
                        if (hit) begin
                            lru[req_set] <= hit0 ? 1'b0 : 1'b1;

                            if (i_req_wen) begin
                                if (hit0) datas0[req_set][req_offset] <= wdata_masked;
                                else      datas1[req_set][req_offset] <= wdata_masked;
                                
                                if (i_mem_ready && !pending_write) begin
                                end else if (!pending_write) begin
                                    pending_write <= 1'b1;
                                    pending_addr <= i_req_addr;
                                    pending_data <= wdata_masked;
                                end
                            end
                        end else begin
                            // --- MISS ---
                            state <= S_ALLOCATE;
                            refill_cnt <= 0;
                            read_req_sent <= 0;
                            victim_latched <= victim_way; // Use current active_addr (CPU req)
                            
                            miss_is_write <= i_req_wen;
                            miss_offset <= req_offset;
                            miss_wdata <= i_req_wdata;
                            miss_mask <= i_req_mask;
                        end
                    end
                end

                S_ALLOCATE: begin
                    if (pending_write && i_mem_ready && read_req_sent && !i_mem_valid) begin
                        pending_write <= 1'b0;
                    end
                    
                    if (!read_req_sent) begin
                        if (i_mem_ready) read_req_sent <= 1'b1;
                    end else begin
                        if (i_mem_valid) begin
                            if (victim_latched == 0) datas0[req_set][refill_cnt] <= alloc_data_to_write;
                            else                     datas1[req_set][refill_cnt] <= alloc_data_to_write;
                            
                            if (miss_is_write && refill_cnt == miss_offset) begin
                                pending_data <= alloc_data_to_write;
                            end
                            
                            refill_cnt <= refill_cnt + 1;
                            read_req_sent <= 1'b0;

                            if (refill_cnt == 2'd3) begin
                                // 1. Finish Current Fill
                                if (victim_latched == 0) begin
                                    tags0[req_set] <= req_tag;
                                    valid[req_set][0] <= 1'b1;
                                    lru[req_set] <= 1'b0;
                                end else begin
                                    tags1[req_set] <= req_tag;
                                    valid[req_set][1] <= 1'b1;
                                    lru[req_set] <= 1'b1;
                                end
                                
                                if (miss_is_write) begin
                                    pending_write <= 1'b1;
                                    pending_addr <= {req_tag, req_set, miss_offset, 2'b00};
                                end
                                
                                // 2. [PREFETCH SETUP]
                                // Calculate Next Line Address (Current + 16 bytes)
                                // We assume current request base is {req_tag, req_set, 4'b0}
                                prefetch_addr <= {req_tag, req_set, 4'b0000} + 32'd16;
                                
                                // Transition to PREFETCH instead of IDLE
                                state <= S_PREFETCH;
                                refill_cnt <= 0;
                                read_req_sent <= 0;
                            end
                        end
                    end
                end

                // --- NEW STATE: NEXT LINE PREFETCH ---
                S_PREFETCH: begin
                    // Note: active_addr is now prefetch_addr!
                    
                    // Don't prefetch if we have a pending write (to keep things simple)
                    if (pending_write) begin
                        state <= S_IDLE; 
                    end else begin
                        // 1. Check if Next Line is ALREADY in cache
                        if (hit) begin
                            // Already have it! Don't waste memory bandwidth.
                            state <= S_IDLE;
                        end else begin
                            // 2. Fetch it
                            if (!read_req_sent) begin
                                if (i_mem_ready) begin
                                    read_req_sent <= 1'b1;
                                    victim_latched <= victim_way; // Select victim for PREFETCH addr
                                end
                            end else begin
                                // 3. Fill Cache (No write-allocate logic needed, just raw fill)
                                if (i_mem_valid) begin
                                    if (victim_latched == 0) datas0[req_set][refill_cnt] <= i_mem_rdata;
                                    else                     datas1[req_set][refill_cnt] <= i_mem_rdata;
                                    
                                    refill_cnt <= refill_cnt + 1;
                                    read_req_sent <= 1'b0;

                                    if (refill_cnt == 2'd3) begin
                                        // Finish Prefetch Fill
                                        if (victim_latched == 0) begin
                                            tags0[req_set] <= req_tag;
                                            valid[req_set][0] <= 1'b1;
                                            lru[req_set] <= 1'b0;
                                        end else begin
                                            tags1[req_set] <= req_tag;
                                            valid[req_set][1] <= 1'b1;
                                            lru[req_set] <= 1'b1;
                                        end
                                        state <= S_IDLE;
                                    end
                                end
                            end
                        end
                    end
                end

                S_WRITE_WAIT: begin
                    if (pending_write && i_mem_ready) begin
                        pending_write <= 1'b0;
                    end
                    if (i_mem_ready) begin
                        state <= S_IDLE;
                    end
                end
            endcase
        end
    end

    // --- Output Assignments ---

    // Busy logic: We stay busy during Prefetching too!
    // This is a "Blocking Prefetcher" (Cpu waits). 
    // Optimization: You could allow hits during S_PREFETCH, but that's complex.
    assign o_busy = (state != S_IDLE) || ((i_req_ren || i_req_wen) && !hit);

    // Memory Address:
    // If S_PREFETCH, use {prefetch_tag, prefetch_set, cnt, 00}
    // Note: req_tag/req_set depend on active_addr, which switches automatically based on state
    assign o_mem_addr = (state == S_ALLOCATE || state == S_PREFETCH) ? 
                        {req_tag, req_set, refill_cnt, 2'b00} :
                        (pending_write && i_mem_ready) ? pending_addr : i_req_addr;

    assign o_mem_ren = ((state == S_ALLOCATE || state == S_PREFETCH) && !read_req_sent);

    assign o_mem_wen = (state == S_WRITE_WAIT) || 
                       (pending_write && i_mem_ready) ||
                       (state == S_IDLE && i_req_wen && hit && !pending_write && i_mem_ready);

    assign o_mem_wdata = (pending_write && i_mem_ready) ? pending_data : wdata_masked;

    // Miss Pulse: Only for CPU requests in IDLE
    assign o_miss = (state == S_IDLE) && (i_req_ren || i_req_wen) && !hit;

endmodule
`default_nettype wire