`ifndef HW2_VERTEX_EARLY_V
`define HW2_VERTEX_EARLY_V
`include "hw2_matvec_compact.v"
`include "hw2_fifo.v"
module hw2_vertex_early #(parameter MATVEC_STAGES=4,VIEW_AW=4)
 (input clk,rstn,valid,input [15:0] tag,input [31:0] x,y,z,
 input [1023:0] matrix,input [7:0] width,height,
 output out_valid,output [15:0] out_tag,output [63:0] xy,
 input projection_ready,output input_ready,output idle,output [11:0] pipe_valid);
 `include "hw2_fp_functions.vh"
 localparam VIEW_DEPTH=1<<VIEW_AW;
 localparam POST_STAGES=MATVEC_STAGES+4;
 localparam [11:0] VALID_MASK=12'hfff>>(12-POST_STAGES);
 wire vv,pv;wire [127:0] view,clip;
 reg [MATVEC_STAGES-1:0] mv_v;
 reg [15:0] mv_tags[0:MATVEC_STAGES-1];
 reg [VIEW_AW:0] reserved;
 wire [143:0] view_head;wire view_empty,view_full;
 wire [VIEW_AW:0] view_count;
 wire view_pop=projection_ready && !view_empty;
 wire view_bypass=projection_ready && view_empty && vv;
 wire view_push=vv && !view_bypass;
 wire mp_input_valid=view_pop || view_bypass;
 wire [127:0] mp_input_view=view_empty?view:view_head[127:0];
 wire [15:0] mp_input_tag=view_empty?mv_tags[MATVEC_STAGES-1]:view_head[143:128];
 assign input_ready=(reserved<VIEW_DEPTH) || mp_input_valid;
 wire input_accept=valid && input_ready;
 hw2_fifo #(.WIDTH(144),.DEPTH(VIEW_DEPTH),.AW(VIEW_AW),.CW(VIEW_AW+1)) views
  (clk,rstn,view_push,{mv_tags[MATVEC_STAGES-1],view},view_pop,view_head,view_empty,view_full,view_count);
 hw2_matvec_compact #(.STAGES(MATVEC_STAGES)) mv
  (clk,rstn,input_accept,{32'h3f800000,z,y,x},matrix[511:0],vv,view);
 hw2_matvec_compact #(.STAGES(MATVEC_STAGES)) mp
  (clk,rstn,mp_input_valid,mp_input_view,matrix[1023:512],pv,clip);
 reg [11:0] v;reg [15:0] tags[0:11];
 reg [63:0] div0,center,half,screen;
 wire [63:0] dw_div,dw_center,dw_half,dw_screen;
 hw2_dw_fp #(.OP(3)) divide_x(clip[31:0],clip[127:96],dw_div[31:0]);
 hw2_dw_fp #(.OP(3)) divide_y(clip[63:32],clip[127:96],dw_div[63:32]);
 hw2_dw_fp #(.OP(0)) center_x(div0[31:0],32'h3f800000,dw_center[31:0]);
 hw2_dw_fp #(.OP(1)) center_y(32'h3f800000,div0[63:32],dw_center[63:32]);
 hw2_dw_fp #(.OP(2)) half_x(center[31:0],32'h3f000000,dw_half[31:0]);
 hw2_dw_fp #(.OP(2)) half_y(center[63:32],32'h3f000000,dw_half[63:32]);
 hw2_dw_fp #(.OP(2)) screen_x(half[31:0],fp_uint({8'b0,width}),dw_screen[31:0]);
 hw2_dw_fp #(.OP(2)) screen_y(half[63:32],fp_uint({8'b0,height}),dw_screen[63:32]);
 assign out_valid=v[POST_STAGES-1];assign out_tag=tags[POST_STAGES-1];assign xy=screen;
 assign pipe_valid=v;
 assign idle=(reserved==0 && mv_v==0 && view_empty && v==0);
 integer j;
 always @(posedge clk or negedge rstn) begin
  if(!rstn)begin
   mv_v<=0;reserved<=0;v<=0;div0<=0;center<=0;half<=0;screen<=0;
   for(j=0;j<MATVEC_STAGES;j=j+1)mv_tags[j]<=0;
   for(j=0;j<12;j=j+1)tags[j]<=0;
  end else begin
   mv_v<=(mv_v<<1)|input_accept;
   if(input_accept)mv_tags[0]<=tag;
   for(j=1;j<MATVEC_STAGES;j=j+1)if(mv_v[j-1])mv_tags[j]<=mv_tags[j-1];
   case({input_accept,mp_input_valid})
    2'b10:reserved<=reserved+1'b1;
    2'b01:reserved<=reserved-1'b1;
    default:begin end
   endcase
   v<=({v[10:0],mp_input_valid}&VALID_MASK);
   if(mp_input_valid)tags[0]<=mp_input_tag;
   for(j=1;j<POST_STAGES;j=j+1)if(v[j-1])tags[j]<=tags[j-1];
   if(pv)div0<=dw_div;
   if(v[MATVEC_STAGES])center<=dw_center;
   if(v[MATVEC_STAGES+1])half<=dw_half;
   if(v[MATVEC_STAGES+2])screen<=dw_screen;
  end
 end
endmodule
`endif
