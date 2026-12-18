`ifndef HW2_PARALLEL_RASTER_PREFILTER_V
`define HW2_PARALLEL_RASTER_PREFILTER_V
`include "hw2_raster_certified_context.v"
`include "hw2_fifo.v"
// All queue entries contain exact, already evaluated FP32 coverage results.
// Local speculation never reserves backend credits or writes external SRAM.
module hw2_parallel_raster_prefilter #(parameter TILE_LOG2=2,REGION_ENABLE=1,HIERARCHICAL=1,
 TRAVERSAL_STEPS=64,EMPTY_ROW_BATCH=16,CONTEXTS=2,QUEUE_AW=2,POLICY=0,COMPLETED_REUSE=1,CERTIFIED_ROWS=4)
 (input clk,rstn,input valid,output ready,input [226:0] descriptor,
 input [11:0] free_credit,input frame_complete,
 output returned,output [3:0] returned_count,output [7:0] hits,
 output [127:0] pixels,output [3:0] issue_count,output idle,output finish_idle,
 output reg [31:0] issues,credit_stalls,input [4095:0] committed_full,
 output reg active,output reg [31:0] probe_issues,span_rows,candidates,
 output reg signed [9:0] lower_bad,lower_good,upper_good,upper_bad,output reg adaptive,
 input key_cacheable,input [47:0] key,input writer_needs,
 output completion,output completion_cacheable,output [47:0] completion_key,
 output [191:0] completion_xy,output [CONTEXTS*128-1:0] seen_pixels,input [CONTEXTS*8-1:0] seen_hits);
 localparam integer PW=(CONTEXTS>1)?$clog2(CONTEXTS):1;
 reg [CONTEXTS-1:0] busy,next_busy;
 reg [PW-1:0] admit_ptr,retire_ptr,write_ptr,next_admit_ptr,next_retire_ptr,next_write_ptr;
 reg [47:0] owner_key[0:CONTEXTS-1];reg [191:0] owner_xy[0:CONTEXTS-1];
 reg [CONTEXTS-1:0] owner_cacheable;
 reg [3:0] age[0:CONTEXTS-1],next_age[0:CONTEXTS-1];
 wire [CONTEXTS-1:0] engine_active,engine_adaptive,engine_ready,engine_returned,engine_out_ready;
 wire [3:0] engine_count[0:CONTEXTS-1];wire [7:0] engine_hits[0:CONTEXTS-1];
 wire [127:0] engine_pixels[0:CONTEXTS-1];
 wire [31:0] engine_issues[0:CONTEXTS-1],engine_stalls[0:CONTEXTS-1];
 wire [31:0] engine_probes[0:CONTEXTS-1],engine_rows[0:CONTEXTS-1],engine_candidates[0:CONTEXTS-1];
 wire signed [9:0] engine_lb[0:CONTEXTS-1],engine_lg[0:CONTEXTS-1],engine_ug[0:CONTEXTS-1],engine_ub[0:CONTEXTS-1];
 wire [CONTEXTS-1:0] local_drop;
 wire [CONTEXTS-1:0] q_empty,q_full,q_pop,q_push,bypass,available,drained,retiring,completed_duplicate;
 wire [QUEUE_AW:0] q_count[0:CONTEXTS-1];
 wire [139:0] q_data[0:CONTEXTS-1],head[0:CONTEXTS-1],raw_head[0:CONTEXTS-1];
 reg [PW-1:0] admit_sel,retire_sel,write_sel;
 reg admit_found,retire_found,write_found;
 wire output_accept=write_found;
 assign returned=output_accept;
 assign returned_count=output_accept?head[write_sel][139:136]:4'd0;
 assign hits=output_accept?head[write_sel][135:128]:8'd0;
 assign pixels=output_accept?head[write_sel][127:0]:128'd0;
 assign issue_count=returned_count;
 assign completion=retire_found;
 assign completion_cacheable=retire_found && owner_cacheable[retire_sel];
 assign completion_key=owner_key[retire_sel];assign completion_xy=owner_xy[retire_sel];
 wire completion_xy_finite=(completion_xy[30:23]!=8'hff) && (completion_xy[62:55]!=8'hff) &&
  (completion_xy[94:87]!=8'hff) && (completion_xy[126:119]!=8'hff) &&
  (completion_xy[158:151]!=8'hff) && (completion_xy[190:183]!=8'hff);
 assign ready=admit_found && engine_ready[admit_sel];
 // An otherwise empty context may retire in the same edge as global Finish.
 // No packet or active traversal is allowed to use this bookkeeping lookahead.
 assign idle=(busy==0) && (engine_returned==0) && (&q_empty);
 assign finish_idle=((busy & ~retiring)==0) && (engine_active==0) &&
  (engine_returned==0) && (&q_empty);
 genvar c;
 generate for(c=0;c<CONTEXTS;c=c+1)begin: contexts
  localparam [PW-1:0] ID=c;
  assign retiring[c]=retire_found && retire_sel==ID;
  // A drained exact ordered-XY owner has already submitted all required work.
  // Active guard prevents stopping a newly reused descriptor in the same edge.
  // Existing local FIFOs and all backend transactions still drain normally.
  assign completed_duplicate[c]=COMPLETED_REUSE && busy[c] && engine_active[c] &&
   owner_cacheable[c] && completion_cacheable && completion_xy_finite &&
   retire_sel!=ID && owner_xy[c]==completion_xy;
  wire [3:0] unused_issue;wire unused_idle;
  assign raw_head[c]=!q_empty[c]?q_data[c]:{engine_count[c],engine_hits[c],engine_pixels[c]};
  assign seen_pixels[c*128 +:128]=raw_head[c][127:0];
  assign head[c]={raw_head[c][139:136],(raw_head[c][135:128] & ~seen_hits[c*8 +:8]),raw_head[c][127:0]};
  assign available[c]=(!q_empty[c] || engine_returned[c]) && head[c][135:128]!=0;
  assign local_drop[c]=q_empty[c] && engine_returned[c] && head[c][135:128]==0;
  // Every suppressed hit has a past irrevocable backend admission as witness.
  assign q_pop[c]=!q_empty[c] && (head[c][135:128]==0 || (output_accept && write_sel==ID));
  assign bypass[c]=output_accept && write_sel==ID && q_empty[c];
  assign engine_out_ready[c]=(engine_hits[c]==0) || !q_full[c] || q_pop[c] || bypass[c] || local_drop[c];
  assign q_push[c]=engine_returned[c] && engine_hits[c]!=0 && engine_out_ready[c] && !bypass[c] && !local_drop[c];
  // Completion includes this edge's final transfer into the original backend.
  assign drained[c]=busy[c] && !engine_active[c] &&
   (q_empty[c] || (q_count[c]==1 && q_pop[c])) &&
   (!engine_returned[c] || engine_hits[c]==0 || bypass[c] || local_drop[c]);
  hw2_fifo #(.WIDTH(140),.DEPTH(32'd1<<QUEUE_AW),.AW(QUEUE_AW),.CW(QUEUE_AW+1)) verified
   (clk,rstn,q_push[c],{engine_count[c],engine_hits[c],engine_pixels[c]},
    q_pop[c],q_data[c],q_empty[c],q_full[c],q_count[c]);
  hw2_raster_certified_context #(.TILE_LOG2(TILE_LOG2),.REGION_ENABLE(REGION_ENABLE),.HIERARCHICAL(HIERARCHICAL),
   .TRAVERSAL_STEPS(TRAVERSAL_STEPS),.EMPTY_ROW_BATCH(EMPTY_ROW_BATCH),.CERTIFIED_ROWS(CERTIFIED_ROWS)) engine
   (clk,rstn,valid && ready && admit_sel==ID,engine_ready[c],descriptor,12'd2048,
    frame_complete || completed_duplicate[c],
    engine_returned[c],engine_count[c],engine_hits[c],engine_pixels[c],unused_issue,unused_idle,
    engine_issues[c],engine_stalls[c],committed_full,engine_active[c],engine_probes[c],
    engine_rows[c],engine_candidates[c],engine_lb[c],engine_lg[c],engine_ug[c],engine_ub[c],engine_adaptive[c],
    1'b1,engine_out_ready[c]);
 end endgenerate
 function automatic [3:0] ones;
  input [7:0] mask;integer j;reg [4:0] total;
  begin
   total=0;for(j=0;j<8;j=j+1)total=total+{4'b0,mask[j]};
   // Eight input bits imply total<=8; bit 4 is provably zero.
   ones=total[3:0];
  end
 endfunction
 integer k,best;reg [PW-1:0] idx;reg urgent_found;
 reg [31:0] context_admissions,context_retirements,output_packets;
 reg [7:0] active_contexts;
 always @* begin
  admit_found=0;retire_found=0;write_found=0;
  admit_sel=0;retire_sel=0;write_sel=0;best=-1;urgent_found=0;idx=0;
  // Fair output arbitration. Age bounds priority scheduling without input signatures.
  // Supported CONTEXTS=2/4/8 use natural PW-bit circular scan wraparound.
  idx=write_ptr;
  for(k=0;k<CONTEXTS;k=k+1)begin
   if(available[idx] && age[idx]==4'd15 && !urgent_found)begin
    // Reserve emerging credits for the aged head rather than allowing a
    // continuous stream of smaller young packets to starve it.
    urgent_found=1;write_sel=idx;
    write_found=(free_credit>={8'd0,head[idx][139:136]});
   end
   idx=idx+1'b1;
  end
  if(!urgent_found)begin
   idx=write_ptr;
   for(k=0;k<CONTEXTS;k=k+1)begin
    if(available[idx] && free_credit>={8'd0,head[idx][139:136]})begin
     if(!write_found || ((POLICY==1 || (POLICY==2 && writer_needs)) && {28'd0,ones(head[idx][135:128])}>best))begin
      write_found=1;write_sel=idx;best={28'd0,ones(head[idx][135:128])};
     end
    end
    idx=idx+1'b1;
   end
  end
  // At most one completion per edge, even when multiple engines drain together.
  idx=retire_ptr;
  for(k=0;k<CONTEXTS;k=k+1)begin
   if(drained[idx] && !retire_found)begin retire_found=1;retire_sel=idx;end
   idx=idx+1'b1;
  end
  idx=admit_ptr;
  for(k=0;k<CONTEXTS;k=k+1)begin
   if((!busy[idx] || (retire_found && retire_sel==idx)) && engine_ready[idx] && !admit_found)begin
    admit_found=1;admit_sel=idx;
   end
   idx=idx+1'b1;
  end
  next_busy=busy;next_admit_ptr=admit_ptr;next_retire_ptr=retire_ptr;next_write_ptr=write_ptr;
  if(retire_found)begin next_busy[retire_sel]=0;next_retire_ptr=retire_sel+1'b1;end
  if(valid && ready)begin next_busy[admit_sel]=1;next_admit_ptr=admit_sel+1'b1;end
  if(output_accept)next_write_ptr=write_sel+1'b1;
  issues=0;credit_stalls=0;probe_issues=0;span_rows=0;candidates=0;
  active=0;adaptive=0;active_contexts=0;
  idx=0;
  for(k=0;k<CONTEXTS;k=k+1)begin
   next_age[k]=age[k];
   if(!available[k] || (output_accept && write_sel==idx))next_age[k]=0;
   else if(age[k]!=4'd15)next_age[k]=age[k]+1'b1;
   issues=issues+engine_issues[k];credit_stalls=credit_stalls+engine_stalls[k];
   probe_issues=probe_issues+engine_probes[k];span_rows=span_rows+engine_rows[k];candidates=candidates+engine_candidates[k];
   active=active || engine_active[k];adaptive=adaptive || (engine_active[k] && engine_adaptive[k]);
   active_contexts=active_contexts+{7'd0,busy[k]};
   idx=idx+1'b1;
  end
  lower_bad=engine_lb[write_sel];lower_good=engine_lg[write_sel];
  upper_good=engine_ug[write_sel];upper_bad=engine_ub[write_sel];
 end
 integer r;
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   busy<=0;admit_ptr<=0;retire_ptr<=0;write_ptr<=0;owner_cacheable<=0;
   context_admissions<=0;context_retirements<=0;output_packets<=0;
   for(r=0;r<CONTEXTS;r=r+1)begin owner_key[r]<=0;owner_xy[r]<=0;age[r]<=0;end
  end else begin
   busy<=next_busy;admit_ptr<=next_admit_ptr;retire_ptr<=next_retire_ptr;write_ptr<=next_write_ptr;
   for(r=0;r<CONTEXTS;r=r+1)age[r]<=next_age[r];
   if(valid && ready)begin
    owner_key[admit_sel]<=key;owner_xy[admit_sel]<=descriptor[191:0];owner_cacheable[admit_sel]<=key_cacheable;
    context_admissions<=context_admissions+1'b1;
   end
   if(retire_found)context_retirements<=context_retirements+1'b1;
   if(output_accept)output_packets<=output_packets+1'b1;
  end
 end
endmodule
`endif
