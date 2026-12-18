`ifndef HW2_COMMITTED_REGIONS_V
`define HW2_COMMITTED_REGIONS_V
module hw2_region_count_leaf #(parameter integer CW=7)(
 input clk,input rstn,input commit,input [7:0] address,input [CW-1:0] target,
 output reg [255:0] full);
 reg [CW-1:0] count[0:255];integer i;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin full<=0;for(i=0;i<256;i=i+1) count[i]<=0;end
  else if(commit && !full[address]) begin
   count[address]<=count[address]+1'b1;
   if(count[address]==target-1'b1) full[address]<=1;
  end
 end
endmodule

// The single writer commits unique pixels; no speculative raster hits enter here.
module hw2_committed_regions #(parameter integer LG=3, CW=2*LG+1,
 TILE_BITS=16-2*LG, TILES=32'd1<<TILE_BITS)(
 input clk,input rstn,input commit,input [15:0] pixel,input [7:0] width,height,
 output [4095:0] full);
 localparam integer TILE_SIZE=32'd1<<LG;
 wire [7:0] tile_x=pixel[7:0]>>LG,tile_y=pixel[15:8]>>LG;
 wire [TILE_BITS-1:0] tile=(tile_y<<(8-LG))|tile_x;
 wire [7:0] local_address=tile;
 wire [8:0] origin_x={1'b0,tile_x}<<LG,origin_y={1'b0,tile_y}<<LG;
 wire [8:0] remain_x={1'b0,width}-origin_x,remain_y={1'b0,height}-origin_y;
 wire [8:0] extent_x=(remain_x<TILE_SIZE)?remain_x:TILE_SIZE;
 wire [8:0] extent_y=(remain_y<TILE_SIZE)?remain_y:TILE_SIZE;
 wire [CW-1:0] target=extent_x*extent_y;
 wire valid_commit=commit && pixel[7:0]<width && pixel[15:8]<height;
 wire [TILES-1:0] active_full;
 assign full={{(4096-TILES){1'b0}},active_full};
 genvar b;
 generate for(b=0;b<TILES/256;b=b+1) begin: counts
  hw2_region_count_leaf #(.CW(CW)) leaf
   (clk,rstn,valid_commit && (tile>>8)==b,local_address,target,active_full[b*256 +:256]);
 end endgenerate
endmodule
`endif
