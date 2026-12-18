`ifndef HW2_XY_STORE4_V
`define HW2_XY_STORE4_V
`include "hw2_storage.v"
// Logical 4R1W; retain the original one-edge reads and write bypass.
// Reset was explicitly authorized to satisfy the course reset style rule.
module hw2_xy_store4(input clk,input rstn,input we,input [15:0] wa,input [63:0] wd,
 input r0,input [15:0] a0,output reg [63:0] d0,
 input r1,input [15:0] a1,output reg [63:0] d1,
 input r2,input [15:0] a2,output reg [63:0] d2,
 input r3,input [15:0] a3,output reg [63:0] d3);
 wire [255:0] read_data;
 hw2_banked_store #(.WIDTH(64),.AW(16),.RP(4)) payload
  (clk,rstn,we,wa,wd,{a3,a2,a1,a0},read_data);
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin d0<=0;d1<=0;d2<=0;d3<=0;end
  else begin
   if(r0) d0<=(we && wa==a0)?wd:read_data[63:0];
   if(r1) d1<=(we && wa==a1)?wd:read_data[127:64];
   if(r2) d2<=(we && wa==a2)?wd:read_data[191:128];
   if(r3) d3<=(we && wa==a3)?wd:read_data[255:192];
  end
 end
endmodule
`endif
