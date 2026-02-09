`default_nettype none

module memory (
    input  wire [31:0] i_alu_result,
    input  wire [31:0] i_mem_wdata,
    input  wire        i_mem_read,
    input  wire        i_mem_write,
    input  wire [ 1:0] i_mem_size,
    input  wire        i_mem_unsigned,
    input  wire [31:0] i_dmem_rdata,
    output wire [31:0] o_dmem_addr,
    output wire        o_dmem_ren,
    output wire        o_dmem_wen,
    output wire [31:0] o_dmem_wdata,
    output wire [ 3:0] o_dmem_mask,
    output wire [31:0] o_mem_result,
    output wire        o_unaligned_access
);

    wire [31:0] addr = i_alu_result;
    wire [1:0] addr_offset = addr[1:0];
    
    // Aligned address (clear lower 2 bits)
    assign o_dmem_addr = {addr[31:2], 2'b00};
    
    // Memory control signals
    assign o_dmem_ren = i_mem_read;
    assign o_dmem_wen = i_mem_write;
    
    // Store data masking and shifting (sign-extend left/zero right to match trace)
    reg [31:0] shifted_wdata;
    reg [3:0] write_mask;
    
    always @(*) begin
        case (i_mem_size)
            2'b00: begin  // Byte
                case (addr_offset)
                    2'b00: begin
                        shifted_wdata = {{24{i_mem_wdata[7]}}, i_mem_wdata[7:0]};
                        write_mask = 4'b0001;
                    end
                    2'b01: begin
                        shifted_wdata = {{16{i_mem_wdata[7]}}, i_mem_wdata[7:0], 8'b0};
                        write_mask = 4'b0010;
                    end
                    2'b10: begin
                        shifted_wdata = {{8{i_mem_wdata[7]}}, i_mem_wdata[7:0], 16'b0};
                        write_mask = 4'b0100;
                    end
                    2'b11: begin
                        shifted_wdata = {i_mem_wdata[7:0], {24{i_mem_wdata[7]}}};
                        write_mask = 4'b1000;
                    end
                endcase
            end
            2'b01: begin  // Halfword
                case (addr_offset[1])
                    1'b0: begin  // Low half (offset 0 or 1; sign-extend high)
                        shifted_wdata = {{16{i_mem_wdata[15]}}, i_mem_wdata[15:0]};
                        write_mask = 4'b0011;
                    end
                    1'b1: begin  // High half (offset 2 or 3; zero low)
                        shifted_wdata = {i_mem_wdata[15:0], 16'b0};
                        write_mask = 4'b1100;
                    end
                endcase
            end
            2'b10: begin  // Word
                shifted_wdata = i_mem_wdata;
                write_mask = 4'b1111;
            end
            default: begin
                shifted_wdata = 32'd0;
                write_mask = 4'b0000;
            end
        endcase
    end
    
    assign o_dmem_wdata = shifted_wdata;
    assign o_dmem_mask = write_mask;
    
    // Load data shifting and extension (complete cases)
    reg [31:0] load_result;
    
    always @(*) begin
        case (i_mem_size)
            2'b00: begin  // Byte
                case (addr_offset)
                    2'b00: begin
                        if (i_mem_unsigned)
                            load_result = {24'b0, i_dmem_rdata[7:0]};
                        else
                            load_result = {{24{i_dmem_rdata[7]}}, i_dmem_rdata[7:0]};
                    end
                    2'b01: begin
                        if (i_mem_unsigned)
                            load_result = {24'b0, i_dmem_rdata[15:8]};
                        else
                            load_result = {{24{i_dmem_rdata[15]}}, i_dmem_rdata[15:8]};
                    end
                    2'b10: begin
                        if (i_mem_unsigned)
                            load_result = {24'b0, i_dmem_rdata[23:16]};
                        else
                            load_result = {{24{i_dmem_rdata[23]}}, i_dmem_rdata[23:16]};
                    end
                    2'b11: begin
                        if (i_mem_unsigned)
                            load_result = {24'b0, i_dmem_rdata[31:24]};
                        else
                            load_result = {{24{i_dmem_rdata[31]}}, i_dmem_rdata[31:24]};
                    end
                    default: load_result = 32'd0;
                endcase
            end
            2'b01: begin  // Halfword
                case (addr_offset[1])
                    1'b0: begin  // Low half (offset 0 or 1)
                        if (i_mem_unsigned)
                            load_result = {16'b0, i_dmem_rdata[15:0]};
                        else
                            load_result = {{16{i_dmem_rdata[15]}}, i_dmem_rdata[15:0]};
                    end
                    1'b1: begin  // High half (offset 2 or 3)
                        if (i_mem_unsigned)
                            load_result = {16'b0, i_dmem_rdata[31:16]};
                        else
                            load_result = {{16{i_dmem_rdata[31]}}, i_dmem_rdata[31:16]};
                    end
                endcase
            end
            2'b10: begin  // Word
                load_result = i_dmem_rdata;
            end
            default: begin
                load_result = 32'd0;
            end
        endcase
    end
    
    assign o_mem_result = load_result;
    
    // Unaligned access detection
    wire unaligned_halfword = (i_mem_size == 2'b01) && (addr[0] != 1'b0);
    wire unaligned_word = (i_mem_size == 2'b10) && (addr[1:0] != 2'b00);
    
    assign o_unaligned_access = (i_mem_read | i_mem_write) & (unaligned_halfword | unaligned_word);

endmodule

`default_nettype wire