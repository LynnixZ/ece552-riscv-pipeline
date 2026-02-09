`default_nettype none
module hazard_unit_step3 (
  // ID uses
  input  wire        id_uses_rs1,
  input  wire        id_uses_rs2,
  input  wire [4:0]  id_rs1,
  input  wire [4:0]  id_rs2,

  // producer in ID/EX
  input  wire        idex_mem_read,    // load in ID/EX
  input  wire [4:0]  idex_rd,

  // outputs (only load-use bubble)
  output wire        pc_en,        // 0 freezes PC
  output wire        if_id_en,     // 0 freezes IF/ID
  output wire        id_ex_flush   // 1 injects bubble into ID/EX
);
  // load-use hazard: consumer(ID) depends on load in ID/EX
  wire haz_lu_rs1 = id_uses_rs1 && idex_mem_read && (idex_rd != 5'd0) && (idex_rd == id_rs1);
  wire haz_lu_rs2 = id_uses_rs2 && idex_mem_read && (idex_rd != 5'd0) && (idex_rd == id_rs2);
  wire need_lu_stall = haz_lu_rs1 | haz_lu_rs2;

  assign pc_en      = ~need_lu_stall;
  assign if_id_en   = ~need_lu_stall;
  assign id_ex_flush=  need_lu_stall;
endmodule
`default_nettype wire
