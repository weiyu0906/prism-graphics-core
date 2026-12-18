`ifndef HW2_DW_ROW_BATCH_V
`define HW2_DW_ROW_BATCH_V
`include "hw2_dw_empty_row_edge.v"
module hw2_dw_row_batch #(parameter ROWS=16)(input [191:0] triangle,
 input negative,input [7:0] xl,xh,input [8:0] y,input [7:0] yh,
 output [4:0] skip_rows);
 `include "hw2_fp_functions.vh"
 `include "hw2_geometry_functions.vh"
 genvar g;
 generate if(ROWS==8 || ROWS==16) begin: enabled
  wire [ROWS-1:0] certified;
  wire [31:0] pxlo=fp_center(xl),pxhi=fp_center(xh);
  for(g=0;g<ROWS;g=g+1) begin: row
   localparam [8:0] OFFSET=g;
   wire [8:0] row_y=y+OFFSET;
   wire [31:0] py=fp_center(row_y[7:0]);
   wire [2:0] wrong;
   hw2_dw_empty_row_edge e0(triangle[63:0],triangle[127:64],pxlo,pxhi,py,negative,wrong[0]);
   hw2_dw_empty_row_edge e1(triangle[127:64],triangle[191:128],pxlo,pxhi,py,negative,wrong[1]);
   hw2_dw_empty_row_edge e2(triangle[191:128],triangle[63:0],pxlo,pxhi,py,negative,wrong[2]);
   assign certified[g]=xl<=xh && y<9'd256 && row_y<9'd256 && row_y<={1'b0,yh} && (|wrong);
  end
  reg [4:0] prefix;
  reg keep;
  integer n;
  always @* begin
   prefix=0;keep=1;
   for(n=0;n<ROWS;n=n+1) begin
    if(keep && certified[n]) prefix=prefix+5'd1;
    else keep=0;
   end
  end
  assign skip_rows=prefix;
 end else begin: disabled
  // Unsupported parameters conservatively preserve the scalar fallback.
  assign skip_rows=0;
 end endgenerate
endmodule
`endif
