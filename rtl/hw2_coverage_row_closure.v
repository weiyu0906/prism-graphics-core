`ifndef HW2_COVERAGE_ROW_CLOSURE_V
`define HW2_COVERAGE_ROW_CLOSURE_V
`include "hw2_dw_edge.v"
`include "hw2_dw_exact_row_bounds.v"
// A restartable passive certificate over a finite dictionary of EXACT XY bits.
module hw2_coverage_row_closure #(parameter LANES=8)(
 input clk,rstn,stop,input [15:0] nvertex,input [7:0] width,height,
 input vertex_valid,input [15:0] vertex_tag,input [63:0] vertex_xy,
 input all_vertices_done,input commit,input [19:0] commit_address,input [31:0] commit_data,
 output reg closed,eligible,output viewport_complete);
 localparam [2:0] COLLECT=0,BOUNDS=1,CHECK=2,DONE=3,OFF=4;
 localparam [12:0] LANE_STEP=LANES;
 reg [2:0] state,state_next;
 reg [63:0] points[0:15];reg [4:0] point_count;reg [16:0] seen;reg failed,proof_complete;
 reg [7:0] row_y;reg [11:0] tuple_base;reg [12:0] tuple_count;reg [255:0] row_mask;
 wire [15:0] point_matches;
 wire [4:0] next_point_count=point_count+5'd1;
 wire [7:0] viewport_xmax=width-8'd1;
 genvar p;
 generate for(p=0;p<16;p=p+1)begin: dictionary_match
  localparam [4:0] ID=p;
  assign point_matches[p]=(ID<point_count) && points[p]==vertex_xy;
 end endgenerate
 wire found=|point_matches;
 wire finite_xy=(vertex_xy[30:23]!=8'hff && vertex_xy[62:55]!=8'hff);
 wire legal_vertex=(vertex_tag==seen[15:0] && !seen[16] && vertex_tag<nvertex && finite_xy);
 wire bad_vertex=vertex_valid && !failed && (!legal_vertex || (!found && point_count==5'd16));
 wire new_point=vertex_valid && !failed && !stop && legal_vertex && !found && point_count<5'd16;
 function automatic [11:0] tuple_indices;
  input [12:0] t;input [4:0] n;reg [12:0] a,b,c;
  begin
   a=0;b=0;c=0;
   case(n)
    5'd1:begin a=t/13'd1;b=(t/13'd1)%13'd1;c=t%13'd1;end
    5'd2:begin a=t/13'd4;b=(t/13'd2)%13'd2;c=t%13'd2;end
    5'd3:begin a=t/13'd9;b=(t/13'd3)%13'd3;c=t%13'd3;end
    5'd4:begin a=t/13'd16;b=(t/13'd4)%13'd4;c=t%13'd4;end
    5'd5:begin a=t/13'd25;b=(t/13'd5)%13'd5;c=t%13'd5;end
    5'd6:begin a=t/13'd36;b=(t/13'd6)%13'd6;c=t%13'd6;end
    5'd7:begin a=t/13'd49;b=(t/13'd7)%13'd7;c=t%13'd7;end
    5'd8:begin a=t/13'd64;b=(t/13'd8)%13'd8;c=t%13'd8;end
    5'd9:begin a=t/13'd81;b=(t/13'd9)%13'd9;c=t%13'd9;end
    5'd10:begin a=t/13'd100;b=(t/13'd10)%13'd10;c=t%13'd10;end
    5'd11:begin a=t/13'd121;b=(t/13'd11)%13'd11;c=t%13'd11;end
    5'd12:begin a=t/13'd144;b=(t/13'd12)%13'd12;c=t%13'd12;end
    5'd13:begin a=t/13'd169;b=(t/13'd13)%13'd13;c=t%13'd13;end
    5'd14:begin a=t/13'd196;b=(t/13'd14)%13'd14;c=t%13'd14;end
    5'd15:begin a=t/13'd225;b=(t/13'd15)%13'd15;c=t%13'd15;end
    5'd16:begin a=t/13'd256;b=(t/13'd16)%13'd16;c=t%13'd16;end
    default:begin end
   endcase
   tuple_indices={a[3:0],b[3:0],c[3:0]};
  end
 endfunction
 function automatic [12:0] cube;
  input [4:0] n;
  begin
   case(n)
    5'd1:cube=13'd1;
    5'd2:cube=13'd8;
    5'd3:cube=13'd27;
    5'd4:cube=13'd64;
    5'd5:cube=13'd125;
    5'd6:cube=13'd216;
    5'd7:cube=13'd343;
    5'd8:cube=13'd512;
    5'd9:cube=13'd729;
    5'd10:cube=13'd1000;
    5'd11:cube=13'd1331;
    5'd12:cube=13'd1728;
    5'd13:cube=13'd2197;
    5'd14:cube=13'd2744;
    5'd15:cube=13'd3375;
    5'd16:cube=13'd4096;
    default:cube=0;
   endcase
  end
 endfunction
 wire [LANES-1:0] lane_ok;
 wire [LANES*256-1:0] lane_masks;
 genvar lane,column;
 generate for(lane=0;lane<LANES;lane=lane+1)begin: tuples
  localparam [12:0] OFFSET=lane;
  wire [12:0] tid={1'b0,tuple_base}+OFFSET;
  wire used=(tid<tuple_count);
  wire [11:0] labels=tuple_indices(tid,point_count);
  wire [191:0] triangle={points[labels[3:0]],points[labels[7:4]],points[labels[11:8]]};
  wire [31:0] orientation;
  hw2_dw_edge area(triangle[63:0],triangle[127:64],triangle[159:128],triangle[191:160],orientation);
  wire area_valid=orientation[30:0]!=0 && !(orientation[30:23]==8'hff && orientation[22:0]!=0);
  wire supported;wire [8:0] lo,hi;
  hw2_dw_exact_row_bounds bounds(triangle,orientation[31],row_y,8'd0,viewport_xmax,supported,lo,hi);
  assign lane_ok[lane]=!used || !area_valid || supported;
  for(column=0;column<256;column=column+1)begin: mask_bits
   localparam [8:0] X=column;
   assign lane_masks[lane*256+column]=used && area_valid && supported && X<{1'b0,width} && X>=lo && X<=hi;
  end
 end endgenerate
 wire group_ok=&lane_ok;
 wire [255:0] group_mask;
 genvar x,g;
 generate for(x=0;x<256;x=x+1)begin: union_bits
  wire [LANES-1:0] values;
  for(g=0;g<LANES;g=g+1)begin: select_lane
   assign values[g]=lane_masks[g*256+x];
  end
  assign group_mask[x]=|values;
 end endgenerate
 wire last_group=({1'b0,tuple_base}+LANE_STEP)>=tuple_count;
 wire valid_commit=commit && commit_address[19:16]==0 && commit_data==32'h000080ff;
 wire [255:0] physical_full,prior_committed;
 reg [16:0] committed_count;
 wire [16:0] viewport_area={9'd0,width}*{9'd0,height};
 wire new_physical_pixel=valid_commit && commit_address[7:0]<width &&
  commit_address[15:8]<height && !prior_committed[commit_address[15:8]];
 assign viewport_complete=(width!=0 && height!=0 && committed_count==viewport_area);
 always @(posedge clk or negedge rstn)begin
  if(!rstn)committed_count<=0;
  else if(new_physical_pixel)committed_count<=committed_count+17'd1;
 end
 genvar row;
 generate for(row=0;row<256;row=row+1)begin: bitmap_rows
  localparam [7:0] ROW_ID=row;
  hw2_coverage_row_ledger ledger(clk,rstn,valid_commit && commit_address[15:8]==ROW_ID,
   commit_address[7:0],row_mask,physical_full[row],prior_committed[row]);
 end endgenerate
 wire row_covered=physical_full[row_y];
 wire proof_failure=(state==BOUNDS && !group_ok);
 wire inputs_complete=all_vertices_done && seen=={1'b0,nvertex} && nvertex!=0 && point_count!=0 && width!=0 && height!=0;
 always @* begin
  state_next=state;
  if(stop || failed || bad_vertex || proof_failure)state_next=OFF;
  else if(new_point)state_next=BOUNDS;
  else case(state)
   BOUNDS:if(last_group)state_next=CHECK;
   CHECK:if(row_covered)state_next=(row_y==height-8'd1)?DONE:BOUNDS;
   COLLECT,DONE,OFF:begin end
   default:state_next=OFF;
  endcase
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)state<=COLLECT;else state<=state_next;
 end
 integer k;
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   seen<=0;point_count<=0;failed<=0;row_y<=0;tuple_base<=0;tuple_count<=0;
   row_mask<=0;closed<=0;eligible<=0;proof_complete<=0;
   for(k=0;k<16;k=k+1)points[k]<=0;
  end else begin
   eligible<=!stop && !failed && !bad_vertex && !proof_failure && inputs_complete;
   if(bad_vertex || proof_failure)failed<=1;
   if(!stop && !failed)begin
    if(vertex_valid)seen<=seen+17'd1;
    if(new_point)begin
     points[point_count[3:0]]<=vertex_xy;point_count<=next_point_count;
     row_y<=0;tuple_base<=0;tuple_count<=cube(next_point_count);row_mask<=0;proof_complete<=0;
    end else if(!bad_vertex && !proof_failure)begin
     if(state==BOUNDS)begin
      row_mask<=row_mask | group_mask;
      if(!last_group)tuple_base<=tuple_base+LANE_STEP[11:0];
     end
     else if(state==CHECK && row_covered)begin
      if(row_y==height-8'd1)proof_complete<=1;
      else begin row_y<=row_y+8'd1;tuple_base<=0;row_mask<=0;end
     end
     if(proof_complete && inputs_complete)closed<=1;
    end
   end
  end
 end
endmodule
module hw2_coverage_row_ledger(input clk,rstn,commit,input [7:0] cx,input [255:0] mask,output covered,prior_commit);
 reg [255:0] physical;
 assign covered=((physical & mask)==mask);
 assign prior_commit=physical[cx];
 always @(posedge clk or negedge rstn)begin
  if(!rstn)physical<=0;else if(commit)physical[cx]<=1'b1;
 end
endmodule
`endif
