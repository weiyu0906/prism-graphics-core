`ifndef HW2_ACCEPT_PREFILTER_BITMAP_V
`define HW2_ACCEPT_PREFILTER_BITMAP_V
// Exact monotonic set of pixels irrevocably accepted by this backend epoch.
// Each payload vector is bounded to4096bits; every bit is asynchronously reset.
module hw2_accept_prefilter_bitmap_leaf #(parameter [3:0] ID=0,parameter integer QUERIES=32)
 (input clk,rstn,input [7:0] put,input [127:0] pixels,output [7:0] covered,output [255:0] full,input [QUERIES*16-1:0] query_pixels,output [QUERIES-1:0] query_seen);
 reg [4095:0] bits;
 genvar q;
 generate for(q=0;q<8;q=q+1)begin: queries
  assign covered[q]=(pixels[q*16+12 +:4]==ID) && bits[pixels[q*16 +:12]];
 end endgenerate
 genvar xq;
 generate for(xq=0;xq<QUERIES;xq=xq+1)begin: extra_queries
  assign query_seen[xq]=(query_pixels[xq*16+12 +:4]==ID) && bits[query_pixels[xq*16 +:12]];
 end endgenerate
 // Constant-index AND of16 accepted bits; no counter or guessed coverage.
 genvar ty,tx;
 generate for(ty=0;ty<4;ty=ty+1)begin: tile_rows
  for(tx=0;tx<64;tx=tx+1)begin: tile_columns
   localparam integer BASE=ty*1024+tx*4;
   assign full[ty*64+tx]=(&bits[BASE +:4]) && (&bits[BASE+256 +:4]) &&
    (&bits[BASE+512 +:4]) && (&bits[BASE+768 +:4]);
  end
 end endgenerate
 integer w;
 always @(posedge clk or negedge rstn)begin
  if(!rstn)bits<=0;
  else for(w=0;w<8;w=w+1)
   if(put[w] && pixels[w*16+12 +:4]==ID)bits[pixels[w*16 +:12]]<=1'b1;
 end
endmodule

module hw2_accept_prefilter_bitmap #(parameter integer QUERIES=32)(input clk,rstn,input [7:0] put,
 input [127:0] pixels,output [7:0] covered,output [4095:0] full,input [QUERIES*16-1:0] query_pixels,output [QUERIES-1:0] query_seen);
 wire [7:0] covered_slice[0:15];wire [QUERIES-1:0] query_slice[0:15];
 genvar s,q,t;
 generate for(s=0;s<16;s=s+1)begin: slices
  localparam [3:0] ID=s;
  hw2_accept_prefilter_bitmap_leaf #(.ID(ID),.QUERIES(QUERIES)) leaf(clk,rstn,put,pixels,covered_slice[s],full[s*256 +:256],query_pixels,query_slice[s]);
 end
 for(q=0;q<8;q=q+1)begin: merge
  wire [15:0] result;
  for(t=0;t<16;t=t+1)begin: bit_result
   assign result[t]=covered_slice[t][q];
  end
  assign covered[q]=|result;
 end
 for(q=0;q<QUERIES;q=q+1)begin: merge_extra
  wire [15:0] result;
  for(t=0;t<16;t=t+1)begin: bit_result
   assign result[t]=query_slice[t][q];
  end
  assign query_seen[q]=|result;
 end endgenerate
endmodule
`endif
