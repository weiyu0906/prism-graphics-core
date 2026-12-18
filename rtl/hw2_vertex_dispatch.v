`ifndef HW2_VERTEX_DISPATCH_V
`define HW2_VERTEX_DISPATCH_V
`include "hw2_vertex_grouped.v"
`include "hw2_vertex_early.v"
module hw2_vertex_dispatch #(parameter MATVEC_STAGES=4,DECOUPLED=0)
 (input clk,rstn,valid,input [15:0] tag,input [31:0] x,y,z,
 input [1023:0] matrix,input [7:0] width,height,
 output out_valid,output [15:0] out_tag,output [63:0] xy,
 input projection_ready,output input_ready,output idle);
 wire [11:0] v;
 generate if(DECOUPLED)begin: early_path
  hw2_vertex_early #(.MATVEC_STAGES(MATVEC_STAGES)) impl
   (clk,rstn,valid,tag,x,y,z,matrix,width,height,out_valid,out_tag,xy,projection_ready,input_ready,idle,v);
 end else begin: grouped_path
  hw2_vertex_grouped #(.MATVEC_STAGES(MATVEC_STAGES)) impl
   (clk,rstn,valid,tag,x,y,z,matrix,width,height,out_valid,out_tag,xy,v,idle);
  assign input_ready=1'b1;
 end endgenerate
endmodule
`endif
