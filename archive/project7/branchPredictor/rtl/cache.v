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
    output wire [31:0] o_res_rdata
);

    // Parameters
    localparam O = 4;            // 4 bit offset => 16 byte cache line
    localparam S = 5;            // 5 bit set index => 32 sets
    localparam DEPTH = 2 ** S;   // 32 sets
    localparam W = 2;            // 2 way set associative
    localparam T = 32 - O - S;   // 23 bit tag
    localparam D = 2 ** O / 4;   // 16 bytes per line / 4 bytes per word = 4 words per line

    // Memory Arrays
    reg [31:0] datas0 [DEPTH - 1:0][D - 1:0];
    reg [31:0] datas1 [DEPTH - 1:0][D - 1:0];
    reg [T - 1:0] tags0  [DEPTH - 1:0];
    reg [T - 1:0] tags1  [DEPTH - 1:0];
    reg [1:0] valid [DEPTH - 1:0];
    reg       lru   [DEPTH - 1:0]; // 0 -> Way 0 is MRU, 1 -> Way 1 is MRU

    // FSM States
    localparam S_IDLE       = 2'd0;
    localparam S_ALLOCATE   = 2'd1;
    localparam S_WRITE_WAIT = 2'd2;

    reg [1:0] state;
    reg [1:0] refill_cnt;     // 2 bits for 4 words
    reg       victim_latched; // Latch which way we are filling
    reg       read_req_sent;  // Handshake flag
    
    // Pending write buffer for write-through
    reg        pending_write;
    reg [31:0] pending_addr;
    reg [31:0] pending_data;
    
    // Latched write request for write-allocate (write miss)
    reg        miss_is_write;
    reg [1:0]  miss_offset;
    reg [31:0] miss_wdata;
    reg [3:0]  miss_mask;

    // Address Decoding
    wire [T-1:0] req_tag;
    wire [S-1:0] req_set;
    wire [1:0]   req_offset;

    assign req_tag    = i_req_addr[31:9];
    assign req_set    = i_req_addr[8:4];
    assign req_offset = i_req_addr[3:2];

    // Hit Detection
    wire hit0, hit1, hit;
    assign hit0 = valid[req_set][0] && (tags0[req_set] == req_tag);
    assign hit1 = valid[req_set][1] && (tags1[req_set] == req_tag);
    assign hit  = hit0 | hit1;

    // Read Data Output
    assign o_res_rdata = hit0 ? datas0[req_set][req_offset] : 
                         hit1 ? datas1[req_set][req_offset] : 32'd0;

    // Victim Selection
    // Priority: Invalid way, then LRU.
    // lru=0 => Way 0 is MRU => Evict Way 1.
    // lru=1 => Way 1 is MRU => Evict Way 0.
    wire victim_way;
    assign victim_way = (!valid[req_set][0]) ? 1'b0 :
                        (!valid[req_set][1]) ? 1'b1 :
                        ~lru[req_set];

    // Write Masking Logic
    wire [31:0] current_cache_data = hit0 ? datas0[req_set][req_offset] : datas1[req_set][req_offset];
    wire [31:0] wdata_masked;
    
    assign wdata_masked[ 7: 0] = i_req_mask[0] ? i_req_wdata[ 7: 0] : current_cache_data[ 7: 0];
    assign wdata_masked[15: 8] = i_req_mask[1] ? i_req_wdata[15: 8] : current_cache_data[15: 8];
    assign wdata_masked[23:16] = i_req_mask[2] ? i_req_wdata[23:16] : current_cache_data[23:16];
    assign wdata_masked[31:24] = i_req_mask[3] ? i_req_wdata[31:24] : current_cache_data[31:24];

    // Write-allocate: merge write data with fetched memory data during allocation
    wire [31:0] alloc_data_to_write;
    wire alloc_merge = miss_is_write && (refill_cnt == miss_offset);
    assign alloc_data_to_write[ 7: 0] = alloc_merge && miss_mask[0] ? miss_wdata[ 7: 0] : i_mem_rdata[ 7: 0];
    assign alloc_data_to_write[15: 8] = alloc_merge && miss_mask[1] ? miss_wdata[15: 8] : i_mem_rdata[15: 8];
    assign alloc_data_to_write[23:16] = alloc_merge && miss_mask[2] ? miss_wdata[23:16] : i_mem_rdata[23:16];
    assign alloc_data_to_write[31:24] = alloc_merge && miss_mask[3] ? miss_wdata[31:24] : i_mem_rdata[31:24];

    integer i;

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
            for (i = 0; i < DEPTH; i = i + 1) begin
                valid[i] <= 2'b00;
                lru[i]   <= 1'b0;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    // Handle pending write-through first
                    if (pending_write && i_mem_ready) begin
                        pending_write <= 1'b0;
                    end
                    
                    if (i_req_ren || i_req_wen) begin
                        if (hit) begin
                            // --- HIT ---
                            // Update LRU on valid Hit
                            lru[req_set] <= hit0 ? 1'b0 : 1'b1;

                            if (i_req_wen) begin
                                // Write Hit - ALWAYS update cache immediately
                                if (hit0) datas0[req_set][req_offset] <= wdata_masked;
                                else      datas1[req_set][req_offset] <= wdata_masked;
                                
                                // Handle write-through
                                if (i_mem_ready && !pending_write) begin
                                    // Memory ready and no pending: write-through now
                                    // (handled by o_mem_wen output)
                                end else if (!pending_write) begin
                                    // Memory not ready: buffer this write
                                    pending_write <= 1'b1;
                                    pending_addr <= i_req_addr;
                                    pending_data <= wdata_masked;
                                end else begin
                                    // Already have a pending write - need to wait
                                    // This case is handled by o_busy
                                end
                            end
                        end else begin
                            // --- MISS ---
                            state <= S_ALLOCATE;
                            refill_cnt <= 0;
                            read_req_sent <= 0;
                            victim_latched <= victim_way;
                            // Latch write info for write-allocate
                            miss_is_write <= i_req_wen;
                            miss_offset <= req_offset;
                            miss_wdata <= i_req_wdata;
                            miss_mask <= i_req_mask;
                        end
                    end
                end

                S_ALLOCATE: begin
                    // Clear pending write if memory becomes ready
                    if (pending_write && i_mem_ready && read_req_sent && !i_mem_valid) begin
                        pending_write <= 1'b0;
                    end
                    
                    // 1. Send Request
                    if (!read_req_sent) begin
                        if (i_mem_ready) begin
                            read_req_sent <= 1'b1;
                        end
                    end 
                    // 2. Wait for Data
                    else begin
                        if (i_mem_valid) begin
                            // Write to cache (with write-allocate merging if applicable)
                            if (victim_latched == 0) datas0[req_set][refill_cnt] <= alloc_data_to_write;
                            else                     datas1[req_set][refill_cnt] <= alloc_data_to_write;
                            
                            // Latch merged data for write-through when we write the target word
                            if (miss_is_write && refill_cnt == miss_offset) begin
                                pending_data <= alloc_data_to_write;
                            end
                            
                            refill_cnt <= refill_cnt + 1;
                            read_req_sent <= 1'b0;

                            // Check completion (after 4th word)
                            if (refill_cnt == 2'd3) begin
                                if (victim_latched == 0) begin
                                    tags0[req_set] <= req_tag;
                                    valid[req_set][0] <= 1'b1;
                                    lru[req_set] <= 1'b0; // Way 0 is MRU
                                end else begin
                                    tags1[req_set] <= req_tag;
                                    valid[req_set][1] <= 1'b1;
                                    lru[req_set] <= 1'b1; // Way 1 is MRU
                                end
                                
                                // Write-allocate: set up pending write for write-through
                                if (miss_is_write) begin
                                    pending_write <= 1'b1;
                                    pending_addr <= {req_tag, req_set, miss_offset, 2'b00};
                                    // pending_data was set when we wrote the merged word
                                end
                                
                                state <= S_IDLE;
                            end
                        end
                    end
                end

                S_WRITE_WAIT: begin
                    // Clear pending write if possible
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

    // Busy: Assert during Miss (Allocation) or Write Stall (Wait)
    // Write hits always complete immediately from CPU perspective
    assign o_busy = (state != S_IDLE) || 
                    ((i_req_ren || i_req_wen) && !hit);

    // Memory Address
    // ALLOCATE: Burst addresses derived from cnt
    // Pending: Use buffered address
    // Otherwise: Pass through CPU request
    assign o_mem_addr = (state == S_ALLOCATE) ? {req_tag, req_set, refill_cnt, 2'b00} :
                        (pending_write && i_mem_ready) ? pending_addr : i_req_addr;

    // Memory Read Enable
    // Only in ALLOCATE when sending a new request
    assign o_mem_ren = (state == S_ALLOCATE && !read_req_sent);

    // Memory Write Enable
    // Priority: pending write-through, then current write hit
    assign o_mem_wen = (state == S_WRITE_WAIT) || 
                       (pending_write && i_mem_ready) ||
                       (state == S_IDLE && i_req_wen && hit && !pending_write && i_mem_ready);

    // Memory Write Data
    // Use pending data if completing pending write, otherwise use current masked data
    assign o_mem_wdata = (pending_write && i_mem_ready) ? pending_data : wdata_masked;

endmodule
`default_nettype wire