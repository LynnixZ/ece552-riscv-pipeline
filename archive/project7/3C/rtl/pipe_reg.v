`default_nettype none

// pipe_reg.v 
module pipe_reg #(
  parameter W = 32
)(
  input  wire         clk,
  input  wire         rst,    
  input  wire         en,      
  input  wire         flush,   
  input  wire [W-1:0] din,
  output reg  [W-1:0] dout
);
  always @(posedge clk) begin
    if (rst)       dout <= {W{1'b0}};
    else if (en) begin
      if (flush)   dout <= {W{1'b0}};
      else         dout <= din;
    end
  end
endmodule

`default_nettype wire
