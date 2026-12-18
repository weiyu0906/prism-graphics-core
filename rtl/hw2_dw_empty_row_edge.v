`ifndef HW2_DW_EMPTY_ROW_EDGE_V
`define HW2_DW_EMPTY_ROW_EDGE_V
`include "hw2_dw_fp.v"
// The unchanged original edge graph at both X endpoints.
module hw2_dw_empty_row_edge(input [63:0] a,b,input [31:0] pxlo,pxhi,py,
 input negative,output reject);
 wire [31:0] d0,d1,dy,p0,p1,r,p2lo,p2hi,elo,ehi;
 hw2_dw_fp #(.OP(1)) s0(b[63:32],py,d0);
 hw2_dw_fp #(.OP(1)) s1(py,a[63:32],d1);
 hw2_dw_fp #(.OP(1)) s2(a[63:32],b[63:32],dy);
 hw2_dw_fp #(.OP(2)) m0(a[31:0],d0,p0);
 hw2_dw_fp #(.OP(2)) m1(b[31:0],d1,p1);
 hw2_dw_fp #(.OP(0)) a0(p0,p1,r);
 hw2_dw_fp #(.OP(2)) ml(pxlo,dy,p2lo);
 hw2_dw_fp #(.OP(2)) mh(pxhi,dy,p2hi);
 hw2_dw_fp #(.OP(0)) al(r,p2lo,elo);
 hw2_dw_fp #(.OP(0)) ah(r,p2hi,ehi);
 // A positive orientation uses max E; a negative orientation uses min E.
 wire [31:0] best=(dy[31]==negative)?ehi:elo;
 // Acceptance, rather than extended-real E, is monotone at positive pixel centers.
 wire accepted=!(best[30:23]==8'hff && best[22:0]!=0) &&
  (best[30:0]==0 || best[31]==negative);
 assign reject=!accepted;
endmodule
`endif
