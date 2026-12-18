`ifndef HW2_RASTER_CERTIFIED_CONTEXT_V
`define HW2_RASTER_CERTIFIED_CONTEXT_V
`include "hw2_raster_context.v"
`include "hw2_certified_row_engine.v"
module hw2_raster_certified_context #(parameter TILE_LOG2=2,REGION_ENABLE=1,HIERARCHICAL=1,
 TRAVERSAL_STEPS=64,EMPTY_ROW_BATCH=16,CERTIFIED_ROWS=4)(
 input clk,rstn,valid,output ready,input [226:0] descriptor,
 input [11:0] free_credit,input frame_complete,
 output returned,output [3:0] returned_count,output [7:0] hits,output [127:0] pixels,
 output [3:0] issue_count,output idle,output [31:0] issues,credit_stalls,
 input [4095:0] committed_full,output active,
 output [31:0] probe_issues,span_rows,candidates,
 output signed [9:0] lower_bad,lower_good,upper_good,upper_bad,output adaptive,
 input step_enable,out_ready);
 reg selected;
 wire supported;wire [383:0] proof_bases,unused_s,unused_y,proof_errors;
 hw2_certified_row_coefficients eligibility(descriptor,supported,proof_bases,unused_s,unused_y,proof_errors);
 function automatic signed [63:0] exact_q40;
  input [31:0] a;reg signed [63:0] magnitude;
  reg signed [64:0] negated;
  begin
   magnitude=0;
   if(a[30:0]!=0 && a[30:23]>=8'd111 && a[30:0]<=31'h44800000)
    magnitude=$signed({40'd0,1'b1,a[22:0]})<<<(a[30:23]-8'd110);
   // magnitude <= 2^50 under the conversion guard, so its negation
   // is exactly representable in signed64. Explicitly retain those bits.
   negated=-magnitude;
   exact_q40=a[31]?$signed(negated[63:0]):magnitude;
  end
 endfunction
 function automatic long_geometry;
  input [191:0] t;
  reg signed [63:0] x,y,xmin,xmax,ymin,ymax;
  integer k;
  begin
   xmin=exact_q40(t[31:0]);xmax=xmin;
   ymin=exact_q40(t[63:32]);ymax=ymin;x=0;y=0;
   for(k=1;k<3;k=k+1)begin
    x=exact_q40(t[k*64+:32]);y=exact_q40(t[k*64+32+:32]);
    if(x<xmin)xmin=x;if(x>xmax)xmax=x;
    if(y<ymin)ymin=y;if(y>ymax)ymax=y;
   end
   long_geometry=(xmax-xmin>=64'sh100000000000) &&
    (ymax-ymin>=64'sh100000000000);
  end
 endfunction
 wire signed [127:0] exact_area=$signed(proof_bases[127:0])+
  $signed(proof_bases[255:128])+$signed(proof_bases[383:256]);
 wire signed [127:0] absolute_area=(exact_area<0)?-exact_area:exact_area;
 wire signed [127:0] error_sum=$signed(proof_errors[127:0])+
  $signed(proof_errors[255:128])+$signed(proof_errors[383:256]);
 // Cost selector only: long, numerically thin geometry makes scalar search
 // expensive. Correctness comes from the guarded enclosure, not this ratio.
 wire choose=CERTIFIED_ROWS!=0 && !descriptor[225] && supported &&
  long_geometry(descriptor[191:0]) && absolute_area<=(error_sum<<<6);
 wire old_ready,new_ready,old_active,new_active,old_returned,new_returned,old_idle,new_idle;
 wire [3:0] old_count,new_count,old_issue,new_issue;
 wire [7:0] old_hits,new_hits;wire [127:0] old_pixels,new_pixels;
 wire [31:0] old_issues,new_issues,old_stalls,new_stalls,old_probes,new_probes,old_rows,new_rows,old_candidates,new_candidates;
 wire signed [9:0] old_lb,old_lg,old_ug,old_ub;wire old_adaptive;
 assign ready=choose?(new_ready && !old_active && (!old_returned || out_ready)):
  (old_ready && !new_active && (!new_returned || out_ready));
 hw2_raster_context #(.TILE_LOG2(TILE_LOG2),.REGION_ENABLE(REGION_ENABLE),.HIERARCHICAL(HIERARCHICAL),
  .TRAVERSAL_STEPS(TRAVERSAL_STEPS),.EMPTY_ROW_BATCH(EMPTY_ROW_BATCH)) original
  (clk,rstn,valid && ready && !choose,old_ready,descriptor,free_credit,frame_complete,
   old_returned,old_count,old_hits,old_pixels,old_issue,old_idle,old_issues,old_stalls,
   committed_full,old_active,old_probes,old_rows,old_candidates,old_lb,old_lg,old_ug,old_ub,old_adaptive,
   step_enable,out_ready && !selected);
 hw2_certified_row_engine #(.ROWS((CERTIFIED_ROWS==0)?1:CERTIFIED_ROWS)) certified
  (clk,rstn,valid && ready && choose,new_ready,descriptor,free_credit,frame_complete,
   new_returned,new_count,new_hits,new_pixels,new_issue,new_idle,new_active,
   new_issues,new_stalls,new_probes,new_rows,new_candidates,step_enable,out_ready && selected);
 assign returned=selected?new_returned:old_returned;
 assign returned_count=selected?new_count:old_count;assign hits=selected?new_hits:old_hits;
 assign pixels=selected?new_pixels:old_pixels;assign issue_count=selected?new_issue:old_issue;
 assign idle=old_idle && new_idle;assign active=old_active || new_active;
 assign issues=old_issues+new_issues;assign credit_stalls=old_stalls+new_stalls;
 assign probe_issues=old_probes+new_probes;assign span_rows=old_rows+new_rows;assign candidates=old_candidates+new_candidates;
 assign lower_bad=selected?-10'sd1:old_lb;assign lower_good=selected?10'sd0:old_lg;
 assign upper_good=selected?10'sd0:old_ug;assign upper_bad=selected?10'sd256:old_ub;
 assign adaptive=selected?1'b1:old_adaptive;
 always @(posedge clk or negedge rstn)begin
  if(!rstn)selected<=0;else if(valid && ready)selected<=choose;
 end
endmodule
`endif
