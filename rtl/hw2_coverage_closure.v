`ifndef HW2_COVERAGE_CLOSURE_V
`define HW2_COVERAGE_CLOSURE_V
`include "hw2_dw_edge.v"
// Private proof engine. It never emits pixels or reserves baseline resources.
// U is the union of the ORIGINAL FP32 graph over all ordered vertex triples.
// A certificate is valid only after U is complete and U is physically in F.
module hw2_coverage_closure #(parameter LANES=64)(
 input clk,rstn,input enable,stop,input [15:0] nvertex,
 input [7:0] width,height,input vertex_valid,input [15:0] vertex_tag,
 input [63:0] vertex_xy,input all_vertices_done,
 input commit,input [19:0] commit_address,input [31:0] commit_data,
 output reg closed,eligible,output reg universe_built,
 output reg [16:0] missing,scanned,output reg [31:0] samples);
 localparam [1:0] COLLECT=0,SCAN=1,WAIT_COMMIT=2,OFF=3;
 localparam [6:0] LANE_COUNT=LANES;
 reg [1:0] state,state_next;
 reg [63:0] points[0:3];
 wire [255:0] scan_physical_rows,commit_physical_rows,commit_universe_rows;
 reg [16:0] seen;
 reg possible;
 reg [7:0] scan_x,scan_y;
 reg [5:0] tuple_group;
 reg [6:0] tuple_count;
 reg accumulated;
 wire [6:0] base={1'b0,tuple_group}*LANE_COUNT;
 wire last_group=base+LANE_COUNT>=tuple_count;
 wire [LANES-1:0] lane_hit;
 genvar g;
 generate for(g=0;g<LANES;g=g+1)begin: lanes
  localparam [6:0] OFFSET=g;
  wire [6:0] tid=base+OFFSET;
  wire [6:0] i3=tid/7'd9,j3=(tid/7'd3)%7'd3,k3=tid%7'd3;
  wire [1:0] ia=(nvertex==3)?i3[1:0]:((nvertex==4)?tid[5:4]:((nvertex==2)?{1'b0,tid[2]}:2'd0));
  wire [1:0] ib=(nvertex==3)?j3[1:0]:((nvertex==4)?tid[3:2]:((nvertex==2)?{1'b0,tid[1]}:2'd0));
  wire [1:0] ic=(nvertex==3)?k3[1:0]:((nvertex==4)?tid[1:0]:((nvertex==2)?{1'b0,tid[0]}:2'd0));
  wire [191:0] t={points[ic],points[ib],points[ia]};
  wire [31:0] orientation;
  wire [2:0] flags;
  hw2_dw_edge area(t[63:0],t[127:64],t[159:128],t[191:160],orientation);
  hw2_dw_coverage coverage(t,orientation[31],scan_x,scan_y,flags);
  wire area_valid=orientation[30:0]!=0 && !(orientation[30:23]==8'hff && orientation[22:0]!=0);
  assign lane_hit[g]=(state==SCAN) && tid<tuple_count && area_valid && (&flags);
 end endgenerate
 wire seal=(state==SCAN) && last_group && !stop && !closed;
 wire sealed_value=accumulated || (|lane_hit);
 wire valid_commit=commit && commit_address[19:16]==0 && commit_data==32'h000080ff &&
  commit_address[7:0]<width && commit_address[15:8]<height;
 wire [7:0] cx=commit_address[7:0],cy=commit_address[15:8];
 wire commit_known=universe_built || ((state==SCAN) &&
  (cy<scan_y || (cy==scan_y && cx<scan_x)));
 wire first_commit=valid_commit && !commit_physical_rows[cy];
 wire add_missing=seal && sealed_value && !scan_physical_rows[scan_y] &&
  !(valid_commit && cx==scan_x && cy==scan_y);
 wire remove_missing=first_commit && commit_known && commit_universe_rows[cy];
 wire universe_write=enable && !closed && !stop && state==SCAN && last_group;
 // Each row owns the same 256 physical/coverage bits as the original maps.
 // Two asynchronous physical reads preserve scan/commit overlap without
 // placing a 65536-bit array above the course lint threshold.
 genvar row;
 generate for(row=0;row<256;row=row+1)begin: bitmap_rows
  localparam [7:0] ROW_ID=row;
  hw2_coverage_closure_row row_storage(clk,rstn,
   valid_commit && cy==ROW_ID,cx,
   universe_write && scan_y==ROW_ID,scan_x,sealed_value,
   commit_physical_rows[row],scan_physical_rows[row],commit_universe_rows[row]);
 end endgenerate
 integer k;
 // Keep the FSM transition logic separate from state and datapath registers.
 always @* begin
  state_next=state;
  if(!closed && stop)state_next=OFF;
  else if(enable && !closed)begin
   if(state==COLLECT && all_vertices_done)begin
    if(possible && nvertex>=1 && nvertex<=4 && seen=={1'b0,nvertex} && width!=0 && height!=0)
     state_next=SCAN;
    else state_next=OFF;
   end else if(state==SCAN && last_group &&
      scan_x==width-8'd1 && scan_y==height-8'd1)state_next=WAIT_COMMIT;
  end
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)state<=COLLECT;
  else state<=state_next;
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   closed<=0;eligible<=0;universe_built<=0;missing<=0;scanned<=0;samples<=0;
   seen<=0;possible<=1;scan_x<=0;scan_y<=0;tuple_group<=0;tuple_count<=0;accumulated<=0;
   for(k=0;k<4;k=k+1)points[k]<=0;
  end else begin
   case({add_missing,remove_missing})
    2'b10:missing<=missing+17'd1;
    2'b01:missing<=missing-17'd1;
    default:missing<=missing;
   endcase
   if(enable && state==COLLECT && vertex_valid && nvertex>=1 && nvertex<=4)begin
    seen<=seen+17'd1;
    if(vertex_tag!=seen[15:0] || vertex_tag>=nvertex || vertex_tag>=4 ||
       vertex_xy[30:23]==8'hff || vertex_xy[62:55]==8'hff)possible<=0;
    if(vertex_tag<4)points[vertex_tag[1:0]]<=vertex_xy;
   end
   if(enable && !closed && !stop)begin
    if(state==COLLECT && all_vertices_done)begin
     if(possible && nvertex>=1 && nvertex<=4 && seen=={1'b0,nvertex} && width!=0 && height!=0)begin
      eligible<=1;
      case(nvertex)
       16'd1:tuple_count<=7'd1;
       16'd2:tuple_count<=7'd8;
       16'd3:tuple_count<=7'd27;
       default:tuple_count<=7'd64;
      endcase
     end
    end
    if(state==SCAN)begin
     samples<=samples+{25'd0,LANE_COUNT};
     if(last_group)begin
      scanned<=scanned+17'd1;accumulated<=0;tuple_group<=0;
      if(scan_x==width-8'd1)begin
       scan_x<=0;
       if(scan_y==height-8'd1)begin universe_built<=1;end
       else scan_y<=scan_y+8'd1;
      end else scan_x<=scan_x+8'd1;
     end else begin accumulated<=sealed_value;tuple_group<=tuple_group+6'd1;end
    end
    if(universe_built && missing==0 && all_vertices_done && eligible)closed<=1;
   end
  end
 end
endmodule

module hw2_coverage_closure_row(
 input clk,rstn,input physical_write,input [7:0] commit_x,
 input universe_write,input [7:0] scan_x,input covered,
 output commit_physical,scan_physical,commit_universe);
 reg [255:0] physical,universe;
 assign commit_physical=physical[commit_x];
 assign scan_physical=physical[scan_x];
 assign commit_universe=universe[commit_x];
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin physical<=0;universe<=0;end
  else begin
   if(physical_write)physical[commit_x]<=1'b1;
   if(universe_write)universe[scan_x]<=covered;
  end
 end
endmodule
`endif
