`ifndef HW2_GATHER4_V
`define HW2_GATHER4_V
module hw2_gather4 #(parameter EARLY_ENABLE=0,COALESCE_ENABLE=0,READ_PORTS=4,CONTEXT_AW=5) (input clk,input rstn,input [15:0] nv,
 input [16:0] prefix,input index_valid,input [31:0] index_data,
 output index_ready,output r0,output [15:0] a0,input [63:0] d0,
 output r1,output [15:0] a1,input [63:0] d1,
 output tri_valid,input tri_ready,output [191:0] tri_xy,
 output tri_bad,output [15:0] tri_id,output idle,
 output reg [31:0] xy_stall,output reg [31:0] context_stall,
 output [47:0] tri_key,
 input index_three_valid,input [31:0] index_data1,index_data2,
 input index_fast_enable,output [1:0] index_consume_count,
 input [2:0] early_retire_count,output triplet_boundary,output reg deferred_key_match,
 output reg deferred_key_prefix_match,
 output r2,output [15:0] a2,input [63:0] d2,
 output r3,output [15:0] a3,input [63:0] d3,
 output response_pending);
 localparam integer CONTEXTS=(1<<CONTEXT_AW);
 reg [CONTEXTS-1:0] used;
 reg [2:0] received[0:CONTEXTS-1],requested[0:CONTEXTS-1],returned[0:CONTEXTS-1];
 reg bad[0:CONTEXTS-1];reg [15:0] ids[0:CONTEXTS-1];
 reg [15:0] vertices0[0:CONTEXTS-1],vertices1[0:CONTEXTS-1],vertices2[0:CONTEXTS-1];
 reg [31:0] coordinates0_lo[0:CONTEXTS-1],coordinates0_hi[0:CONTEXTS-1];
 reg [31:0] coordinates1_lo[0:CONTEXTS-1],coordinates1_hi[0:CONTEXTS-1];
 reg [31:0] coordinates2_lo[0:CONTEXTS-1],coordinates2_hi[0:CONTEXTS-1];
 reg [CONTEXT_AW-1:0] tail,assembly;
 reg [CONTEXT_AW-1:0] allocate_slot;
 reg allocate_available;
 integer allocate_scan;
 reg [1:0] coord_component,next_coord_component;reg [15:0] next_id;
 integer i,c,s0,s1,s2,s3,outsel;
 reg [CONTEXT_AW-1:0] sel;
 reg [1:0] corner0,corner1,corner2,corner3;reg [CONTEXT_AW-1:0] slot0,slot1,slot2,slot3;
 reg pending0,pending1,pending2,pending3;reg [CONTEXT_AW-1:0] pt0,pt1,pt2,pt3;reg [1:0] pc0,pc1,pc2,pc3;
 assign triplet_boundary=(coord_component==0);
 wire accept=index_valid && index_ready;
 // Preserve normal-admission priority with a single sequential ID assignment.
 wire [15:0] id_step=(accept && coord_component==0)?16'd1:((EARLY_ENABLE && early_retire_count!=0)?{13'b0,early_retire_count}:16'd0);
 wire accept_three=accept && coord_component==0 && index_three_valid && index_fast_enable;
 assign index_consume_count=accept?(accept_three?2'd3:2'd1):2'd0;
 wire index_bad=(index_data[31:16]!=0 || index_data[15:0]>=nv);
 wire index_bad1=(index_data1[31:16]!=0 || index_data1[15:0]>=nv);
 wire index_bad2=(index_data2[31:16]!=0 || index_data2[15:0]>=nv);
 // A future-vertex parent cannot hand off at this edge. Repeated legal
 // ordered keys may share that irrevocable owner, without creating a
 // completed-cache entry or changing any numerical operation.
 // Do not depend on masked index_valid: core uses this query to bypass it.
 integer match_scan;
 localparam [16:0] DEFERRED_DISTANCE=17'd32;
 wire [16:0] deferred_threshold=prefix+DEFERRED_DISTANCE;
 always @* begin
  deferred_key_match=1'b0;
  deferred_key_prefix_match=1'b0;
  for(match_scan=0;match_scan<CONTEXTS;match_scan=match_scan+1) begin
   if(COALESCE_ENABLE && coord_component==0 && !index_bad &&
      used[match_scan] && received[match_scan]==3'b111 && !bad[match_scan] &&
      vertices0[match_scan]==index_data[15:0] &&
      ({1'b0,vertices0[match_scan]}>=deferred_threshold ||
       {1'b0,vertices1[match_scan]}>=deferred_threshold ||
       {1'b0,vertices2[match_scan]}>=deferred_threshold)) begin
    deferred_key_prefix_match=1'b1;
    if(!index_bad1 && !index_bad2 &&
       vertices1[match_scan]==index_data1[15:0] &&
       vertices2[match_scan]==index_data2[15:0]) deferred_key_match=1'b1;
   end
  end
 end
 assign index_ready=(coord_component!=0 || allocate_available);
 // Preserve the existing preference; out-of-order completion may free
 // other slots. Retiring occupied slots are reusable at the next edge.
 always @* begin
  allocate_slot=tail;
  allocate_available=!used[tail];
  for(allocate_scan=0;allocate_scan<CONTEXTS;allocate_scan=allocate_scan+1) begin
   if(!allocate_available && !used[allocate_scan]) begin
    // The bounded loop value fits exactly, as with the existing sel=i.
    allocate_slot=allocate_scan;
    allocate_available=1'b1;
   end
  end
 end
 assign r0=(s0>=0);assign r1=(s1>=0);
 assign r2=(s2>=0);assign r3=(s3>=0);
 assign a0=(corner0==0)?vertices0[slot0]:((corner0==1)?vertices1[slot0]:vertices2[slot0]);
 assign a1=(corner1==0)?vertices0[slot1]:((corner1==1)?vertices1[slot1]:vertices2[slot1]);
 assign a2=(corner2==0)?vertices0[slot2]:((corner2==1)?vertices1[slot2]:vertices2[slot2]);
 assign a3=(corner3==0)?vertices0[slot3]:((corner3==1)?vertices1[slot3]:vertices2[slot3]);
 assign tri_valid=(outsel>=0);
 wire [191:0] forward_payload;
 genvar payload_corner;
 generate for(payload_corner=0;payload_corner<3;payload_corner=payload_corner+1)begin: payload_forwarding
  localparam [1:0] CORNER=payload_corner;
  wire [63:0] stored=(payload_corner==0)?{coordinates0_hi[sel],coordinates0_lo[sel]}:
   ((payload_corner==1)?{coordinates1_hi[sel],coordinates1_lo[sel]}:{coordinates2_hi[sel],coordinates2_lo[sel]});
  assign forward_payload[payload_corner*64+:64]=
   (pending0 && pt0==sel && pc0==CORNER)?d0:
   (pending1 && pt1==sel && pc1==CORNER)?d1:
   (pending2 && pt2==sel && pc2==CORNER)?d2:
   (pending3 && pt3==sel && pc3==CORNER)?d3:
   stored;
 end endgenerate
 assign tri_xy=forward_payload;
 assign tri_key={vertices2[sel],vertices1[sel],vertices0[sel]};
 assign tri_bad=bad[sel];assign tri_id=ids[sel];
 assign idle=(used==0 && coord_component==0 && !pending0 && !pending1 && !pending2 && !pending3);
 assign response_pending=pending0 || pending1 || pending2 || pending3;
 wire [2:0] forward_ready[0:CONTEXTS-1];
 genvar forward_owner,forward_corner;
 generate for(forward_owner=0;forward_owner<CONTEXTS;forward_owner=forward_owner+1)begin: response_ready
  localparam [CONTEXT_AW-1:0] OWNER=forward_owner;
  for(forward_corner=0;forward_corner<3;forward_corner=forward_corner+1)begin: corner_ready
   localparam [1:0] CORNER=forward_corner;
   assign forward_ready[forward_owner][forward_corner]=returned[forward_owner][forward_corner] ||
    (pending0 && pt0==OWNER && pc0==CORNER) || (pending1 && pt1==OWNER && pc1==CORNER) ||
    (pending2 && pt2==OWNER && pc2==CORNER) || (pending3 && pt3==OWNER && pc3==CORNER);
  end
 end endgenerate
 always @* begin
  s0=-1;s1=-1;s2=-1;s3=-1;slot0=0;slot1=0;slot2=0;slot3=0;corner0=0;corner1=0;corner2=0;corner3=0;
  outsel=-1;sel=0;
  for(i=0;i<CONTEXTS;i=i+1) begin
   if(used[i] && received[i]==3'b111 && (bad[i] || forward_ready[i]==3'b111) && outsel<0)
    begin outsel=i;sel=i;end
   for(c=0;c<3;c=c+1) begin
    if(used[i] && !bad[i] && received[i][c] && !requested[i][c] &&
       {1'b0,((c==0)?vertices0[i]:((c==1)?vertices1[i]:vertices2[i]))}<prefix) begin
     if(s0<0) begin s0=i*3+c;slot0=i;corner0=c;end
     else if(s1<0) begin s1=i*3+c;slot1=i;corner1=c;end
     else if(READ_PORTS>=3 && s2<0) begin s2=i*3+c;slot2=i;corner2=c;end
     else if(READ_PORTS>=4 && s3<0) begin s3=i*3+c;slot3=i;corner3=c;end
    end
   end
  end
 end
 always @* begin
  next_coord_component=coord_component;
  if(accept_three) next_coord_component=0;
  else if(accept) begin
   case(coord_component)
    0: next_coord_component=1;
    1: next_coord_component=2;
    default: next_coord_component=0;
   endcase
  end
 end
 integer j;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   used<=0;tail<=0;assembly<=0;coord_component<=0;next_id<=0;
   pending0<=0;pending1<=0;pending2<=0;pending3<=0;pt0<=0;pt1<=0;pt2<=0;pt3<=0;pc0<=0;pc1<=0;pc2<=0;pc3<=0;
   xy_stall<=0;context_stall<=0;
   for(j=0;j<CONTEXTS;j=j+1) begin
    received[j]<=0;requested[j]<=0;returned[j]<=0;bad[j]<=0;ids[j]<=0;
    coordinates0_lo[j]<=0;coordinates0_hi[j]<=0;
    coordinates1_lo[j]<=0;coordinates1_hi[j]<=0;
    coordinates2_lo[j]<=0;coordinates2_hi[j]<=0;
    vertices0[j]<=0;vertices1[j]<=0;vertices2[j]<=0;
   end
  end else begin
   coord_component<=next_coord_component;
   next_id<=next_id+id_step;
   pending0<=r0;pending1<=r1;pending2<=r2;pending3<=r3;
   if(r0) begin requested[slot0][corner0]<=1;pt0<=slot0;pc0<=corner0;end
   if(r1) begin requested[slot1][corner1]<=1;pt1<=slot1;pc1<=corner1;end
   if(r2) begin requested[slot2][corner2]<=1;pt2<=slot2;pc2<=corner2;end
   if(r3) begin requested[slot3][corner3]<=1;pt3<=slot3;pc3<=corner3;end
   if(pending0) begin
    case(pc0)
     0:begin coordinates0_lo[pt0]<=d0[31:0];coordinates0_hi[pt0]<=d0[63:32];end
     1:begin coordinates1_lo[pt0]<=d0[31:0];coordinates1_hi[pt0]<=d0[63:32];end
     2:begin coordinates2_lo[pt0]<=d0[31:0];coordinates2_hi[pt0]<=d0[63:32];end
     default: begin end
    endcase
    returned[pt0][pc0]<=1;
   end
   if(pending1) begin
    case(pc1)
     0:begin coordinates0_lo[pt1]<=d1[31:0];coordinates0_hi[pt1]<=d1[63:32];end
     1:begin coordinates1_lo[pt1]<=d1[31:0];coordinates1_hi[pt1]<=d1[63:32];end
     2:begin coordinates2_lo[pt1]<=d1[31:0];coordinates2_hi[pt1]<=d1[63:32];end
     default: begin end
    endcase
    returned[pt1][pc1]<=1;
   end
   if(pending2) begin
    case(pc2)
     0:begin coordinates0_lo[pt2]<=d2[31:0];coordinates0_hi[pt2]<=d2[63:32];end
     1:begin coordinates1_lo[pt2]<=d2[31:0];coordinates1_hi[pt2]<=d2[63:32];end
     2:begin coordinates2_lo[pt2]<=d2[31:0];coordinates2_hi[pt2]<=d2[63:32];end
     default: begin end
    endcase
    returned[pt2][pc2]<=1;
   end
   if(pending3) begin
    case(pc3)
     0:begin coordinates0_lo[pt3]<=d3[31:0];coordinates0_hi[pt3]<=d3[63:32];end
     1:begin coordinates1_lo[pt3]<=d3[31:0];coordinates1_hi[pt3]<=d3[63:32];end
     2:begin coordinates2_lo[pt3]<=d3[31:0];coordinates2_hi[pt3]<=d3[63:32];end
     default: begin end
    endcase
    returned[pt3][pc3]<=1;
   end
   if(tri_valid && tri_ready) used[sel]<=0;
   if(index_valid && !index_ready) context_stall<=context_stall+1'b1;
   if(used!=0 && !r0 && !tri_valid) xy_stall<=xy_stall+1'b1;
   if(accept) begin
    if(coord_component==0) begin
     used[allocate_slot]<=1;assembly<=allocate_slot;ids[allocate_slot]<=next_id;
     received[allocate_slot]<=accept_three?3'b111:3'b001;
     requested[allocate_slot]<=0;returned[allocate_slot]<=0;
     bad[allocate_slot]<=index_bad || (accept_three && (index_bad1 || index_bad2));
     vertices0[allocate_slot]<=index_data[15:0];
     tail<=allocate_slot+1'b1;
     if(accept_three) begin
      vertices1[allocate_slot]<=index_data1[15:0];
      vertices2[allocate_slot]<=index_data2[15:0];
     end
    end else begin
     received[assembly][coord_component]<=1;
     case(coord_component)
      0:vertices0[assembly]<=index_data[15:0];
      1:vertices1[assembly]<=index_data[15:0];
      2:vertices2[assembly]<=index_data[15:0];
      default:begin end
     endcase
     if(index_bad) bad[assembly]<=1;
    end
   end
  end
 end
endmodule
`endif
