`ifndef HW2_COMPLETED_GEOMETRY_IDS_V
`define HW2_COMPLETED_GEOMETRY_IDS_V
`include "hw2_banked_store.v"
// Exact ordered FP32-bit identity, not geometric equivalence or proximity.
// A label is queryable only after its vertex has been captured. Labels and
// dictionary identities are append-only; a later unsupported vertex disables
// future hits without invalidating the exact identity of any previous hit.
module hw2_completed_geometry_ids #(parameter WAYS=4,AW=16,ENABLE=1,EARLY_LABELS=1)(
 input clk,rstn,input [15:0] nv,input all_vertices_ready,
 input transformed,input [15:0] vertex_tag,input [63:0] vertex_xy,
 input insert,input [191:0] completed_xy,
 input [WAYS*48-1:0] query_keys,input [WAYS-1:0] query_legal,
 output [WAYS-1:0] hits);
 reg [63:0] dictionary[0:3];reg [2:0] count;
 reg [16:0] seen;reg failed;reg [63:0] completed;
 reg found;reg [1:0] label_index;
 reg completion_known;reg [5:0] completion_code;
 reg corner_found;integer k,c;
 wire finite_xy=vertex_xy[30:23]!=8'hff && vertex_xy[62:55]!=8'hff;
 wire enabled=ENABLE && !failed && count!=0 &&
  (EARLY_LABELS || (all_vertices_ready && seen=={1'b0,nv}));
 wire table_write=ENABLE && transformed && !failed && finite_xy &&
  {1'b0,vertex_tag}<({17'd1}<<AW) && {1'b0,vertex_tag}==seen &&
  {1'b0,vertex_tag}<{1'b0,nv} && (found || count<3'd4);
 wire [WAYS*3*AW-1:0] addresses;
 wire [WAYS*6-1:0] labels;
 always @*begin
  found=0;label_index=count[1:0];
  for(k=0;k<4;k=k+1)if(k<count && dictionary[k]==vertex_xy)begin found=1;label_index=k;end
  completion_known=ENABLE && !failed;completion_code=0;corner_found=0;
  for(c=0;c<3;c=c+1)begin
   corner_found=0;
   for(k=0;k<4;k=k+1)if(k<count && dictionary[k]==completed_xy[c*64+:64])begin
    corner_found=1;completion_code[c*2+:2]=k;
   end
   if(!corner_found)completion_known=0;
  end
 end
 genvar lane,corner;
 generate for(lane=0;lane<WAYS;lane=lane+1)begin: query
  for(corner=0;corner<3;corner=corner+1)begin: vertices
   assign addresses[(lane*3+corner)*AW+:AW]=query_keys[lane*48+corner*16+:AW];
  end
  wire labels_ready=({1'b0,query_keys[lane*48+:16]}<seen) &&
   ({1'b0,query_keys[lane*48+16+:16]}<seen) &&
   ({1'b0,query_keys[lane*48+32+:16]}<seen);
  assign hits[lane]=enabled && labels_ready && query_legal[lane] && completed[labels[lane*6+:6]];
 end endgenerate
 hw2_banked_store #(.WIDTH(2),.AW(AW),.RP(WAYS*3)) labels_payload
  (clk,rstn,table_write,vertex_tag[AW-1:0],label_index,addresses,labels);
 integer r;
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   count<=0;seen<=0;failed<=0;completed<=0;
   for(r=0;r<4;r=r+1)dictionary[r]<=0;
  end else begin
   if(ENABLE && transformed)begin
    seen<=seen+17'd1;
    if(!finite_xy || {1'b0,vertex_tag}!=seen || {1'b0,vertex_tag}>={1'b0,nv} ||
       {1'b0,nv}>({17'd1}<<AW) || {1'b0,vertex_tag}>=({17'd1}<<AW) || (!found && count==3'd4))failed<=1;
    if(table_write && !found)begin dictionary[count[1:0]]<=vertex_xy;count<=count+3'd1;end
   end
   // Completion is an irrevocable owner witness from the original backend.
   // Never set a bit merely because a query, descriptor or in-flight key exists.
   if(insert && completion_known)completed[completion_code]<=1'b1;
  end
 end
endmodule
`endif
