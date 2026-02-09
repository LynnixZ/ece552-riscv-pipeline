`default_nettype none
module forwarding_unit (
    // consumer at EX
    input  wire [4:0] idex_rs1,
    input  wire [4:0] idex_rs2,

    // producer 1: EX/MEM
    input  wire       exmem_reg_write,
    input  wire       exmem_is_load,   // 1 when EX/MEM is a load (data not ready)
    input  wire [4:0] exmem_rd,

    // producer 2: MEM/WB
    input  wire       memwb_reg_write,
    input  wire [4:0] memwb_rd,

    // selects: 2'b00 = from ID/EX, 2'b01 = from EX/MEM, 2'b10 = from MEM/WB
    output reg  [1:0] sel_a,
    output reg  [1:0] sel_b,
    output reg  [1:0] sel_rs2_for_store
);
    // default
    always @* begin
        sel_a = 2'b00;
        sel_b = 2'b00;
        sel_rs2_for_store = 2'b00;

        // ---- ALU src A (rs1) ----
        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs1) && ~exmem_is_load)
            sel_a = 2'b01;  // from EX/MEM.alu_res (load data not ready)
        else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs1))
            sel_a = 2'b10;  // from MEM/WB (wb_data)

        // ---- ALU src B (rs2) ----
        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs2) && ~exmem_is_load)
            sel_b = 2'b01;
        else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs2))
            sel_b = 2'b10;

        // ---- store data (rs2) ----
        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs2) && ~exmem_is_load)
            sel_rs2_for_store = 2'b01;
        else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs2))
            sel_rs2_for_store = 2'b10;
    end
endmodule
`default_nettype wire
