`ifndef HW2_MATVEC_COMPACT_V
`define HW2_MATVEC_COMPACT_V
`include "hw2_dw_fp.v"
module hw2_matvec_compact #(parameter STAGES=4) (input clk,input rstn,input valid,input [127:0] q,
 input [511:0] matrix,output out_valid,output [127:0] result);
 `include "hw2_fp_functions.vh"
 reg [STAGES-1:0] v;
 reg [31:0] products[0:15],s1[0:3],s2[0:3],s3[0:3];
 reg [31:0] p2d[0:3],p3d1[0:3],p3d2[0:3];
 integer r,c;
 wire [31:0] dw_products[0:15],dw_s1[0:3],dw_s2[0:3],dw_s3[0:3];
 genvar dr,dc;
 generate for(dr=0;dr<4;dr=dr+1) begin: dw_rows
  for(dc=0;dc<4;dc=dc+1) begin: dw_columns
   hw2_dw_fp #(.OP(2)) product(matrix[(dr*4+dc)*32 +:32],q[dc*32 +:32],dw_products[dr*4+dc]);
  end
  hw2_dw_fp #(.OP(0)) sum1((STAGES==1)?dw_products[dr*4]:products[dr*4],
   (STAGES==1)?dw_products[dr*4+1]:products[dr*4+1],dw_s1[dr]);
  // Only register boundaries move. Every original FP32 node still rounds.
  hw2_dw_fp #(.OP(0)) sum2((STAGES==4)?s1[dr]:dw_s1[dr],
   (STAGES==4)?p2d[dr]:((STAGES==1)?dw_products[dr*4+2]:products[dr*4+2]),dw_s2[dr]);
  hw2_dw_fp #(.OP(0)) sum3((STAGES<=2)?dw_s2[dr]:s2[dr],
   (STAGES==1)?dw_products[dr*4+3]:((STAGES==2)?products[dr*4+3]:p3d2[dr]),dw_s3[dr]);
 end endgenerate

 assign out_valid=v[STAGES-1];assign result={s3[3],s3[2],s3[1],s3[0]};
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   v<=0;
   for(r=0;r<16;r=r+1) products[r]<=0;
   for(r=0;r<4;r=r+1) begin
    s1[r]<=0;s2[r]<=0;s3[r]<=0;p2d[r]<=0;p3d1[r]<=0;p3d2[r]<=0;
   end
  end
  else begin
   v<=(v<<1)|valid;
   if(valid) for(r=0;r<4;r=r+1) for(c=0;c<4;c=c+1)
    products[r*4+c]<=dw_products[r*4+c];
   if(STAGES==1) begin
    if(valid) for(r=0;r<4;r=r+1) s3[r]<=dw_s3[r];
   end else if(STAGES==4) begin
    if(v[0]) for(r=0;r<4;r=r+1) begin
     s1[r]<=dw_s1[r];
     p2d[r]<=products[r*4+2];p3d1[r]<=products[r*4+3];
    end
    if(v[1]) for(r=0;r<4;r=r+1) begin
     s2[r]<=dw_s2[r];p3d2[r]<=p3d1[r];
    end
    if(v[2]) for(r=0;r<4;r=r+1) s3[r]<=dw_s3[r];
   end else if(STAGES==3) begin
    if(v[0]) for(r=0;r<4;r=r+1) begin
     s2[r]<=dw_s2[r];p3d2[r]<=products[r*4+3];
    end
    if(v[1]) for(r=0;r<4;r=r+1) s3[r]<=dw_s3[r];
   end else begin
    if(v[0]) for(r=0;r<4;r=r+1) s3[r]<=dw_s3[r];
   end
  end
 end
endmodule
`endif
