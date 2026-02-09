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
    
    // Miss Output
    output wire        o_miss
);

    // =========================================================================
    // Parameters (Configured for 4-way, 32-byte block, 1KB Total)
    // =========================================================================
    // Block Size: 32 Bytes (2^5) -> Offset = 5 bits
    // Total Size: 1024 Bytes
    // Ways: 4
    // Sets: 1024 / (4 * 32) = 8 Sets -> Set Index = 3 bits
    localparam O = 5;            
    localparam S = 3;            
    localparam W = 4;            
    
    // Derived Parameters
    localparam DEPTH = 8;          // 2^S = 8 sets
    localparam T = 24;             // 32 - 5 - 3 = 24 bit tag
    localparam D = 8;              // 32 Bytes / 4 Bytes per word = 8 words
    localparam CNT_W = 3;          // We need 3 bits to count 0..7 (8 words)

    // =========================================================================
    // Internal Arrays (4 Ways)
    // =========================================================================
    reg [31:0] datas0 [DEPTH - 1:0][D - 1:0];
    reg [31:0] datas1 [DEPTH - 1:0][D - 1:0];
    reg [31:0] datas2 [DEPTH - 1:0][D - 1:0];
    reg [31:0] datas3 [DEPTH - 1:0][D - 1:0];
    
    reg [T - 1:0] tags0  [DEPTH - 1:0];
    reg [T - 1:0] tags1  [DEPTH - 1:0];
    reg [T - 1:0] tags2  [DEPTH - 1:0];
    reg [T - 1:0] tags3  [DEPTH - 1:0];
    
    reg [3:0] valid [DEPTH - 1:0];
    reg [2:0] lru [DEPTH - 1:0]; 

    // =========================================================================
    // FSM & Registers
    // =========================================================================
    localparam S_IDLE       = 2'd0;
    localparam S_ALLOCATE   = 2'd1;
    localparam S_WRITE_WAIT = 2'd2;

    reg [1:0] state;
    reg [CNT_W-1:0] refill_cnt; // Explicit width: 3 bits
    reg [1:0] victim_latched; 
    reg       read_req_sent;
    
    reg        pending_write;
    reg [31:0] pending_addr;
    reg [31:0] pending_data;
    
    reg        miss_is_write;
    reg [CNT_W-1:0] miss_offset; // Explicit width: 3 bits
    reg [31:0] miss_wdata;
    reg [3:0]  miss_mask;

    // Address Decoding
    // Address Structure: [Tag (24) | Set (3) | Word (3) | Byte (2)]
    wire [T-1:0] req_tag;
    wire [S-1:0] req_set;
    wire [CNT_W-1:0] req_offset;

    assign req_tag    = i_req_addr[31 : 8]; // 32 - 24 = 8
    assign req_set    = i_req_addr[ 7 : 5]; // 8 - 3 = 5
    assign req_offset = i_req_addr[ 4 : 2]; // 5 - 3 = 2

    // =========================================================================
    // Hit Detection
    // =========================================================================
    wire hit0, hit1, hit2, hit3, hit;
    assign hit0 = valid[req_set][0] && (tags0[req_set] == req_tag);
    assign hit1 = valid[req_set][1] && (tags1[req_set] == req_tag);
    assign hit2 = valid[req_set][2] && (tags2[req_set] == req_tag);
    assign hit3 = valid[req_set][3] && (tags3[req_set] == req_tag);
    assign hit  = hit0 | hit1 | hit2 | hit3;

    // Read Data Output Mux
    assign o_res_rdata = hit0 ? datas0[req_set][req_offset] : 
                         hit1 ? datas1[req_set][req_offset] : 
                         hit2 ? datas2[req_set][req_offset] :
                         hit3 ? datas3[req_set][req_offset] : 32'd0;

    // =========================================================================
    // Victim Selection (Tree PLRU)
    // =========================================================================
    wire [1:0] victim_way;
    assign victim_way = 
        (!valid[req_set][0]) ? 2'd0 :
        (!valid[req_set][1]) ? 2'd1 :
        (!valid[req_set][2]) ? 2'd2 :
        (!valid[req_set][3]) ? 2'd3 :
        (lru[req_set][0] == 1'b0) ? 
            (lru[req_set][1] == 1'b0 ? 2'd0 : 2'd1) : 
            (lru[req_set][2] == 1'b0 ? 2'd2 : 2'd3);

    // =========================================================================
    // Write Masking & Merge
    // =========================================================================
    wire [31:0] current_cache_data = 
        hit0 ? datas0[req_set][req_offset] : 
        hit1 ? datas1[req_set][req_offset] :
        hit2 ? datas2[req_set][req_offset] :
               datas3[req_set][req_offset];

    wire [31:0] wdata_masked;
    assign wdata_masked[ 7: 0] = i_req_mask[0] ? i_req_wdata[ 7: 0] : current_cache_data[ 7: 0];
    assign wdata_masked[15: 8] = i_req_mask[1] ? i_req_wdata[15: 8] : current_cache_data[15: 8];
    assign wdata_masked[23:16] = i_req_mask[2] ? i_req_wdata[23:16] : current_cache_data[23:16];
    assign wdata_masked[31:24] = i_req_mask[3] ? i_req_wdata[31:24] : current_cache_data[31:24];

    wire [31:0] alloc_data_to_write;
    wire alloc_merge = miss_is_write && (refill_cnt == miss_offset);
    assign alloc_data_to_write[ 7: 0] = alloc_merge && miss_mask[0] ? miss_wdata[ 7: 0] : i_mem_rdata[ 7: 0];
    assign alloc_data_to_write[15: 8] = alloc_merge && miss_mask[1] ? miss_wdata[15: 8] : i_mem_rdata[15: 8];
    assign alloc_data_to_write[23:16] = alloc_merge && miss_mask[2] ? miss_wdata[23:16] : i_mem_rdata[23:16];
    assign alloc_data_to_write[31:24] = alloc_merge && miss_mask[3] ? miss_wdata[31:24] : i_mem_rdata[31:24];

    integer i;

    // =========================================================================
    // Main FSM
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
            for (i = 0; i < DEPTH; i = i + 1) begin
                valid[i] <= 4'b0000;
                lru[i]   <= 3'b000;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    if (pending_write && i_mem_ready) begin
                        pending_write <= 1'b0;
                    end
                    
                    if (i_req_ren || i_req_wen) begin
                        if (hit) begin
                            // Update PLRU
                            if (hit0) begin
                                lru[req_set][0] <= 1'b1; 
                                lru[req_set][1] <= 1'b1; 
                            end else if (hit1) begin
                                lru[req_set][0] <= 1'b1; 
                                lru[req_set][1] <= 1'b0; 
                            end else if (hit2) begin
                                lru[req_set][0] <= 1'b0; 
                                lru[req_set][2] <= 1'b1; 
                            end else if (hit3) begin
                                lru[req_set][0] <= 1'b0; 
                                lru[req_set][2] <= 1'b0; 
                            end

                            if (i_req_wen) begin
                                if      (hit0) datas0[req_set][req_offset] <= wdata_masked;
                                else if (hit1) datas1[req_set][req_offset] <= wdata_masked;
                                else if (hit2) datas2[req_set][req_offset] <= wdata_masked;
                                else           datas3[req_set][req_offset] <= wdata_masked;
                                
                                if (!pending_write && !i_mem_ready) begin
                                    pending_write <= 1'b1;
                                    pending_addr <= i_req_addr;
                                    pending_data <= wdata_masked;
                                end
                            end
                        end else begin
                            state <= S_ALLOCATE;
                            refill_cnt <= 0;
                            read_req_sent <= 0;
                            victim_latched <= victim_way;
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
                    end 
                    else begin
                        if (i_mem_valid) begin
                            case (victim_latched)
                                2'd0: datas0[req_set][refill_cnt] <= alloc_data_to_write;
                                2'd1: datas1[req_set][refill_cnt] <= alloc_data_to_write;
                                2'd2: datas2[req_set][refill_cnt] <= alloc_data_to_write;
                                2'd3: datas3[req_set][refill_cnt] <= alloc_data_to_write;
                            endcase
                            
                            if (miss_is_write && refill_cnt == miss_offset) begin
                                pending_data <= alloc_data_to_write;
                            end
                            
                            refill_cnt <= refill_cnt + 1;
                            read_req_sent <= 1'b0;

                            // **FIXED**: Compare explicitly against 7 (last word index)
                            if (refill_cnt == 3'd7) begin
                                case (victim_latched)
                                    2'd0: begin
                                        tags0[req_set] <= req_tag;
                                        valid[req_set][0] <= 1'b1;
                                        lru[req_set][0] <= 1'b1; 
                                        lru[req_set][1] <= 1'b1;
                                    end
                                    2'd1: begin
                                        tags1[req_set] <= req_tag;
                                        valid[req_set][1] <= 1'b1;
                                        lru[req_set][0] <= 1'b1;
                                        lru[req_set][1] <= 1'b0;
                                    end
                                    2'd2: begin
                                        tags2[req_set] <= req_tag;
                                        valid[req_set][2] <= 1'b1;
                                        lru[req_set][0] <= 1'b0;
                                        lru[req_set][2] <= 1'b1;
                                    end
                                    2'd3: begin
                                        tags3[req_set] <= req_tag;
                                        valid[req_set][3] <= 1'b1;
                                        lru[req_set][0] <= 1'b0;
                                        lru[req_set][2] <= 1'b0;
                                    end
                                endcase
                                
                                if (miss_is_write) begin
                                    pending_write <= 1'b1;
                                    // Reconstruct Address: Tag(24) | Set(3) | Offset(3) | Byte(2)
                                    pending_addr <= {req_tag, req_set, miss_offset, 2'b00};
                                end
                                
                                state <= S_IDLE;
                            end
                        end
                    end
                end

                S_WRITE_WAIT: begin
                    if (pending_write && i_mem_ready) pending_write <= 1'b0;
                    if (i_mem_ready) state <= S_IDLE;
                end
            endcase
        end
    end

    // --- Output Assignments ---

    assign o_busy = (state != S_IDLE) || ((i_req_ren || i_req_wen) && !hit);

    // Burst Address Generation
    // Tag(24) | Set(3) | Word(3) | Byte(2) = 32 bits
    assign o_mem_addr = (state == S_ALLOCATE) ? {req_tag, req_set, refill_cnt, 2'b00} :
                        (pending_write && i_mem_ready) ? pending_addr : i_req_addr;

    assign o_mem_ren = (state == S_ALLOCATE && !read_req_sent);

    assign o_mem_wen = (state == S_WRITE_WAIT) || 
                       (pending_write && i_mem_ready) ||
                       (state == S_IDLE && i_req_wen && hit && !pending_write && i_mem_ready);

    assign o_mem_wdata = (pending_write && i_mem_ready) ? pending_data : wdata_masked;

    assign o_miss = (state == S_IDLE) && (i_req_ren || i_req_wen) && !hit;

endmodule
`default_nettype wire