`default_nettype none

module writeback (
    input  wire [31:0] i_alu_result,
    input  wire [31:0] i_pc_plus_4,
    input  wire [ 1:0] i_mem_to_reg,
    input  wire [31:0] i_dmem_rdata,
    input  wire [ 1:0] i_mem_size,
    input  wire [1:0]  i_addr_offset,
    input  wire        i_mem_unsigned,
    output reg  [31:0] o_wb_data,
    output wire        o_unaligned_access
);

    // Load data shifting and extension (complete cases)
    reg [31:0] mem_result;
    
    always @(*) begin
        case (i_mem_size)
            2'b00: begin  // Byte
                case (i_addr_offset)
                    2'b00: begin
                        if (i_mem_unsigned)
                            mem_result = {24'b0, i_dmem_rdata[7:0]};
                        else
                            mem_result = {{24{i_dmem_rdata[7]}}, i_dmem_rdata[7:0]};
                    end
                    2'b01: begin
                        if (i_mem_unsigned)
                            mem_result = {24'b0, i_dmem_rdata[15:8]};
                        else
                            mem_result = {{24{i_dmem_rdata[15]}}, i_dmem_rdata[15:8]};
                    end
                    2'b10: begin
                        if (i_mem_unsigned)
                            mem_result = {24'b0, i_dmem_rdata[23:16]};
                        else
                            mem_result = {{24{i_dmem_rdata[23]}}, i_dmem_rdata[23:16]};
                    end
                    2'b11: begin
                        if (i_mem_unsigned)
                            mem_result = {24'b0, i_dmem_rdata[31:24]};
                        else
                            mem_result = {{24{i_dmem_rdata[31]}}, i_dmem_rdata[31:24]};
                    end
                    default: mem_result = 32'd0;
                endcase
            end
            2'b01: begin  // Halfword
                case (i_addr_offset[1])
                    1'b0: begin  // Low half (offset 0 or 1)
                        if (i_mem_unsigned)
                            mem_result = {16'b0, i_dmem_rdata[15:0]};
                        else
                            mem_result = {{16{i_dmem_rdata[15]}}, i_dmem_rdata[15:0]};
                    end
                    1'b1: begin  // High half (offset 2 or 3)
                        if (i_mem_unsigned)
                            mem_result = {16'b0, i_dmem_rdata[31:16]};
                        else
                            mem_result = {{16{i_dmem_rdata[31]}}, i_dmem_rdata[31:16]};
                    end
                endcase
            end
            2'b10: begin  // Word
                mem_result = i_dmem_rdata;
            end
            default: begin
                mem_result = 32'd0;
            end
        endcase
    end
    
    
    // Unaligned access detection

    // Writeback multiplexer
    always @(*) begin
        case (i_mem_to_reg)
            2'b00:   o_wb_data = i_alu_result;  // ALU result
            2'b01:   o_wb_data = mem_result;  // Memory data
            2'b10:   o_wb_data = i_pc_plus_4;   // PC+4 (for JAL/JALR)
            default: o_wb_data = i_alu_result;
        endcase
    end

endmodule

`default_nettype wire