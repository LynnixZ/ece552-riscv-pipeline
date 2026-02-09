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
    
    // Statistics outputs for benchmarking
    output reg         o_stat_read_bytes,   // Pulse: 4 bytes read from memory
    output reg         o_stat_write_bytes   // Pulse: 4 bytes written to memory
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
    reg [1:0] dirty [DEPTH - 1:0]; // Dirty bits for each way

    // FSM States
    localparam S_IDLE       = 3'd0;
    localparam S_WRITEBACK  = 3'd1;
    localparam S_ALLOCATE   = 3'd2;

    reg [2:0] state;
    reg [1:0] wb_cnt;         // Write-back counter (4 words)
    reg [1:0] refill_cnt;     // Refill counter (4 words)
    reg       victim_latched; // Latch which way we are filling/evicting
    reg       read_req_sent;  // Handshake flag for read requests
    reg [1:0] req_cnt;        // Request counter for ALLOCATE burst reads

    // Latched request info for processing during miss
    reg [T-1:0] req_tag_latched;
    reg [S-1:0] req_set_latched;
    reg [1:0]   req_offset_latched;
    reg         req_is_write;
    reg [31:0]  req_wdata_latched;
    reg [3:0]   req_mask_latched;

    // NEW: latch victim tag for writeback correctness
    reg [T-1:0] victim_tag_latched;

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

    // Victim Selection (only meaningful when we are in IDLE deciding on a miss)
    wire victim_way;
    assign victim_way = (!valid[req_set][0]) ? 1'b0 :
                        (!valid[req_set][1]) ? 1'b1 :
                        ~lru[req_set];

    // Write Masking Logic (safe because only used on write-hit path in IDLE)
    wire [31:0] current_cache_data = hit0 ? datas0[req_set][req_offset] : datas1[req_set][req_offset];
    wire [31:0] wdata_masked;

    assign wdata_masked[ 7: 0] = i_req_mask[0] ? i_req_wdata[ 7: 0] : current_cache_data[ 7: 0];
    assign wdata_masked[15: 8] = i_req_mask[1] ? i_req_wdata[15: 8] : current_cache_data[15: 8];
    assign wdata_masked[23:16] = i_req_mask[2] ? i_req_wdata[23:16] : current_cache_data[23:16];
    assign wdata_masked[31:24] = i_req_mask[3] ? i_req_wdata[31:24] : current_cache_data[31:24];

    // Write-allocate merge during refill
    wire [31:0] alloc_data_to_write;
    wire alloc_merge = req_is_write && (refill_cnt == req_offset_latched);

    assign alloc_data_to_write[ 7: 0] = (alloc_merge && req_mask_latched[0]) ? req_wdata_latched[ 7: 0] : i_mem_rdata[ 7: 0];
    assign alloc_data_to_write[15: 8] = (alloc_merge && req_mask_latched[1]) ? req_wdata_latched[15: 8] : i_mem_rdata[15: 8];
    assign alloc_data_to_write[23:16] = (alloc_merge && req_mask_latched[2]) ? req_wdata_latched[23:16] : i_mem_rdata[23:16];
    assign alloc_data_to_write[31:24] = (alloc_merge && req_mask_latched[3]) ? req_wdata_latched[31:24] : i_mem_rdata[31:24];

    integer i;

    always @(posedge i_clk) begin
        // Default: pulse signals are low
        o_stat_read_bytes  <= 1'b0;
        o_stat_write_bytes <= 1'b0;
        
        if (i_rst) begin
            state <= S_IDLE;
            wb_cnt <= 0;
            refill_cnt <= 0;
            victim_latched <= 0;
            read_req_sent <= 0;
            req_cnt <= 0;

            req_tag_latched <= 0;
            req_set_latched <= 0;
            req_offset_latched <= 0;
            req_is_write <= 0;
            req_wdata_latched <= 0;
            req_mask_latched <= 0;

            victim_tag_latched <= 0;

            for (i = 0; i < DEPTH; i = i + 1) begin
                valid[i] <= 2'b00;
                lru[i]   <= 1'b0;
                dirty[i] <= 2'b00;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    if (i_req_ren || i_req_wen) begin
                        if (hit) begin
                            // --- HIT ---
                            lru[req_set] <= hit0 ? 1'b0 : 1'b1;

                            if (i_req_wen) begin
                                // Write hit: update cache + mark dirty (WRITE-BACK)
                                if (hit0) begin
                                    datas0[req_set][req_offset] <= wdata_masked;
                                    dirty[req_set][0] <= 1'b1;
                                end else begin
                                    datas1[req_set][req_offset] <= wdata_masked;
                                    dirty[req_set][1] <= 1'b1;
                                end
                                // NO memory write on write hit (write-back policy)
                            end
                        end else begin
                            // --- MISS ---
                            // Latch request
                            req_tag_latched    <= req_tag;
                            req_set_latched    <= req_set;
                            req_offset_latched <= req_offset;
                            req_is_write       <= i_req_wen;
                            req_wdata_latched  <= i_req_wdata;
                            req_mask_latched   <= i_req_mask;

                            // Latch victim way and victim tag (CRITICAL FIX)
                            victim_latched     <= victim_way;
                            victim_tag_latched <= (victim_way == 1'b0) ? tags0[req_set] : tags1[req_set];

                            // If victim is valid+dirty -> writeback first, else allocate immediately
                            if ( valid[req_set][victim_way] &&
                                 (victim_way ? dirty[req_set][1] : dirty[req_set][0]) ) begin
                                state  <= S_WRITEBACK;
                                wb_cnt <= 0;
                            end else begin
                                state <= S_ALLOCATE;
                                refill_cnt <= 0;
                                req_cnt <= 0;
                                read_req_sent <= 1'b0;
                            end
                        end
                    end
                end

                S_WRITEBACK: begin
                    // Write back dirty victim line: 4 word writes.
                    // One write accepted per cycle when i_mem_ready.
                    if (i_mem_ready) begin
                        wb_cnt <= wb_cnt + 1;
                        
                        // Pulse write statistics signal
                        o_stat_write_bytes <= 1'b1;

                        if (wb_cnt == 2'd3) begin
                            // After last word accepted, clear dirty for victim entry
                            if (victim_latched == 1'b0) dirty[req_set_latched][0] <= 1'b0;
                            else                        dirty[req_set_latched][1] <= 1'b0;

                            // Proceed to allocate
                            state <= S_ALLOCATE;
                            refill_cnt <= 0;
                            req_cnt <= 0;
                            read_req_sent <= 1'b0;
                        end
                    end
                end

                S_ALLOCATE: begin
                    // Send read requests for the 4 words of the new line
                    if (!read_req_sent) begin
                        if (i_mem_ready) begin
                            req_cnt <= req_cnt + 1;
                            if (req_cnt == 2'd3) begin
                                read_req_sent <= 1'b1;
                            end
                        end
                    end

                    // Receive data beats
                    if (i_mem_valid) begin
                        if (victim_latched == 1'b0) begin
                            datas0[req_set_latched][refill_cnt] <= alloc_data_to_write;
                        end else begin
                            datas1[req_set_latched][refill_cnt] <= alloc_data_to_write;
                        end

                        refill_cnt <= refill_cnt + 1;
                        
                        // Pulse read statistics signal
                        o_stat_read_bytes <= 1'b1;

                        if (refill_cnt == 2'd3) begin
                            // Install tag/valid/LRU and dirty
                            if (victim_latched == 1'b0) begin
                                tags0[req_set_latched] <= req_tag_latched;
                                valid[req_set_latched][0] <= 1'b1;
                                lru[req_set_latched] <= 1'b0;
                                dirty[req_set_latched][0] <= req_is_write; // write-allocate makes it dirty
                            end else begin
                                tags1[req_set_latched] <= req_tag_latched;
                                valid[req_set_latched][1] <= 1'b1;
                                lru[req_set_latched] <= 1'b1;
                                dirty[req_set_latched][1] <= req_is_write;
                            end

                            state <= S_IDLE;
                            read_req_sent <= 1'b0;
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    // Busy while handling miss (WB or refill), or if CPU is requesting and current address is a miss
    assign o_busy = (state != S_IDLE) || ((i_req_ren || i_req_wen) && !hit);

    // Memory address mux
    wire [31:0] wb_addr    = {victim_tag_latched, req_set_latched, wb_cnt, 2'b00};   
    wire [31:0] alloc_addr = {req_tag_latched,    req_set_latched, req_cnt, 2'b00};

    assign o_mem_addr = (state == S_WRITEBACK) ? wb_addr :
                        (state == S_ALLOCATE)  ? alloc_addr :
                        i_req_addr;

    // Memory command strobes (gated with ready)
    assign o_mem_ren = (state == S_ALLOCATE)  && !read_req_sent && i_mem_ready;
    assign o_mem_wen = (state == S_WRITEBACK) && i_mem_ready;

    // Memory write data for writeback (FIX: use wb_cnt)
    wire [31:0] wb_data = victim_latched ? datas1[req_set_latched][wb_cnt] :
                                          datas0[req_set_latched][wb_cnt];

    assign o_mem_wdata = wb_data;

endmodule

`default_nettype wire