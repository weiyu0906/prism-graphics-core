`ifndef HW2_BACKEND_PREFILTER_V
`define HW2_BACKEND_PREFILTER_V
`include "hw2_storage.v"
`include "hw2_accept_prefilter_bitmap.v"
module hw2_backend_prefilter #(parameter EARLY_DEDUP=1,CONTEXTS=4)(input clk,input rstn,input [3:0] issue_count,
 input returned,input [3:0] returned_count,input [7:0] hits,
 input [127:0] pixels,output [11:0] free_credit,
 output frame_valid,input frame_ready,output [15:0] frame_pixel,
 output idle,output reg [31:0] duplicates,output reg [31:0] bank_stalls,
 output reg [11:0] max_live,output reg [11:0] max_frame,output [4095:0] accepted_full,input [CONTEXTS*128-1:0] query_pixels,output [CONTEXTS*8-1:0] query_seen);
 wire [127:0] b_read_data;
 wire [111:0] b_read_address;
 wire [7:0] covered_before;
 reg [7:0] b_write_enable,f_write_enable;
 reg [111:0] b_write_address;
 reg [87:0] f_write_address;
 reg [127:0] b_write_data,f_write_data;
 reg [10:0] bw[0:7],br[0:7],fw,fr;
 reg [11:0] bc[0:7],fc,live;
 wire [15:0] head[0:7];wire [7:0] unique_head;
 wire [7:0] accepted_before;
 reg [7:0] enqueue_hits;
 reg [3:0] enqueue_dropcount;
 integer ej,ek;
 reg previous_match;
 generate if(EARLY_DEDUP)begin: admission_seen
  hw2_accept_prefilter_bitmap #(.QUERIES(CONTEXTS*8)) seen(clk,rstn,enqueue_hits,pixels,accepted_before,accepted_full,query_pixels,query_seen);
 end else begin: original_seen
  assign accepted_before=0;assign accepted_full=0;assign query_seen=0;
 end endgenerate
 always @*begin
  enqueue_hits=0;enqueue_dropcount=0;previous_match=0;
  for(ej=0;ej<8;ej=ej+1)begin
   previous_match=0;
   for(ek=0;ek<8;ek=ek+1)
    if(ek<ej && hits[ek] && pixels[ek*16 +:16]==pixels[ej*16 +:16])previous_match=1;
   if(returned && hits[ej])begin
    if(!EARLY_DEDUP || (!accepted_before[ej] && !previous_match))enqueue_hits[ej]=1;
    else enqueue_dropcount=enqueue_dropcount+1'b1;
   end
  end
 end
 hw2_banked_store #(.WIDTH(16),.AW(14),.WP(8),.RP(8)) bank_queue
  (clk,rstn,b_write_enable,b_write_address,b_write_data,b_read_address,b_read_data);
 hw2_banked_store #(.WIDTH(16),.AW(11),.WP(8)) frame_queue
  (clk,rstn,f_write_enable,f_write_address,f_write_data,fr,frame_pixel);
 genvar gb;
 generate for(gb=0;gb<8;gb=gb+1) begin: banks
  assign b_read_address[gb*14 +:14]={gb[2:0],br[gb]};
  assign head[gb]=b_read_data[gb*16 +:16];
  if(EARLY_DEDUP)begin: unique_admission
   assign covered_before[gb]=0;
  end else begin: original_head_lookup
   hw2_bitmap_bank bitmap(clk,rstn,unique_head[gb],head[gb][15:3],covered_before[gb]);
  end
  // The query and update commit in one edge, so a following same-address
  // query sees the updated bit. There is no unforwarded in-flight bitmap read.
  assign unique_head[gb]=(bc[gb]!=0) && !covered_before[gb];
 end endgenerate
 assign frame_valid=(fc!=0);
 assign free_credit=12'd2048-live;
 assign idle=(live==0 && fc==0 && !returned && issue_count==0);
 wire pop=frame_valid && frame_ready;
 reg [3:0] incoming[0:7],rank[0:7];
 reg [2:0] which[0:7];
 integer b,j,hitcount,dropcount,newcount,blocked;
 reg [10:0] write_position;
 always @* begin
  hitcount=0;dropcount=0;newcount=0;blocked=0;
  b_write_enable=0;b_write_address=0;b_write_data=0;
  f_write_enable=0;f_write_address=0;f_write_data=0;write_position=0;
  for(b=0;b<8;b=b+1) begin
   incoming[b]=0;
   if(bc[b]!=0 && !unique_head[b]) dropcount=dropcount+1;
   if(unique_head[b]) begin
    f_write_enable[b]=1'b1;
    f_write_address[b*11 +:11]=fw+newcount;
    f_write_data[b*16 +:16]=head[b];newcount=newcount+1;
   end
   if(bc[b]>1) blocked=blocked+1;
  end
  for(j=0;j<8;j=j+1) begin
   which[j]=(pixels[j*16 +:3]^pixels[j*16+8 +:3]);
   rank[j]=incoming[which[j]];
   if(enqueue_hits[j]) begin
    write_position=bw[which[j]]+{7'b0,rank[j]};
    b_write_enable[j]=1'b1;
    b_write_address[j*14 +:14]={which[j],write_position};
    b_write_data[j*16 +:16]=pixels[j*16 +:16];
    incoming[which[j]]=incoming[which[j]]+1;hitcount=hitcount+1;
   end
  end
 end
 integer k;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   fw<=0;fr<=0;fc<=0;live<=0;duplicates<=0;bank_stalls<=0;max_live<=0;max_frame<=0;
   for(k=0;k<8;k=k+1) begin bw[k]<=0;br[k]<=0;bc[k]<=0;end
  end else begin
   live<=live+issue_count-(returned?returned_count:0)+hitcount-dropcount-pop;
   if(live>max_live) max_live<=live;
   if(fc>max_frame) max_frame<=fc;
   duplicates<=duplicates+dropcount+{28'd0,enqueue_dropcount};bank_stalls<=bank_stalls+blocked;
   for(k=0;k<8;k=k+1) begin
    bw[k]<=bw[k]+incoming[k];
    bc[k]<=bc[k]+incoming[k]-(bc[k]!=0);
    if(bc[k]!=0) begin
     br[k]<=br[k]+1'b1;
    end
   end
   fw<=fw+newcount;fc<=fc+newcount-pop;
   if(pop) fr<=fr+1'b1;
  end
 end
endmodule
`endif
