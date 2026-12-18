`ifndef HW2_VERTEX_GROUPED_V
`define HW2_VERTEX_GROUPED_V
`include "hw2_matvec_compact.v"
module hw2_vertex_grouped #(parameter MATVEC_STAGES=4) (input clk,input rstn,input valid,input [15:0] tag,
 input [31:0] x,y,z,input [1023:0] matrix,input [7:0] width,height,
 output out_valid,output [15:0] out_tag,output [63:0] xy,output [11:0] pipe_valid,output idle);
 `include "hw2_fp_functions.vh"
 wire vv,pv;wire [127:0] view,clip;
 reg [11:0] v;reg [15:0] tags[0:11];
 localparam TOTAL_STAGES=2*MATVEC_STAGES+4;
 localparam [11:0] VALID_MASK=12'hfff>>(12-TOTAL_STAGES);
 reg [63:0] div0,center,half,screen;
 integer j;
 wire [63:0] dw_div,dw_center,dw_half,dw_screen;
 hw2_dw_fp #(.OP(3)) divide_x(clip[31:0],clip[127:96],dw_div[31:0]);
 hw2_dw_fp #(.OP(3)) divide_y(clip[63:32],clip[127:96],dw_div[63:32]);
 hw2_dw_fp #(.OP(0)) center_x(div0[31:0],32'h3f800000,dw_center[31:0]);
 hw2_dw_fp #(.OP(1)) center_y(32'h3f800000,div0[63:32],dw_center[63:32]);
 hw2_dw_fp #(.OP(2)) half_x(center[31:0],32'h3f000000,dw_half[31:0]);
 hw2_dw_fp #(.OP(2)) half_y(center[63:32],32'h3f000000,dw_half[63:32]);
 hw2_dw_fp #(.OP(2)) screen_x(half[31:0],fp_uint({8'b0,width}),dw_screen[31:0]);
 hw2_dw_fp #(.OP(2)) screen_y(half[63:32],fp_uint({8'b0,height}),dw_screen[63:32]);

 hw2_matvec_compact #(.STAGES(MATVEC_STAGES)) mv(clk,rstn,valid,{32'h3f800000,z,y,x},matrix[511:0],vv,view);
 hw2_matvec_compact #(.STAGES(MATVEC_STAGES)) mp(clk,rstn,vv,view,matrix[1023:512],pv,clip);
 assign out_valid=v[TOTAL_STAGES-1];assign out_tag=tags[TOTAL_STAGES-1];assign xy=screen;
 assign pipe_valid=v;assign idle=(v==0);
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   v<=0;div0<=0;center<=0;half<=0;screen<=0;
   for(j=0;j<12;j=j+1) tags[j]<=0;
  end
  else begin
   v<=({v[10:0],valid}&VALID_MASK);
   if(valid) tags[0]<=tag;
   for(j=1;j<TOTAL_STAGES;j=j+1) if(v[j-1]) tags[j]<=tags[j-1];
   if(pv) div0<=dw_div;
   if(v[2*MATVEC_STAGES]) center<=dw_center;
   if(v[2*MATVEC_STAGES+1]) half<=dw_half;
   if(v[2*MATVEC_STAGES+2]) screen<=dw_screen;
  end
 end
endmodule
`endif
