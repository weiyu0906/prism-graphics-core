`ifndef HW2_RASTER_CONTEXT_V
`define HW2_RASTER_CONTEXT_V
`include "hw2_dw_edge.v"
`include "hw2_dw_row_batch.v"
`include "hw2_dw_exact_row_bounds.v"
module hw2_raster_context #(parameter TILE_LOG2=3, REGION_ENABLE=1, HIERARCHICAL=0, TRAVERSAL_STEPS=8, EMPTY_ROW_BATCH=0)(input clk,input rstn,input valid,output ready,
 input [226:0] descriptor,input [11:0] free_credit,input frame_complete,
 output reg returned,output reg [3:0] returned_count,
 output reg [7:0] hits,output reg [127:0] pixels,
 output [3:0] issue_count,output idle,
 output reg [31:0] issues,output reg [31:0] credit_stalls,
 input [4095:0] committed_full,output reg active,
 output reg [31:0] probe_issues,span_rows,candidates,
 output reg signed [9:0] lower_bad,lower_good,upper_good,upper_bad,output reg adaptive,input step_enable,input out_ready);
 `include "hw2_fp_functions.vh"
 `include "hw2_geometry_functions.vh"
 reg phase,row_started;
 reg [225:0] desc;
 reg [8:0] x,y,span_end;

 reg [2:0] lower_mask;
 reg [255:0] probed;

 reg [8:0] lx[0:7],ly[0:7],nx,ny;
 integer i,g,q,k,v,bad_bound,good_bound,position;
 reg [3:0] count;
 integer hint,lower_hint,upper_hint;
 reg hint_valid;
 reg duplicate_position;
 wire row_covered;integer skip_positions,skip_end;
 reg [31:0] skipped_candidates,skipped_rows;
 function automatic tile_full;
  input [8:0] px,py;input [4095:0] committed_map;
  reg [11:0] tile_id,x_tile,y_tile;
  begin
   x_tile={3'b0,px}>>TILE_LOG2;y_tile=({3'b0,py}>>TILE_LOG2)<<(8-TILE_LOG2);
   tile_id=x_tile|y_tile;
   tile_full=REGION_ENABLE && px<256 && py<256 && committed_map[tile_id];
  end
 endfunction
 wire [1023:0] committed8;
 wire [255:0] committed16;
 genvar b8,b16;
 generate if(HIERARCHICAL && TILE_LOG2==2) begin: hierarchy
  for(b8=0;b8<1024;b8=b8+1) begin: build8
   localparam integer BASE=(b8/32)*128+(b8%32)*2;
   assign committed8[b8]=committed_full[BASE] && committed_full[BASE+1] &&
    committed_full[BASE+64] && committed_full[BASE+65];
  end
  for(b16=0;b16<256;b16=b16+1) begin: build16
   localparam integer BASE=(b16/16)*64+(b16%16)*2;
   assign committed16[b16]=committed8[BASE] && committed8[BASE+1] &&
    committed8[BASE+32] && committed8[BASE+33];
  end
 end else begin: single_level
  assign committed8=0;assign committed16=0;
 end endgenerate
 function automatic [3:0] skip_level;
  input [8:0] px,py;input [4095:0] map4;input [1023:0] map8;input [255:0] map16;
  reg [9:0] id8,x8,y8;reg [7:0] id16;
  begin
   x8={1'b0,px}>>3;y8=({1'b0,py}>>3)<<5;id8=x8|y8;id16=((py>>4)<<4)|(px>>4);
   skip_level=0;
   if(tile_full(px,py,map4)) skip_level=TILE_LOG2;
   if(REGION_ENABLE && HIERARCHICAL && TILE_LOG2==2 && px<256 && py<256) begin
    if(map8[id8]) skip_level=3;
    if(map16[id16]) skip_level=4;
   end
  end
 endfunction
 reg [3:0] chosen_level;
 function automatic row_full;
  input [8:0] py;input [7:0] xl,xh;input [4095:0] committed_map;
  integer t;reg [11:0] tile_id;reg complete_row;
  begin
   complete_row=REGION_ENABLE && py<256 && xl<=xh;
   for(t=0;t<(256>>TILE_LOG2);t=t+1) begin
    tile_id=((py>>TILE_LOG2)<<(8-TILE_LOG2))+t;
    if(t*(1<<TILE_LOG2)<=xh && (t+1)*(1<<TILE_LOG2)>xl && !committed_map[tile_id]) complete_row=0;
   end
   row_full=complete_row;
  end
 endfunction
 assign row_covered=active && adaptive && !phase && row_full(y,desc[199:192],desc[207:200],committed_full);
 wire elastic_ready=!returned || out_ready;
 wire issue=step_enable && elastic_ready && active && !frame_complete && count!=0 && free_credit>={8'b0,count};
 wire [4:0] certified_row_prefix;
 hw2_dw_row_batch #(.ROWS(EMPTY_ROW_BATCH)) row_certificate(desc[191:0],desc[224],
  desc[199:192],desc[207:200],y,desc[223:216],certified_row_prefix);
 wire row_batch_eligible=active && !frame_complete && certified_row_prefix!=0 &&
  ((adaptive && !phase && !row_started && !row_covered) ||
   (!adaptive && x=={1'b0,desc[199:192]}));
 wire [8:0] batch_target_y=y+{4'b0,certified_row_prefix};
 reg batch_reject;
 reg [31:0] batch_events,batch_rows;
 wire exact_supported;wire [8:0] exact_lo,exact_hi;
 hw2_dw_exact_row_bounds exact_bounds(desc[191:0],desc[224],y[7:0],
  desc[199:192],desc[207:200],exact_supported,exact_lo,exact_hi);
 wire exact_row_start=active && !frame_complete && adaptive && !phase && !row_started &&
  !row_covered && certified_row_prefix==0 && exact_supported;
 reg [31:0] exact_rows,exact_bbox_steps;
 reg exact_bbox_use;
 reg [3:0] exact_count;
 reg [8:0] exact_next_x,exact_next_y,exact_start_x;
 wire advance=step_enable && elastic_ready && (issue || (active && !frame_complete && count==0 && (skip_positions!=0 || row_covered || batch_reject || exact_row_start || exact_bbox_use)));
 wire completing=advance && ((!adaptive && ny>{1'b0,desc[223:216]}) ||
  (adaptive && phase && ny>y && y=={1'b0,desc[223:216]}) ||
  (row_covered && y=={1'b0,desc[223:216]}) ||
  (batch_reject && ny>{1'b0,desc[223:216]}) ||
  (exact_row_start && ny>y && y=={1'b0,desc[223:216]}));
 assign issue_count=issue?count:4'b0;
 assign ready=elastic_ready && (!active || completing || frame_complete);
 assign idle=!active && !returned;
 // DW graphs are combinational; descriptor registers and traversal are unchanged.
 wire dw_span_enable;
 hw2_dw_use_span dw_span(descriptor[225:0],dw_span_enable);
 // Only broaden dispatch for nonempty finite full-fallback descriptors.
 // The original separately rounded edge graph and search state machine are unchanged.
 wire [8:0] guarded_box_width={1'b0,descriptor[207:200]}-{1'b0,descriptor[199:192]}+9'd1;
 wire guarded_finite=descriptor[30:23]!=8'hff && descriptor[62:55]!=8'hff &&
  descriptor[94:87]!=8'hff && descriptor[126:119]!=8'hff &&
  descriptor[158:151]!=8'hff && descriptor[190:183]!=8'hff;
 wire guarded_span_enable=descriptor[226] && !descriptor[225] && guarded_finite &&
  descriptor[199:192]<=descriptor[207:200] && descriptor[215:208]<=descriptor[223:216] &&
  guarded_box_width>=9'd17;
 wire selected_span_enable=dw_span_enable || guarded_span_enable;
 wire signed [31:0] dw_hints[0:2];
 wire [31:0] dw_load_delta[0:2];
 wire [2:0] dw_flags[0:7];
 genvar de,dl;
 generate
  for(de=0;de<3;de=de+1) begin: dw_edges
   hw2_dw_edge_hint hint(desc[de*64 +:64],desc[((de+1)%3)*64 +:64],y[7:0],dw_hints[de]);
   hw2_dw_fp #(.OP(1)) delta(descriptor[de*64+32 +:32],descriptor[((de+1)%3)*64+32 +:32],dw_load_delta[de]);
  end
  for(dl=0;dl<8;dl=dl+1) begin: dw_lanes
   hw2_dw_coverage coverage(desc[191:0],desc[224],lx[dl][7:0],ly[dl][7:0],dw_flags[dl]);
  end
 endgenerate
 always @* begin
  batch_reject=0;skip_positions=0;skip_end=0;chosen_level=0;
  nx=x;ny=y;count=0;bad_bound=0;good_bound=0;position=0;duplicate_position=0;
  exact_bbox_use=0;exact_count=0;exact_next_x=x;exact_next_y=y;exact_start_x=x;
  g=0;q=0;k=0;v=0;hint=0;lower_hint=0;upper_hint=255;hint_valid=0;
  for(i=0;i<8;i=i+1) begin lx[i]=0;ly[i]=y;end
  if(row_covered) begin ny=y+1'b1;end
  else if(exact_row_start)begin
   nx=exact_lo;
   for(i=0;i<8;i=i+1)if(nx<=exact_hi)begin
    lx[count[2:0]]=nx;ly[count[2:0]]=y;count=count+1'b1;nx=nx+9'd1;
   end
   if(nx>exact_hi)ny=y+9'd1;
  end else if(active && adaptive && !phase) begin
   if(!row_started) begin
    hint_valid=1;
    for(v=0;v<3;v=v+1) begin
     hint=dw_hints[v];
     if(hint<0) hint_valid=0;
     else if(lower_mask[v]) begin if(hint>lower_hint) lower_hint=hint;end
     else if(hint<upper_hint) upper_hint=hint;
    end
   end
   // Four probes for each of the two monotone conjunctions. Shared X
   // positions are evaluated once, so every issued lane is a distinct sample.
   for(g=0;g<2;g=g+1) begin
    bad_bound=(g==0)?$signed({{22{lower_bad[9]}},lower_bad}):$signed({{22{upper_good[9]}},upper_good});
    good_bound=(g==0)?$signed({{22{lower_good[9]}},lower_good}):$signed({{22{upper_bad[9]}},upper_bad});
    for(q=1;q<=4;q=q+1) begin
     if(hint_valid) position=((g==0)?lower_hint:upper_hint)+q-2;
     else position=bad_bound+((good_bound-bad_bound)*q)/5;
     duplicate_position=0;
     for(k=0;k<8;k=k+1) if(k<count && lx[k]==position) duplicate_position=1;
     if(position>bad_bound && position<good_bound && !duplicate_position &&
        (!hint_valid || q<=3)) begin
      lx[count[2:0]]=position;ly[count[2:0]]=y;count=count+1;
     end
    end
   end
   if(!row_started) begin
    for(q=0;q<2;q=q+1) begin
     position=(q==0)?{24'b0,desc[199:192]}:{24'b0,desc[207:200]};duplicate_position=0;
     for(k=0;k<8;k=k+1) if(k<count && lx[k]==position) duplicate_position=1;
     if(!duplicate_position) begin lx[count[2:0]]=position;ly[count[2:0]]=y;count=count+1;end
    end
   end
  end else if(active && adaptive) begin
   for(i=0;i<TRAVERSAL_STEPS;i=i+1) if(count<8 && nx<=span_end) begin
    chosen_level=skip_level(nx,y,committed_full,committed8,committed16);
    if(chosen_level!=0) begin
     skip_end=({23'b0,nx}|((32'd1<<chosen_level)-1));
     if(skip_end>{23'b0,span_end}) skip_end={23'b0,span_end};
     skip_positions=skip_positions+skip_end-{23'b0,nx}+1;nx=skip_end+1;
    end else begin lx[count[2:0]]=nx;ly[count[2:0]]=y;count=count+1;nx=nx+1'b1;end
   end
   if(nx>span_end) ny=y+1'b1;
  end else begin
   for(i=0;i<TRAVERSAL_STEPS;i=i+1) if(count<8 && active && ny<={1'b0,desc[223:216]}) begin
    chosen_level=skip_level(nx,ny,committed_full,committed8,committed16);
    if(chosen_level!=0) begin
     skip_end=({23'b0,nx}|((32'd1<<chosen_level)-1));
     if(skip_end>{24'b0,desc[207:200]}) skip_end={24'b0,desc[207:200]};
     skip_positions=skip_positions+skip_end-{23'b0,nx}+1;nx=skip_end+1;
    end else begin lx[count[2:0]]=nx;ly[count[2:0]]=ny;count=count+1;nx=nx+1'b1;end
    if(nx>{1'b0,desc[207:200]}) begin nx={1'b0,desc[199:192]};ny=ny+1'b1;end
   end
  end
  // A second legal nonadaptive plan clips this row using the exact original
  // FP32 predicate. Keep the original plan unless the new cursor is strictly
  // farther ahead AND its credit is already available. In particular, original
  // committed-tile skips across multiple rows remain eligible to win.
  if(active && !adaptive && !frame_complete && exact_supported)begin
   exact_start_x=(x<exact_lo)?exact_lo:x;exact_next_x=exact_start_x;
   for(i=0;i<8;i=i+1)if(exact_next_x<=exact_hi)begin
    exact_count=exact_count+4'd1;exact_next_x=exact_next_x+9'd1;
   end
   if(exact_next_x>exact_hi)begin
    exact_next_x={1'b0,desc[199:192]};exact_next_y=y+9'd1;
   end
   if((exact_next_y>ny || (exact_next_y==ny && exact_next_x>nx)) &&
      free_credit>={8'd0,exact_count})begin
    exact_bbox_use=1;count=exact_count;nx=exact_next_x;ny=exact_next_y;
    skip_positions=0;
    for(i=0;i<8;i=i+1)begin
     lx[i]=(i<exact_count)?(exact_start_x+i):9'd0;ly[i]=y;
    end
   end
  end
  // Full traversal keeps its complete original plan unless the proven-empty
  // cursor dominates it; no wasted step for narrow boxes or committed regions.
  if(row_batch_eligible && (adaptive || batch_target_y>ny ||
     (batch_target_y==ny && nx=={1'b0,desc[199:192]}))) begin
   batch_reject=1;count=0;skip_positions=0;
   nx={1'b0,desc[199:192]};ny=batch_target_y;
  end
 end

 integer l,p,sample_x;
 reg signed [31:0] nlb,nlg,nug,nub;
 reg [2:0] flags,load_mask;
 reg [31:0] delta;
 reg [255:0] seen;
 reg all_seen,row_done;
 reg [31:0] skipped_candidates_next,skipped_rows_next;
 reg active_next;
 reg adaptive_next;
 reg phase_next;
 reg row_started_next;
 reg returned_next;
 reg [3:0] returned_count_next;
 reg [7:0] hits_next;
 reg [127:0] pixels_next;
 reg [225:0] desc_next;
 reg [31:0] issues_next;
 reg [31:0] credit_stalls_next;
 reg [31:0] probe_issues_next;
 reg [31:0] span_rows_next;
 reg [31:0] candidates_next;
 reg [8:0] x_next;
 reg [8:0] y_next;
 reg [8:0] span_end_next;
 reg signed [9:0] lower_bad_next;
 reg signed [9:0] lower_good_next;
 reg signed [9:0] upper_good_next;
 reg signed [9:0] upper_bad_next;
 reg [2:0] lower_mask_next;
 reg [255:0] probed_next;
 always @* begin
  skipped_candidates_next=skipped_candidates;skipped_rows_next=skipped_rows;
  active_next=active;
  adaptive_next=adaptive;
  phase_next=phase;
  row_started_next=row_started;
  returned_next=returned;
  returned_count_next=returned_count;
  hits_next=hits;
  pixels_next=pixels;
  desc_next=desc;
  issues_next=issues;
  credit_stalls_next=credit_stalls;
  probe_issues_next=probe_issues;
  span_rows_next=span_rows;
  candidates_next=candidates;
  x_next=x;
  y_next=y;
  span_end_next=span_end;
  lower_bad_next=lower_bad;
  lower_good_next=lower_good;
  upper_good_next=upper_good;
  upper_bad_next=upper_bad;
  lower_mask_next=lower_mask;
  probed_next=probed;
  l=0;p=0;nlb=0;nlg=0;nug=0;nub=0;sample_x=0;
  flags=0;load_mask=0;delta=0;seen=0;all_seen=0;row_done=0;
   if(elastic_ready)begin returned_next=issue;hits_next=0;end
   if(active && free_credit<{8'b0,count}) credit_stalls_next=credit_stalls+1'b1;
   if(advance) begin
    skipped_candidates_next=skipped_candidates+skip_positions;
    if(issue) begin issues_next=issues+1'b1;candidates_next=candidates+count;returned_count_next=count;end
    nlb=$signed({{22{lower_bad[9]}},lower_bad});nlg=$signed({{22{lower_good[9]}},lower_good});nug=$signed({{22{upper_good[9]}},upper_good});nub=$signed({{22{upper_bad[9]}},upper_bad});
    seen=probed;row_done=0;
    for(l=0;l<8;l=l+1) if(l<count) begin
     pixels_next[l*16 +:16]={ly[l][7:0],lx[l][7:0]};
     flags=dw_flags[l];
     hits_next[l]=(flags==7);
     if(adaptive && !phase) begin
      sample_x=$signed({23'b0,lx[l]});
      if(flags==7) seen[lx[l][7:0]]=1;
      if((flags & lower_mask)==lower_mask) begin if(sample_x<nlg) nlg=sample_x;end
      else if(sample_x>nlb) nlb=sample_x;
      if((flags & ~lower_mask)==(~lower_mask & 3'b111)) begin if(sample_x>nug) nug=sample_x;end
      else if(sample_x<nub) nub=sample_x;
     end
    end
    if(row_covered) begin row_done=1;skipped_rows_next=skipped_rows+1'b1;end
    else if(batch_reject && adaptive) begin row_done=1;end
    else if(exact_row_start)begin
     span_rows_next=span_rows+1'b1;row_started_next=1;probed_next=0;
     if(ny>y)row_done=1;
     else begin phase_next=1;x_next=nx;span_end_next=exact_hi;end
    end else if(adaptive && !phase) begin
     probe_issues_next=probe_issues+1'b1;probed_next=seen;row_started_next=1;
     lower_bad_next=nlb[9:0];lower_good_next=nlg[9:0];upper_good_next=nug[9:0];upper_bad_next=nub[9:0];
     if(nlb>=nub-1) begin span_rows_next=span_rows+1'b1;row_done=1;end
     else if(nlg-nlb==1 && nub-nug==1) begin
      span_rows_next=span_rows+1'b1;all_seen=1;
      for(p=0;p<256;p=p+1) if(p>=nlg && p<=nug && !seen[p]) all_seen=0;
      if(nlg>nug || all_seen) row_done=1;
      else begin phase_next=1;x_next=nlg[8:0];span_end_next=nug[8:0];end
     end
    end else if(adaptive) begin
     x_next=nx;if(ny>y) row_done=1;
    end else begin x_next=nx;y_next=ny;if(ny>{1'b0,desc[223:216]}) active_next=0;end
    if(adaptive && row_done) begin
     if((batch_reject && ny>{1'b0,desc[223:216]}) || y=={1'b0,desc[223:216]}) active_next=0;
     else begin
      y_next=batch_reject?ny:y+1'b1;phase_next=0;probed_next=0;row_started_next=0;
      lower_bad_next=$signed({2'b0,desc[199:192]})-1;
      lower_good_next=(lower_mask==0)?$signed({2'b0,desc[199:192]}):$signed({2'b0,desc[207:200]})+1;
      upper_good_next=(lower_mask==7)?$signed({2'b0,desc[207:200]}):$signed({2'b0,desc[199:192]})-1;
      upper_bad_next=$signed({2'b0,desc[207:200]})+1;
     end
    end
   end
   // The previous packet still uses the old descriptor. Loading afterward
   // gives the next triangle priority over its completed traversal state.
   if(valid && ready) begin
    desc_next=descriptor[225:0];x_next={1'b0,descriptor[199:192]};y_next={1'b0,descriptor[215:208]};
    active_next=!descriptor[225];adaptive_next=selected_span_enable;phase_next=0;probed_next=0;row_started_next=0;
    load_mask=0;
    for(l=0;l<3;l=l+1) begin
     delta=dw_load_delta[l];
     load_mask[l]=(delta[31]==descriptor[224]);
    end
    lower_mask_next=load_mask;
    lower_bad_next=$signed({2'b0,descriptor[199:192]})-1;
    lower_good_next=(load_mask==0)?$signed({2'b0,descriptor[199:192]}):$signed({2'b0,descriptor[207:200]})+1;
    upper_good_next=(load_mask==7)?$signed({2'b0,descriptor[207:200]}):$signed({2'b0,descriptor[199:192]})-1;
    upper_bad_next=$signed({2'b0,descriptor[207:200]})+1;
   end
   // Every active pixel has already passed coverage and entered the writer.
   // Keep draining descriptors and all pending backend work before finish.
   if(frame_complete) begin active_next=0;returned_next=0;hits_next=0;end
 end
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   skipped_candidates<=0;skipped_rows<=0;batch_events<=0;batch_rows<=0;exact_rows<=0;exact_bbox_steps<=0;
   active<=0;
   adaptive<=0;
   phase<=0;
   row_started<=0;
   returned<=0;
   returned_count<=0;
   hits<=0;
   pixels<=0;
   desc<=0;
   issues<=0;
   credit_stalls<=0;
   probe_issues<=0;
   span_rows<=0;
   candidates<=0;
   x<=0;
   y<=0;
   span_end<=0;
   lower_bad<=0;
   lower_good<=0;
   upper_good<=0;
   upper_bad<=0;
   lower_mask<=0;
   probed<=0;
  end else begin
   if(exact_row_start && advance)exact_rows<=exact_rows+32'd1;
   if(exact_bbox_use && advance && !batch_reject)exact_bbox_steps<=exact_bbox_steps+32'd1;
   if(batch_reject && advance) begin batch_events<=batch_events+1'b1;batch_rows<=batch_rows+{27'b0,certified_row_prefix};end
   skipped_candidates<=skipped_candidates_next;skipped_rows<=skipped_rows_next;
   active<=active_next;
   adaptive<=adaptive_next;
   phase<=phase_next;
   row_started<=row_started_next;
   returned<=returned_next;
   returned_count<=returned_count_next;
   hits<=hits_next;
   pixels<=pixels_next;
   desc<=desc_next;
   issues<=issues_next;
   credit_stalls<=credit_stalls_next;
   probe_issues<=probe_issues_next;
   span_rows<=span_rows_next;
   candidates<=candidates_next;
   x<=x_next;
   y<=y_next;
   span_end<=span_end_next;
   lower_bad<=lower_bad_next;
   lower_good<=lower_good_next;
   upper_good<=upper_good_next;
   upper_bad<=upper_bad_next;
   lower_mask<=lower_mask_next;
   probed<=probed_next;
  end
 end
endmodule
`endif
