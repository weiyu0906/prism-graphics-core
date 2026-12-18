`ifndef HW2_CERTIFIED_ROW_ENGINE_V
`define HW2_CERTIFIED_ROW_ENGINE_V
`include "hw2_certified_row_roots.v"
`include "hw2_certified_row_coefficients.v"
`include "hw2_dw_edge.v"
// One triangle owner; ROWS independent y pipelines, eight verified pixels/output.
module hw2_certified_row_engine #(parameter ROWS=4)(
 input clk,rstn,valid,output ready,input [226:0] descriptor,
 input [11:0] free_credit,input frame_complete,
 output reg returned,output reg [3:0] returned_count,
 output reg [7:0] hits,output reg [127:0] pixels,
 output [3:0] issue_count,output idle,output active,
 output reg [31:0] issues,credit_stalls,probe_issues,span_rows,candidates,
 input step_enable,out_ready);
 localparam integer ROW_AW=(ROWS<=1)?1:$clog2(ROWS);
 reg running,group_valid;
 reg running_next,group_valid_next;
 reg [8:0] next_y_next,cur_row_next,cur_x_next;
 reg [ROWS-1:0] group_mask_next;
 reg [225:0] desc;
 reg [383:0] bases,slopes,y_steps,errors;
 reg [8:0] next_y,group_y,cur_row,cur_x;
 reg [ROWS-1:0] group_mask;
 reg [8:0] row_lo[0:ROWS-1],row_hi[0:ROWS-1],inside_lo[0:ROWS-1],inside_hi[0:ROWS-1];
 wire eligible;wire [383:0] load_bases,load_slopes,load_y_steps,load_errors;
 hw2_certified_row_coefficients prepare(descriptor,eligible,load_bases,load_slopes,load_y_steps,load_errors);
 wire [8:0] row_width={1'b0,desc[207:200]}+9'd1;
 wire [ROWS-1:0] pipe_valid,pipe_empty;
 wire [8:0] pipe_y[0:ROWS-1],pipe_lo[0:ROWS-1],pipe_hi[0:ROWS-1],pipe_ilo[0:ROWS-1],pipe_ihi[0:ROWS-1];
 wire elastic_ready=!returned || out_ready;
 reg [3:0] count;reg [8:0] nx,nrow;
 reg [8:0] px[0:7],py[0:7];reg [7:0] certified;
 wire [2:0] flags[0:7];
 wire packet_issue=step_enable && elastic_ready && group_valid && !frame_complete &&
  count!=0 && free_credit>={8'd0,count};
 wire consume_group=step_enable && elastic_ready && group_valid && !frame_complete &&
  (count==0 || packet_issue);
 wire group_done=(nrow>=ROWS);
 wire pipe_enable=frame_complete || (step_enable && elastic_ready &&
  (!group_valid || (consume_group && group_done)));
 wire launch=running && !frame_complete && next_y<={1'b0,desc[223:216]};
 assign active=running || group_valid || !( &pipe_empty );
 assign ready=elastic_ready && (!active || frame_complete);
 assign idle=!active && !returned;
 assign issue_count=packet_issue?count:4'd0;
 genvar lane,edge_index,pixel;
 generate for(lane=0;lane<ROWS;lane=lane+1)begin: rows
  localparam [8:0] OFFSET=lane;
  wire [8:0] y=next_y+OFFSET;
  wire [383:0] origin;
  for(edge_index=0;edge_index<3;edge_index=edge_index+1)begin: edges
   wire signed [127:0] b=$signed(bases[edge_index*128+:128]);
   wire signed [127:0] sy=$signed(y_steps[edge_index*128+:128]);
   assign origin[edge_index*128+:128]=b+sy*$signed({1'b0,y});
  end
  hw2_certified_row_roots bounds(clk,rstn,frame_complete,pipe_enable,
   launch && y<={1'b0,desc[223:216]},origin,slopes,errors,row_width,y,
   pipe_valid[lane],pipe_empty[lane],pipe_y[lane],pipe_lo[lane],pipe_hi[lane],pipe_ilo[lane],pipe_ihi[lane]);
 end
 for(pixel=0;pixel<8;pixel=pixel+1)begin: pixels_dw
  hw2_dw_coverage coverage(desc[191:0],desc[224],px[pixel][7:0],py[pixel][7:0],flags[pixel]);
 end endgenerate
 integer scan,i,k;
 always @*begin
  count=0;nx=cur_x;nrow=cur_row;certified=0;
  for(i=0;i<8;i=i+1)begin px[i]=0;py[i]=0;end
  for(scan=0;scan<8+ROWS;scan=scan+1)begin
   if(nrow<ROWS)begin
    if(!group_mask[nrow[ROW_AW-1:0]] || row_lo[nrow[ROW_AW-1:0]]>row_hi[nrow[ROW_AW-1:0]] || nx>row_hi[nrow[ROW_AW-1:0]])begin
     nrow=nrow+9'd1;
     if(nrow<ROWS)nx=row_lo[nrow[ROW_AW-1:0]];
    end else if(count<8)begin
     px[count[2:0]]=nx;py[count[2:0]]=group_y+nrow;
     certified[count[2:0]]=(inside_lo[nrow[ROW_AW-1:0]]<=inside_hi[nrow[ROW_AW-1:0]] &&
      nx>=inside_lo[nrow[ROW_AW-1:0]] && nx<=inside_hi[nrow[ROW_AW-1:0]]);
     count=count+4'd1;nx=nx+9'd1;
    end
   end
  end
 end
 // Same last-assignment priority as M1, expressed as one next-state
 // assignment per flop. This does not insert any pipeline stage.
 always @*begin
  running_next=running;group_valid_next=group_valid;
  next_y_next=next_y;cur_row_next=cur_row;cur_x_next=cur_x;
  group_mask_next=group_mask;
  if(consume_group)begin
   cur_row_next=nrow;cur_x_next=nx;
   if(group_done)group_valid_next=0;
  end
  if(pipe_enable && !frame_complete)begin
   if(launch)next_y_next=next_y+ROWS;
   if(|pipe_valid)begin
    group_valid_next=1;group_mask_next=pipe_valid;cur_row_next=0;
    cur_x_next=(pipe_lo[0]<{1'b0,desc[199:192]})?{1'b0,desc[199:192]}:pipe_lo[0];
   end else if(!group_valid || (consume_group && group_done))group_valid_next=0;
  end
  if(running && !launch && (&pipe_empty) && !group_valid)running_next=0;
  if(frame_complete)begin running_next=0;group_valid_next=0;end
  if(valid && ready)begin
   next_y_next={1'b0,descriptor[215:208]};running_next=eligible && !frame_complete;
   group_valid_next=0;cur_row_next=0;cur_x_next=0;group_mask_next=0;
  end
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   running<=0;group_valid<=0;desc<=0;bases<=0;slopes<=0;y_steps<=0;errors<=0;
   next_y<=0;group_y<=0;cur_row<=0;cur_x<=0;group_mask<=0;
   returned<=0;returned_count<=0;hits<=0;pixels<=0;
   issues<=0;credit_stalls<=0;probe_issues<=0;span_rows<=0;candidates<=0;
   for(k=0;k<ROWS;k=k+1)begin row_lo[k]<=0;row_hi[k]<=0;inside_lo[k]<=0;inside_hi[k]<=0;end
  end else begin
   if(elastic_ready)begin
    returned<=packet_issue;
    if(packet_issue)begin
     returned_count<=count;issues<=issues+32'd1;candidates<=candidates+{28'd0,count};
     for(k=0;k<8;k=k+1)begin
      hits[k]<=(k<count) && (certified[k] || (&flags[k]));
      pixels[k*16+:16]<={py[k][7:0],px[k][7:0]};
     end
    end
   end
   if(group_valid && count!=0 && !packet_issue)credit_stalls<=credit_stalls+32'd1;
   running<=running_next;group_valid<=group_valid_next;
   next_y<=next_y_next;cur_row<=cur_row_next;cur_x<=cur_x_next;
   group_mask<=group_mask_next;
   if(pipe_enable && !frame_complete)begin
    if(launch)begin
     probe_issues<=probe_issues+ROWS;
    end
    if(|pipe_valid)begin
     group_y<=pipe_y[0];
     for(k=0;k<ROWS;k=k+1)begin
      row_lo[k]<=(pipe_lo[k]<{1'b0,desc[199:192]})?{1'b0,desc[199:192]}:pipe_lo[k];
      row_hi[k]<=pipe_hi[k];inside_lo[k]<=pipe_ilo[k];inside_hi[k]<=pipe_ihi[k];
     end
     span_rows<=span_rows+ROWS;
    end
   end
   if(valid && ready)begin
    desc<=descriptor[225:0];bases<=load_bases;slopes<=load_slopes;y_steps<=load_y_steps;errors<=load_errors;
   end
  end
 end
endmodule
`endif
