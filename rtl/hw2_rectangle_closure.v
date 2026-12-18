`ifndef HW2_RECTANGLE_CLOSURE_V
`define HW2_RECTANGLE_CLOSURE_V
// Passive sufficient proof: all Q2-bounded possible coverage is already physical.
module hw2_rectangle_closure(
 input clk,rstn,stop,input [15:0] nvertex,input [7:0] width,height,
 input vertex_valid,input [15:0] vertex_tag,input [63:0] vertex_xy,
 input all_vertices_done,input commit,input [19:0] commit_address,
 input [31:0] commit_data,output reg closed,eligible,output reg [16:0] checked);
 localparam [1:0] COLLECT=0,SCAN=1,OFF=2;
 reg [1:0] state,state_next;
 reg possible;reg [16:0] seen;
 reg [10:0] xmin,xmax,ymin,ymax;
 reg [8:0] scan_x,scan_y,x_begin,x_end,y_end;
 function automatic [11:0] quarter;
  input [31:0] a;reg [23:0] mantissa,lowmask;reg [10:0] value;integer shift;
  begin
   quarter=0;mantissa=0;lowmask=0;value=0;shift=0;
   if(a[30:0]==0)quarter={1'b1,11'd0};
   else if(!a[31] && a[30:0]<=31'h43800000 && a[30:23]>=8'd125)begin
    shift=148-{24'd0,a[30:23]};mantissa={1'b1,a[22:0]};
    lowmask=(24'd1<<shift)-24'd1;value=mantissa>>shift;
    quarter={(mantissa & lowmask)==0,value};
   end
  end
 endfunction
 wire [11:0] qx=quarter(vertex_xy[31:0]),qy=quarter(vertex_xy[63:32]);
 wire [10:0] low_x=(xmin+11'd1)>>2,low_y=(ymin+11'd1)>>2;
 wire [10:0] high_x=(xmax-11'd2)>>2,high_y=(ymax-11'd2)>>2;
 wire [8:0] xl=(low_x>{3'd0,width})?{1'b0,width}:low_x[8:0];
 wire [8:0] yl=(low_y>{3'd0,height})?{1'b0,height}:low_y[8:0];
 wire [8:0] xh=(high_x>={3'd0,width})?({1'b0,width}-9'd1):high_x[8:0];
 wire [8:0] yh=(high_y>={3'd0,height})?({1'b0,height}-9'd1):high_y[8:0];
 wire empty_rectangle=(width==0 || height==0 || xmax<11'd2 || ymax<11'd2 || xl>xh || yl>yh);
 wire accepted_proof=possible && nvertex!=0 && seen=={1'b0,nvertex};
 wire valid_commit=commit && commit_address[19:16]==0 && commit_data==32'h000080ff;
 wire [255:0] physical_rows;
 wire physical_now=physical_rows[scan_y[7:0]] ||
  (valid_commit && commit_address[15:0]=={scan_y[7:0],scan_x[7:0]});
 wire scan_accept=(state==SCAN) && !stop && physical_now;
 wire last_sample=(scan_x==x_end && scan_y==y_end);
 genvar row;
 generate for(row=0;row<256;row=row+1)begin: bitmap_rows
  localparam [7:0] ROW_ID=row;
  hw2_rectangle_closure_row ledger(clk,rstn,valid_commit && commit_address[15:8]==ROW_ID,
   commit_address[7:0],scan_x[7:0],physical_rows[row]);
 end endgenerate
 always @* begin
  state_next=state;
  if(stop)state_next=OFF;
  else if(state==COLLECT && all_vertices_done)
   state_next=(accepted_proof && !empty_rectangle)?SCAN:OFF;
  else if(state==SCAN && scan_accept && last_sample)state_next=OFF;
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)state<=COLLECT;else state<=state_next;
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   possible<=1;seen<=0;xmin<=11'd1024;ymin<=11'd1024;xmax<=0;ymax<=0;
   scan_x<=0;scan_y<=0;x_begin<=0;x_end<=0;y_end<=0;closed<=0;eligible<=0;checked<=0;
  end else begin
   if(state==COLLECT && vertex_valid)begin
    seen<=seen+17'd1;
    if(vertex_tag!=seen[15:0] || seen[16] || vertex_tag>=nvertex || !qx[11] || !qy[11])possible<=0;
    if(qx[10:0]<xmin)xmin<=qx[10:0];if(qx[10:0]>xmax)xmax<=qx[10:0];
    if(qy[10:0]<ymin)ymin<=qy[10:0];if(qy[10:0]>ymax)ymax<=qy[10:0];
   end
   if(!stop && state==COLLECT && all_vertices_done && accepted_proof)begin
    eligible<=1;scan_x<=xl;scan_y<=yl;x_begin<=xl;x_end<=xh;y_end<=yh;
    if(empty_rectangle)closed<=1;
   end
   else if(scan_accept)begin
    checked<=checked+17'd1;
    if(last_sample)closed<=1;
    else if(scan_x==x_end)begin scan_x<=x_begin;scan_y<=scan_y+9'd1;end
    else scan_x<=scan_x+9'd1;
   end
  end
 end
endmodule
module hw2_rectangle_closure_row(input clk,rstn,commit,input [7:0] cx,qx,output covered);
 reg [255:0] physical;
 assign covered=physical[qx];
 always @(posedge clk or negedge rstn)begin
  if(!rstn)physical<=0;else if(commit)physical[cx]<=1'b1;
 end
endmodule
`endif
