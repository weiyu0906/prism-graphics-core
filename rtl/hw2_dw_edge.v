`ifndef HW2_DW_EDGE_V
`define HW2_DW_EDGE_V
`include "hw2_dw_fp.v"
// Exactly the O04 edge graph, with separately rounded DW operations.
module hw2_dw_edge(input [63:0] a,b,input [31:0] px,py,output [31:0] result);
 wire [31:0] d0,d1,dy,p0,p1,p2,sum01;
 hw2_dw_fp #(.OP(1)) sub0(b[63:32],py,d0);
 hw2_dw_fp #(.OP(1)) sub1(py,a[63:32],d1);
 hw2_dw_fp #(.OP(1)) sub2(a[63:32],b[63:32],dy);
 hw2_dw_fp #(.OP(2)) mul0(a[31:0],d0,p0);
 hw2_dw_fp #(.OP(2)) mul1(b[31:0],d1,p1);
 hw2_dw_fp #(.OP(2)) mul2(px,dy,p2);
 hw2_dw_fp #(.OP(0)) add0(p0,p1,sum01);
 hw2_dw_fp #(.OP(0)) add1(sum01,p2,result);
endmodule
module hw2_dw_coverage(input [191:0] triangle,input negative,
 input [7:0] x,y,output [2:0] flags);
 `include "hw2_fp_functions.vh"
 `include "hw2_geometry_functions.vh"
 wire [31:0] px=fp_center(x),py=fp_center(y);
 wire [31:0] edges[0:2];
 hw2_dw_edge e0(triangle[63:0],triangle[127:64],px,py,edges[0]);
 hw2_dw_edge e1(triangle[127:64],triangle[191:128],px,py,edges[1]);
 hw2_dw_edge e2(triangle[191:128],triangle[63:0],px,py,edges[2]);
 assign flags={edge_accept(edges[2],negative),edge_accept(edges[1],negative),edge_accept(edges[0],negative)};
endmodule
module hw2_dw_offscreen_edge(input [63:0] a,b,input [7:0] w,h,
 input negative,output reject);
 `include "hw2_fp_functions.vh"
 wire [8:0] last_x={1'b0,w}-9'd1,last_y={1'b0,h}-9'd1;
 wire [31:0] pxlo=fp_center(8'd0),pxhi=fp_center(last_x[7:0]);
 wire [31:0] pylo=fp_center(8'd0),pyhi=fp_center(last_y[7:0]);
 wire [31:0] d0lo,d0hi,d1lo,d1hi,dy,p0lo,p0hi,p1lo,p1hi,p2lo,p2hi,slo,shi,lo,hi;
 hw2_dw_fp #(.OP(1)) sub0(b[63:32],pyhi,d0lo);
 hw2_dw_fp #(.OP(1)) sub1(b[63:32],pylo,d0hi);
 hw2_dw_fp #(.OP(1)) sub2(pylo,a[63:32],d1lo);
 hw2_dw_fp #(.OP(1)) sub3(pyhi,a[63:32],d1hi);
 hw2_dw_fp #(.OP(1)) sub4(a[63:32],b[63:32],dy);
 hw2_dw_fp #(.OP(2)) mul0(a[31:0],a[31]?d0hi:d0lo,p0lo);
 hw2_dw_fp #(.OP(2)) mul1(a[31:0],a[31]?d0lo:d0hi,p0hi);
 hw2_dw_fp #(.OP(2)) mul2(b[31:0],b[31]?d1hi:d1lo,p1lo);
 hw2_dw_fp #(.OP(2)) mul3(b[31:0],b[31]?d1lo:d1hi,p1hi);
 hw2_dw_fp #(.OP(2)) mul4(dy[31]?pxhi:pxlo,dy,p2lo);
 hw2_dw_fp #(.OP(2)) mul5(dy[31]?pxlo:pxhi,dy,p2hi);
 hw2_dw_fp #(.OP(0)) add0(p0lo,p1lo,slo);
 hw2_dw_fp #(.OP(0)) add1(p0hi,p1hi,shi);
 hw2_dw_fp #(.OP(0)) add2(slo,p2lo,lo);
 hw2_dw_fp #(.OP(0)) add3(shi,p2hi,hi);
 wire finite=a[30:23]!=8'hff && a[62:55]!=8'hff && b[30:23]!=8'hff && b[62:55]!=8'hff &&
  d0lo[30:23]!=8'hff && d0hi[30:23]!=8'hff && d1lo[30:23]!=8'hff && d1hi[30:23]!=8'hff && dy[30:23]!=8'hff &&
  p0lo[30:23]!=8'hff && p0hi[30:23]!=8'hff && p1lo[30:23]!=8'hff && p1hi[30:23]!=8'hff &&
  p2lo[30:23]!=8'hff && p2hi[30:23]!=8'hff && slo[30:23]!=8'hff && shi[30:23]!=8'hff &&
  lo[30:23]!=8'hff && hi[30:23]!=8'hff;
 assign reject=w!=0 && h!=0 && finite && (negative?(!lo[31] && lo[30:0]!=0):(hi[31] && hi[30:0]!=0));
endmodule
module hw2_dw_offscreen_triangle(input [191:0] t,input [7:0] w,h,
 input [31:0] orientation,output reject);
 wire [2:0] edge_reject;
 hw2_dw_offscreen_edge e0(t[63:0],t[127:64],w,h,orientation[31],edge_reject[0]);
 hw2_dw_offscreen_edge e1(t[127:64],t[191:128],w,h,orientation[31],edge_reject[1]);
 hw2_dw_offscreen_edge e2(t[191:128],t[63:0],w,h,orientation[31],edge_reject[2]);
 assign reject=orientation[30:23]!=8'hff && orientation[30:0]!=0 && (|edge_reject);
endmodule
module hw2_dw_edge_hint(input [63:0] a,b,input [7:0] row,output reg signed [31:0] hint);
 `include "hw2_fp_functions.vh"
 wire [31:0] py=fp_center(row);
 wire [31:0] d0,d1,dy,p0,p1,r,root,shifted;
 hw2_dw_fp #(.OP(1)) sub0(b[63:32],py,d0);
 hw2_dw_fp #(.OP(1)) sub1(py,a[63:32],d1);
 hw2_dw_fp #(.OP(1)) sub2(a[63:32],b[63:32],dy);
 hw2_dw_fp #(.OP(2)) mul0(a[31:0],d0,p0);
 hw2_dw_fp #(.OP(2)) mul1(b[31:0],d1,p1);
 hw2_dw_fp #(.OP(0)) add0(p0,p1,r);
 hw2_dw_fp #(.OP(3)) div0({~r[31],r[30:0]},dy,root);
 hw2_dw_fp #(.OP(1)) sub3(root,32'h3f000000,shifted);
 reg [23:0] mantissa;integer exponent;
 always @* begin
  mantissa={1'b1,shifted[22:0]};exponent={24'b0,shifted[30:23]}-127;
  hint=-512;
  if(dy[30:0]!=0 && shifted[30:23]!=255) begin
   if(shifted[31] || exponent<0) hint=0;
   else if(exponent>=8) hint=255;
   else hint={8'b0,mantissa}>>(23-exponent);
  end
 end
endmodule
module hw2_dw_use_span(input [225:0] d,output enable);
 `include "hw2_fp_functions.vh"
 reg [31:0] xmin,xmax,value;reg finite;integer v;
 wire [8:0] box_width={1'b0,d[207:200]}-{1'b0,d[199:192]}+1'b1;
 wire [31:0] span,twice_span;
 always @* begin
  xmin=d[31:0];xmax=d[31:0];finite=1;value=0;
  for(v=0;v<3;v=v+1) begin
   value=d[v*64 +:32];
   if(fp_lt(value,xmin)) xmin=value;if(fp_lt(xmax,value)) xmax=value;
   if(d[v*64+23 +:8]==255 || d[v*64+55 +:8]==255) finite=0;
  end
 end
 hw2_dw_fp #(.OP(1)) sub0(xmax,xmin,span);
 hw2_dw_fp #(.OP(2)) mul0(span,32'h40000000,twice_span);
 assign enable=finite && box_width>=17 && fp_lt(twice_span,fp_uint({7'b0,box_width})) &&
  (fp_lt(fp_center(d[199:192]),xmin) || fp_lt(xmax,fp_center(d[207:200])));
endmodule
`endif
