`timescale 1ns/1ps
`include "hw2_protocol.v"
`include "hw2_matvec_compact.v"
`include "hw2_vertex_dispatch.v"
`include "hw2_vertex_early.v"
`include "hw2_vertex_grouped.v"
`include "hw2_descriptor_elastic_fifo.v"



`include "hw2_gather4.v"
`include "hw2_xy_store4.v"
`include "hw2_index_stream.v"
`include "hw2_index_ready_stream.v"
`include "hw2_setup.v"



`include "hw2_backend_prefilter.v"
`include "hw2_parallel_raster_prefilter.v"
`include "hw2_completed_cache.v"
`include "hw2_completed_xy_cache.v"
`include "hw2_completed_geometry_ids.v"
`include "hw2_committed_regions.v"
`include "hw2_xyz_reader.v"

`include "hw2_scene_reject.v"
`include "hw2_coverage_closure.v"
`include "hw2_rectangle_closure.v"
`include "hw2_coverage_row_closure.v"

module core #(parameter CACHE_ENTRIES=256,CACHE_AW=8,REGION_LOG2=2,REGION_HIER=1,DESCRIPTOR_AW=10,RASTER_STEPS=64,XY_CACHE_ENTRIES=512,XY_CACHE_AW=9,INDEX_TRIPLET_AW=16,INDEX_BURST=1,INDEX_BURST_POLICY=2,ROW_BATCH=16,EARLY_KEY=1,EARLY_WAYS=4,XYZ_AW=5,VERTEX_EARLY_START=1,INPUT_FIRST_VALID=1,PARALLEL_CONTEXTS=8,PARALLEL_QUEUE_AW=2,PARALLEL_POLICY=0,DEFERRED_KEY=1,VERTEX_MATVEC_STAGES=1,EARLY_MV=1,SCENE_REJECT=1,CERTIFIED_ROWS=16,GEOMETRY_KEY=1,INDEX_BURST_LIMIT=8,XY_READ_PORTS=4,GATHER_CONTEXT_AW=7,CLOSURE_ENABLE=1,CLOSURE_LANES=64) (
 input clk,rstn,input [7:0] width,height,input [15:0] nvertex,ntriangle,
 input [31:0] matrix,input valid,output wire finish,
 output wire [19:0] addrv,output wire wev,output wire [31:0] wdatav,input [31:0] rdatav,
 output wire [19:0] addri,output wire wei,output wire [31:0] wdatai,input [31:0] rdatai,
 output wire [19:0] addrf,output wire wef,output wire [31:0] wdataf,input [31:0] rdataf);
 wire started,matrix_complete;
 wire frame_complete,viewport_complete,vertex_responses_pending;
 wire scene_empty,scene_evaluated;
 wire coverage_closed,closure_eligible,closure_built;
 wire tuple_coverage_closed,rectangle_coverage_closed,rectangle_eligible,row_coverage_closed,row_eligible;
 wire [16:0] rectangle_checked;
 assign coverage_closed=tuple_coverage_closed || rectangle_coverage_closed || row_coverage_closed;
 wire [16:0] closure_missing,closure_scanned;
 wire [31:0] closure_samples;
 wire semantic_stop=scene_empty || coverage_closed || viewport_complete;
 wire [16:0] scene_seen;
 // Index responses have two registered valid stages. After stopping issue,
 // allow both stages to capture their owned responses before certified finish.
 reg [1:0] scene_response_drain;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) scene_response_drain<=2'b00;
  else scene_response_drain<={scene_response_drain[0],scene_empty};
 end
 wire raster_stop=frame_complete || semantic_stop;
 wire [5:0] matrix_count;
 wire [1023:0] matrices;
 wire [7:0] w,h;
 wire [15:0] nv,nt;
 hw2_matrix_capture capture(clk,rstn,valid,matrix,width,height,nvertex,ntriangle,
  started,matrix_complete,matrix_count,matrices,w,h,nv,nt);
 assign wev=1'b0;assign wdatav=32'b0;
 assign wei=1'b0;assign wdatai=32'b0;
 // Configurations are fixed by SPEC. First valid may register address zero;
 // the SRAM samples it on the following edge. Never accept pre-valid data.
 wire [15:0] read_nv=(!started && INPUT_FIRST_VALID)?nvertex:nv;
 wire [15:0] read_nt=(!started && INPUT_FIRST_VALID)?ntriangle:nt;
 wire input_read_enable=(started || (INPUT_FIRST_VALID && valid)) && !finish && !semantic_stop;
 wire [19:0] vertex_words={4'b0,read_nv}*20'd3;
 wire [19:0] index_words={4'b0,read_nt}*20'd3;
 // Bijective two-ended stream schedule; each triplet keeps its XYZ/ABC word order.
 wire [19:0] linear_vertex_address,linear_index_address;
 function automatic [19:0] interleaved_address;
  input [19:0] address;input [15:0] count;
  reg [19:0] item,word_offset,q,physical_item;
  begin
   item=address/20'd3;word_offset=address%20'd3;physical_item=item;q=0;
   if(count>16'd16 && item>=20'd8 && item+20'd8<{4'd0,count})begin
    q=item-20'd8;
    physical_item=q[0]?({4'd0,count}-20'd9-(q>>1)):(20'd8+(q>>1));
   end
   interleaved_address=physical_item*20'd3+word_offset;
  end
 endfunction
 function automatic [31:0] relabeled_index;
  input [31:0] word;input [15:0] count;
  reg [16:0] position,split,logical_id;
  begin
   position={1'b0,word[15:0]};split=17'd8+(({1'b0,count}-17'd15)>>1);
   logical_id=position;
   if(word[31:16]==0 && word[15:0]<count && count>16'd16 && position>=17'd8 && position+17'd8<{1'b0,count})begin
    if(position<split)logical_id=17'd8+((position-17'd8)<<1);
    else logical_id=17'd9+(({1'b0,count}-17'd9-position)<<1);
   end
   relabeled_index=(word[31:16]==0 && word[15:0]<count)?{16'd0,logical_id[15:0]}:word;
  end
 endfunction
 localparam [16:0] INTERLEAVE_WINDOW=(17'd1<<DESCRIPTOR_AW);
 wire interleave_enabled=({1'b0,read_nv}<=INTERLEAVE_WINDOW) &&
  ({1'b0,read_nt}<=INTERLEAVE_WINDOW);
 wire [31:0] relabeled_index_data=interleave_enabled?relabeled_index(rdatai,read_nv):rdatai;
 assign addrv=interleave_enabled?interleaved_address(linear_vertex_address,read_nv):linear_vertex_address;
 assign addri=interleave_enabled?interleaved_address(linear_index_address,read_nt):linear_index_address;

 wire vertex_valid,index_valid,vertex_read_done,index_read_done,index_ready;
 wire [19:0] index_tag,vertex_issued,index_issued;
 wire [31:0] index_data;
 wire [95:0] raw_xyz;
 wire [15:0] vertex_number;
 // Each operator has its own captured-data guard. Only a currently valid
 // final Mp word may bypass capture; no future matrix beat is predicted.
 wire transform_input_ready,transform_idle;
 wire projection_ready=matrix_complete ||
  (VERTEX_EARLY_START && valid && matrix_count==6'd31);
 wire vertex_feed_ready=(EARLY_MV?(matrix_complete ||
  (VERTEX_EARLY_START && matrix_count>=6'd16)):projection_ready) && transform_input_ready && !viewport_complete;
 wire [1023:0] transform_matrices=(EARLY_MV && valid && matrix_count==6'd31)?
  {matrix,matrices[991:0]}:matrices;
 hw2_xyz_reader #(.AW(XYZ_AW)) vertex_reader(clk,rstn,input_read_enable,vertex_words,
  linear_vertex_address,rdatav,vertex_feed_ready,vertex_valid,vertex_number,raw_xyz,vertex_read_done,vertex_issued,vertex_responses_pending);
 wire index_three_valid,index_fast_enable,index_raw_fast;
 wire [31:0] index_data1,index_data2;
 wire [3:0] index_consume_count;
 wire [1:0] gather_consume_count;
 wire gather_index_ready,gather_boundary;
 wire [EARLY_WAYS*96-1:0] index_peek_words;
 wire [EARLY_WAYS-1:0] index_peek_valid,early_cache_hits,early_legal;
 wire [EARLY_WAYS-1:0] geometry_cache_hits;
 wire [EARLY_WAYS*48-1:0] early_keys;
 wire [EARLY_WAYS:0] prefix_hits;
 wire [2:0] prefix_count[0:EARLY_WAYS];
 assign prefix_hits[0]=EARLY_KEY && gather_boundary;
 assign prefix_count[0]=3'd0;
 genvar early_lane;
 generate for(early_lane=0;early_lane<EARLY_WAYS;early_lane=early_lane+1)begin: early_lookup
  wire [95:0] words=index_peek_words[early_lane*96+:96];
  localparam [2:0] RETIRED=early_lane+1;
  assign early_keys[early_lane*48+:48]={words[79:64],words[47:32],words[15:0]};
  assign early_legal[early_lane]=(words[31:16]==0 && words[15:0]<nv &&
   words[63:48]==0 && words[47:32]<nv && words[95:80]==0 && words[79:64]<nv);
  assign prefix_hits[early_lane+1]=prefix_hits[early_lane] && index_peek_valid[early_lane] &&
   early_legal[early_lane] && (early_cache_hits[early_lane] || geometry_cache_hits[early_lane]);
  assign prefix_count[early_lane+1]=prefix_hits[early_lane+1]?RETIRED:prefix_count[early_lane];
 end endgenerate
 wire [47:0] early_key=early_keys[47:0];
 wire early_indices_valid=early_legal[0];
 wire [2:0] early_retire_count=(coverage_closed || viewport_complete)?3'd0:prefix_count[EARLY_WAYS];
 wire early_bypass=(early_retire_count!=0);
 wire [3:0] early_pop_words={1'b0,early_retire_count}*4'd3;
 wire deferred_key_match,deferred_key_prefix_match;
 wire deferred_head_wait=!coverage_closed && !viewport_complete && DEFERRED_KEY && EARLY_KEY && !early_bypass && gather_boundary &&
  index_valid && !index_three_valid && deferred_key_prefix_match;
 wire deferred_bypass=!coverage_closed && !viewport_complete && DEFERRED_KEY && EARLY_KEY && !early_bypass && gather_boundary &&
  index_valid && index_three_valid && deferred_key_match;
 wire [2:0] gather_retire_count=early_bypass?early_retire_count:(deferred_bypass?3'd1:3'd0);
 assign index_ready=!coverage_closed && !viewport_complete && (early_bypass || deferred_bypass || (!deferred_head_wait && gather_index_ready));
 assign index_consume_count=(coverage_closed || viewport_complete)?4'd0:(early_bypass?early_pop_words:(deferred_bypass?4'd3:{2'b0,gather_consume_count}));
 reg [31:0] deferred_key_hits;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) deferred_key_hits<=0;
  else if(deferred_bypass) deferred_key_hits<=deferred_key_hits+1'b1;
 end
 reg [31:0] early_key_hits;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) early_key_hits<=0;
  else if(early_bypass) early_key_hits<=early_key_hits+{29'b0,early_retire_count};
 end
 wire index_responses_pending;
 reg [16:0] ready_prefix;
 wire bucket_schedule_enabled=({1'b0,read_nv}>INTERLEAVE_WINDOW) && read_nv>=read_nt;
 hw2_index_ready_stream #(.TRIPLET_AW(INDEX_TRIPLET_AW),.BURST_ENABLE(INDEX_BURST),.LOOKAHEAD(EARLY_WAYS)) index_reader
  (clk,rstn,input_read_enable,index_words,
  linear_index_address,relabeled_index_data,index_ready,index_valid,index_tag,index_data,index_read_done,index_issued,
  index_consume_count,index_three_valid,index_data1,index_data2,index_raw_fast,index_peek_words,index_peek_valid,
  index_responses_pending,bucket_schedule_enabled,ready_prefix,nv);

 wire transform_issue=vertex_feed_ready && vertex_valid;
 wire transformed;
 wire [15:0] transformed_tag;
 wire [63:0] transformed_xy;
 hw2_vertex_dispatch #(.MATVEC_STAGES(VERTEX_MATVEC_STAGES),.DECOUPLED(EARLY_MV)) transform(clk,rstn,transform_issue,vertex_number,raw_xyz[31:0],raw_xyz[63:32],raw_xyz[95:64],
  transform_matrices,w,h,transformed,transformed_tag,transformed_xy,projection_ready,transform_input_ready,transform_idle);
 hw2_scene_reject scene(clk,rstn,SCENE_REJECT!=0,transformed,transformed_tag,transformed_xy,nv,w,h,
  started && matrix_complete && vertex_read_done && transform_idle && ready_prefix=={1'b0,nv},
  scene_empty,scene_evaluated,scene_seen);
 hw2_coverage_closure #(.LANES(CLOSURE_LANES)) closure(clk,rstn,CLOSURE_ENABLE!=0,finish || scene_empty,nv,w,h,
  transformed,transformed_tag,transformed_xy,
  started && matrix_complete && vertex_read_done && transform_idle && ready_prefix=={1'b0,nv},
  wef,addrf,wdataf,tuple_coverage_closed,closure_eligible,closure_built,closure_missing,closure_scanned,closure_samples);
 hw2_rectangle_closure rectangle_proof(clk,rstn,finish || scene_empty,nv,w,h,
  transformed,transformed_tag,transformed_xy,
  started && matrix_complete && vertex_read_done && transform_idle && ready_prefix=={1'b0,nv},
  wef,addrf,wdataf,rectangle_coverage_closed,rectangle_eligible,rectangle_checked);
 hw2_coverage_row_closure row_proof(clk,rstn,finish || scene_empty,nv,w,h,
  transformed,transformed_tag,transformed_xy,
  started && matrix_complete && vertex_read_done && transform_idle && ready_prefix=={1'b0,nv},
  wef,addrf,wdataf,row_coverage_closed,row_eligible,viewport_complete);
 always @(posedge clk or negedge rstn) begin
  if(!rstn) ready_prefix<=0;
  else begin
   if(transformed) ready_prefix<=ready_prefix+1'b1;
  end
 end
 wire read0,read1,read2,read3;
 wire [15:0] xy_addr0,xy_addr1,xy_addr2,xy_addr3;
 wire [63:0] xy_data0,xy_data1,xy_data2,xy_data3;
 hw2_xy_store4 xy_store(clk,rstn,transformed,transformed_tag,transformed_xy,
  read0,xy_addr0,xy_data0,read1,xy_addr1,xy_data1,read2,xy_addr2,xy_data2,read3,xy_addr3,xy_data3);
 wire triangle_valid,triangle_ready,triangle_bad,gather_idle;
 wire [15:0] triangle_id;
 wire [191:0] triangle_xy;
 wire [47:0] triangle_key;
 wire [31:0] xy_stalls,context_stalls;
 wire gather_responses_pending;
 hw2_gather4 #(.READ_PORTS(XY_READ_PORTS),.CONTEXT_AW(GATHER_CONTEXT_AW),.EARLY_ENABLE(EARLY_KEY),.COALESCE_ENABLE(DEFERRED_KEY)) gather(clk,rstn,nv,ready_prefix,index_valid && !early_bypass && !deferred_bypass && !deferred_head_wait && !semantic_stop,index_data,gather_index_ready,
  read0,xy_addr0,xy_data0,read1,xy_addr1,xy_data1,
  triangle_valid,triangle_ready,triangle_xy,triangle_bad,triangle_id,gather_idle,xy_stalls,context_stalls,triangle_key,
  index_three_valid,index_data1,index_data2,index_fast_enable,gather_consume_count,gather_retire_count,gather_boundary,deferred_key_match,deferred_key_prefix_match,read2,xy_addr2,xy_data2,read3,xy_addr3,xy_data3,gather_responses_pending);
 wire setup_valid,setup_ready,setup_triangle_ready;
 wire gather_hit,descriptor_hit,cache_hit0,cache_hit1;
 wire xy_cache_hit0,xy_cache_hit1;
 assign gather_hit=(cache_hit0 || xy_cache_hit0) && !triangle_bad;
 assign triangle_ready=!coverage_closed && !viewport_complete && (gather_hit || setup_triangle_ready);
 reg [48:0] setup_meta;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) setup_meta<=0;
  else if(triangle_valid && triangle_ready && !gather_hit) setup_meta<={!triangle_bad,triangle_key};
 end
 wire [226:0] setup_descriptor;
 wire [275:0] queued_descriptor;
 wire [31:0] bbox_fallbacks,bbox_expansions;
 hw2_setup setup(clk,rstn,triangle_valid && !gather_hit && !semantic_stop,setup_triangle_ready,triangle_xy,triangle_bad,w,h,
  setup_valid,setup_ready,setup_descriptor,bbox_fallbacks,bbox_expansions);
 wire descriptor_empty,descriptor_full,raster_ready;
 wire region_active,region_adaptive;
 wire [11:0] free_credit,max_live,max_frame;
 reg descriptor_burst;
 reg active_key_valid,active_key_cacheable,completed_pending;
 reg [47:0] active_key,pending_key;
 reg [191:0] active_xy_key,pending_xy_key;
 wire [DESCRIPTOR_AW:0] descriptor_count;
 wire parallel_completion,parallel_cacheable;
 wire [47:0] parallel_key;wire [191:0] parallel_xy;
 localparam [DESCRIPTOR_AW:0] PACKED_DESCRIPTOR_LIMIT=128;
 localparam [DESCRIPTOR_AW:0] BURST_RELEASE_LIMIT=64;
 wire burst_trigger=(region_active && region_adaptive) || free_credit<12'd8;
 assign setup_ready=!descriptor_full &&
  (burst_trigger || descriptor_burst || descriptor_count<PACKED_DESCRIPTOR_LIMIT);
 always @(posedge clk or negedge rstn) begin
  if(!rstn) descriptor_burst<=0;
  else descriptor_burst<=burst_trigger || (descriptor_burst && descriptor_count>BURST_RELEASE_LIMIT);
 end
 assign descriptor_hit=(cache_hit1 || xy_cache_hit1) && queued_descriptor[274];
 // Delay a matching next descriptor until the existing completion insert is visible.
 // Only a full completed-cache hit bypasses coverage; in-flight identity is not a hit.
 wire descriptor_defer=!frame_complete && !descriptor_empty && queued_descriptor[274] && !descriptor_hit &&
  ((parallel_completion && parallel_cacheable && queued_descriptor[273:226]==parallel_key) ||
   (completed_pending && queued_descriptor[273:226]==pending_key));
 wire descriptor_pop=!semantic_stop && !descriptor_empty && (descriptor_hit || (raster_ready && !descriptor_defer));
 wire raster_accept=!semantic_stop && !descriptor_empty && !descriptor_hit && raster_ready && !descriptor_defer;
 // Add fallback at the high end; cacheable/key/legacy payload keep their positions.
 hw2_descriptor_elastic_fifo #(.WIDTH(276),.DEPTH(32'd1<<DESCRIPTOR_AW),.AW(DESCRIPTOR_AW),.CW(DESCRIPTOR_AW+1)) descriptors
  (clk,rstn,setup_valid && setup_ready,{setup_descriptor[226],setup_meta,setup_descriptor[225:0]},
   descriptor_pop,queued_descriptor,descriptor_empty,descriptor_full,descriptor_count);
 wire raster_returned,raster_idle,raster_finish_idle;
 // Catch up only when completed vertices and an available downstream make
 // burst intake useful. The scalar stream continues while raster is busy.
 localparam [DESCRIPTOR_AW:0] INDEX_ADMISSION_LIMIT=INDEX_BURST_LIMIT;
 wire burst_downstream_room=!descriptor_full &&
  descriptor_count<INDEX_ADMISSION_LIMIT && free_credit>=12'd8;
 wire head_vertices_ready=index_three_valid &&
  index_data[31:16]==0 && index_data1[31:16]==0 && index_data2[31:16]==0 &&
  {1'b0,index_data[15:0]}<ready_prefix && {1'b0,index_data1[15:0]}<ready_prefix &&
  {1'b0,index_data2[15:0]}<ready_prefix;
 assign index_fast_enable=index_raw_fast && ((INDEX_BURST_POLICY==0) ||
  ((ready_prefix=={1'b0,nv} || head_vertices_ready) && (frame_complete ||
   (raster_idle && descriptor_empty && !setup_valid) ||
   ((INDEX_BURST_POLICY==2) && burst_downstream_room))));
 wire [3:0] returned_count,issue_count;
 wire [7:0] hits;
 wire [127:0] pixels;
 wire [31:0] raster_issues,credit_stalls,duplicates,bank_stalls;
 wire [31:0] frame_writes;
 wire frame_valid,frame_ready,backend_idle;
 wire [15:0] frame_pixel;
 assign frame_complete=matrix_complete && w!=0 && h!=0 &&
  frame_writes==({24'b0,w}*{24'b0,h});
 wire [4095:0] committed_full,accepted_full;
 wire [PARALLEL_CONTEXTS*128-1:0] prefilter_pixels;
 wire [PARALLEL_CONTEXTS*8-1:0] prefilter_seen;
 // Accepted tiles promise future same-color writes; physical ledger is separate.
 // Other tile granularities retain the original physical-only fallback.
 wire [4095:0] raster_regions=committed_full | ((REGION_LOG2==2)?accepted_full:4096'd0);
 wire [31:0] region_probes,region_rows,region_candidates;
 wire signed [9:0] region_lower_bad,region_lower_good,region_upper_good,region_upper_bad;
 hw2_committed_regions #(.LG(REGION_LOG2)) regions(clk,rstn,wef,addrf[15:0],w,h,committed_full);
 hw2_parallel_raster_prefilter #(.TILE_LOG2(REGION_LOG2),.HIERARCHICAL(REGION_HIER),.TRAVERSAL_STEPS(RASTER_STEPS),.EMPTY_ROW_BATCH(ROW_BATCH),
  .CONTEXTS(PARALLEL_CONTEXTS),.QUEUE_AW(PARALLEL_QUEUE_AW),.POLICY(PARALLEL_POLICY),.CERTIFIED_ROWS(CERTIFIED_ROWS)) raster
  (.clk(clk),.rstn(rstn),.valid(!semantic_stop && !descriptor_empty && !descriptor_hit && !descriptor_defer),.ready(raster_ready),
   .descriptor({queued_descriptor[275],queued_descriptor[225:0]}),.free_credit(free_credit),.frame_complete(raster_stop),
   .returned(raster_returned),.returned_count(returned_count),.hits(hits),.pixels(pixels),
   .issue_count(issue_count),.idle(raster_idle),.finish_idle(raster_finish_idle),.issues(raster_issues),.credit_stalls(credit_stalls),
   .committed_full(raster_regions),.active(region_active),.probe_issues(region_probes),
   .adaptive(region_adaptive),
   .span_rows(region_rows),.candidates(region_candidates),.lower_bad(region_lower_bad),
   .lower_good(region_lower_good),.upper_good(region_upper_good),.upper_bad(region_upper_bad),
   .key_cacheable(queued_descriptor[274]),.key(queued_descriptor[273:226]),.writer_needs(!frame_valid),
   .completion(parallel_completion),.completion_cacheable(parallel_cacheable),.completion_key(parallel_key),.completion_xy(parallel_xy),.seen_pixels(prefilter_pixels),.seen_hits(prefilter_seen));
 // Retiring metadata follows actual raster acceptance, including empty descriptors.
 // The delayed insertion edge is after the last returned packet enters backend.
 wire cache_insert=completed_pending && !frame_complete && !coverage_closed;
 // Exact ordered XY-bit identity becomes a queryable key only after every
 // transformed vertex has a stable label. Unsupported scenes use the original
 // index/XY/cache path. Insert follows the original irrevocable completion.
 hw2_completed_geometry_ids #(.WAYS(EARLY_WAYS),.AW(16),.ENABLE(GEOMETRY_KEY)) geometry_ids
  (clk,rstn,nv,ready_prefix=={1'b0,nv},transformed,transformed_tag,transformed_xy,
   cache_insert,pending_xy_key,early_keys,index_peek_valid & early_legal,geometry_cache_hits);
 reg [31:0] geometry_key_hits;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) geometry_key_hits<=0;
  else if(early_bypass && |geometry_cache_hits) geometry_key_hits<=geometry_key_hits+{29'b0,early_retire_count};
 end
 hw2_completed_cache #(.ENTRIES(CACHE_ENTRIES),.AW(CACHE_AW),.EARLY_ENABLE(EARLY_KEY),.EARLY_WAYS(EARLY_WAYS)) completed_cache
  (clk,rstn,triangle_key,queued_descriptor[273:226],cache_hit0,cache_hit1,cache_insert,pending_key,early_keys,early_cache_hits);
 hw2_completed_xy_cache #(.ENTRIES(XY_CACHE_ENTRIES),.AW(XY_CACHE_AW)) completed_xy_cache
  (clk,rstn,triangle_xy,queued_descriptor[191:0],xy_cache_hit0,xy_cache_hit1,cache_insert,pending_xy_key);
 reg [31:0] cache_gather_hits,cache_descriptor_hits,cache_completions,cache_retire_defers;
 reg [31:0] xy_cache_gather_hits,xy_cache_descriptor_hits;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   active_key_valid<=0;active_key_cacheable<=0;completed_pending<=0;
   active_key<=0;pending_key<=0;
   active_xy_key<=0;pending_xy_key<=0;
   cache_gather_hits<=0;cache_descriptor_hits<=0;cache_completions<=0;cache_retire_defers<=0;
   xy_cache_gather_hits<=0;xy_cache_descriptor_hits<=0;
  end else begin
   completed_pending<=parallel_completion && parallel_cacheable && !frame_complete && !coverage_closed;
   active_key_valid<=0;active_key_cacheable<=0;
   if(parallel_completion)begin pending_key<=parallel_key;pending_xy_key<=parallel_xy;end
   if(triangle_valid && triangle_ready && cache_hit0 && !triangle_bad) cache_gather_hits<=cache_gather_hits+1'b1;
   if(descriptor_pop && cache_hit1 && queued_descriptor[274]) cache_descriptor_hits<=cache_descriptor_hits+1'b1;
   if(triangle_valid && triangle_ready && !cache_hit0 && xy_cache_hit0 && !triangle_bad)
    xy_cache_gather_hits<=xy_cache_gather_hits+1'b1;
   if(descriptor_pop && !cache_hit1 && xy_cache_hit1 && queued_descriptor[274])
    xy_cache_descriptor_hits<=xy_cache_descriptor_hits+1'b1;
   if(cache_insert) cache_completions<=cache_completions+1'b1;
   if(descriptor_defer) cache_retire_defers<=cache_retire_defers+1'b1;
  end
 end
 hw2_backend_prefilter #(.CONTEXTS(PARALLEL_CONTEXTS)) backend(clk,rstn,issue_count,raster_returned,returned_count,hits,pixels,free_credit,
  frame_valid,frame_ready,frame_pixel,backend_idle,duplicates,bank_stalls,max_live,max_frame,accepted_full,prefilter_pixels,prefilter_seen);
 wire normal_producers_done=started && matrix_complete && vertex_read_done && transform_idle &&
  ready_prefix=={1'b0,nv} && index_read_done && gather_idle &&
  !setup_valid && descriptor_empty && raster_finish_idle && backend_idle;
 // Universal certificate retires otherwise unneeded index/descriptor work.
 // All transformed vertices are complete, and the original output sinks drain.
 wire certified_producers_done=scene_empty && scene_response_drain[1] && raster_finish_idle && backend_idle &&
  frame_writes==0 && !frame_valid && !wef;
 // The proof concerns arbitrary remaining legal index tuples; cancel only
 // irrelevant front-end work. Already owned responses and output sinks drain.
 wire closure_producers_done=coverage_closed && started && matrix_complete &&
  vertex_read_done && transform_idle && ready_prefix=={1'b0,nv} &&
  !index_responses_pending && !gather_responses_pending &&
  !read0 && !read1 && !read2 && !read3 && raster_finish_idle && backend_idle && !frame_valid && !wef;
 // Full physical viewport coverage makes every remaining input irrelevant.
 wire viewport_producers_done=viewport_complete && started && matrix_complete &&
  !vertex_responses_pending && transform_idle && !index_responses_pending && !gather_responses_pending &&
  !read0 && !read1 && !read2 && !read3 && raster_finish_idle && backend_idle && !frame_valid && !wef;
 wire producers_done=normal_producers_done || certified_producers_done || closure_producers_done || viewport_producers_done;
 hw2_frame_writer writer(clk,rstn,frame_valid,frame_pixel,producers_done,
  frame_ready,addrf,wef,wdataf,finish,frame_writes);
 reg [31:0] vertex_issues,descriptor_stalls,render_elapsed,drain_cycles;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin vertex_issues<=0;descriptor_stalls<=0;render_elapsed<=0;drain_cycles<=0;end
  else begin
   if(transform_issue) vertex_issues<=vertex_issues+1'b1;
   if(setup_valid && !setup_ready) descriptor_stalls<=descriptor_stalls+1'b1;
   if(matrix_complete && !finish) render_elapsed<=render_elapsed+1'b1;
   if(matrix_complete && index_read_done && gather_idle && !setup_valid && descriptor_empty && !finish)
    drain_cycles<=drain_cycles+1'b1;
  end
 end
endmodule
