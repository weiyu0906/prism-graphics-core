`ifndef HW2_INDEX_READY_STREAM_V
`define HW2_INDEX_READY_STREAM_V
`include "hw2_index_stream.v"
`include "hw2_banked_store.v"
// Preserve the old reader unless an input-derived vertex-bound policy applies.
module hw2_index_ready_stream #(parameter TRIPLET_AW=16,BURST_ENABLE=1,LOOKAHEAD=1)(
 input clk,rstn,enable,input [19:0] total,output [19:0] addr,input [31:0] rdata,
 input ready,output valid,output [19:0] tag,output [31:0] data,output done,output [19:0] issued,
 input [3:0] consume_count,output three_valid,output [31:0] data1,data2,output fast_enable,
 output [LOOKAHEAD*96-1:0] peek_words,output [LOOKAHEAD-1:0] peek_valid,output response_pending,
 input schedule_enable,input [16:0] vertex_prefix,input [15:0] nvertex);
 wire choose=schedule_enable && TRIPLET_AW==16;
 wire [19:0] old_addr,old_tag,old_issued,new_addr,new_tag,new_issued;
 wire [31:0] old_data,old_data1,old_data2,new_data,new_data1,new_data2;
 wire old_valid,old_done,old_three,old_fast,old_pending,new_valid,new_done,new_three,new_fast,new_pending;
 wire [LOOKAHEAD*96-1:0] old_peek,new_peek;
 wire [LOOKAHEAD-1:0] old_pv,new_pv;
 hw2_index_stream #(.TRIPLET_AW(TRIPLET_AW),.BURST_ENABLE(BURST_ENABLE),.LOOKAHEAD(LOOKAHEAD)) original
  (clk,rstn,enable && !choose,total,old_addr,rdata,ready && !choose,old_valid,old_tag,old_data,old_done,old_issued,
   consume_count,old_three,old_data1,old_data2,old_fast,old_peek,old_pv,old_pending);
 hw2_index_bucket_stream #(.BURST_ENABLE(BURST_ENABLE),.LOOKAHEAD(LOOKAHEAD)) bucketed
  (clk,rstn,enable && choose,total,new_addr,rdata,ready && choose,new_valid,new_tag,new_data,new_done,new_issued,
   consume_count,new_three,new_data1,new_data2,new_fast,new_peek,new_pv,new_pending,vertex_prefix,nvertex);
 assign addr=choose?new_addr:old_addr;assign tag=choose?new_tag:old_tag;
 assign issued=choose?new_issued:old_issued;assign data=choose?new_data:old_data;
 assign data1=choose?new_data1:old_data1;assign data2=choose?new_data2:old_data2;
 assign valid=choose?new_valid:old_valid;assign done=choose?new_done:old_done;
 assign three_valid=choose?new_three:old_three;assign fast_enable=choose?new_fast:old_fast;
 assign peek_words=choose?new_peek:old_peek;assign peek_valid=choose?new_pv:old_pv;
 assign response_pending=choose?new_pending:old_pending;
endmodule
module hw2_index_bucket_stream #(parameter BURST_ENABLE=1,LOOKAHEAD=1)(
 input clk,rstn,enable,input [19:0] total,output reg [19:0] addr,input [31:0] rdata,
 input ready,output valid,output reg [19:0] tag,output [31:0] data,output done,output reg [19:0] issued,
 input [3:0] consume_count,output three_valid,output [31:0] data1,data2,output fast_enable,
 output [LOOKAHEAD*96-1:0] peek_words,output [LOOKAHEAD-1:0] peek_valid,output response_pending,
 input [16:0] vertex_prefix,input [15:0] nvertex);
 reg v0,v1;reg [1:0] capture_component,read_component;
 reg [31:0] first_word,second_word;reg [15:0] allocation;
 reg [15:0] heads[0:63],tails[0:63];reg [16:0] counts[0:63];
 reg [16:0] buffered_triplets;reg [5:0] locked_bucket,selected;
  reg available;integer scan;
 wire issue=enable && issued<total;
 wire push=v1 && capture_component==2'd2;
 wire words_legal=(first_word[31:16]==0 && first_word[15:0]<nvertex &&
  second_word[31:16]==0 && second_word[15:0]<nvertex && rdata[31:16]==0 && rdata[15:0]<nvertex);
 wire [15:0] ab_max=(first_word[15:0]>second_word[15:0])?first_word[15:0]:second_word[15:0];
 wire [15:0] abc_max=(ab_max>rdata[15:0])?ab_max:rdata[15:0];
 wire [5:0] push_bucket=words_legal?abc_max[15:10]:6'd0;
 wire [63:0] bucket_ready;
 genvar b;
 generate for(b=0;b<64;b=b+1)begin: readiness
  localparam [16:0] UPPER=(b+1)*1024;
  assign bucket_ready[b]=(vertex_prefix>=UPPER || vertex_prefix=={1'b0,nvertex});
 end endgenerate
 always @*begin
  selected=locked_bucket;available=0;
  if(read_component!=0)available=(counts[locked_bucket]!=0);
  else begin
   selected=0;
    for(scan=0;scan<64;scan=scan+1)begin
    if(!available && counts[scan]!=0 && bucket_ready[scan])begin
     selected=scan;available=1;
    end
   end
  end
 end
 wire [15:0] head=heads[selected];wire [95:0] words;
 wire [15:0] next_node;
 wire pop=ready && valid && consume_count!=0;
 wire retire=pop && (consume_count>=4'd3 || read_component==2'd2);
 hw2_banked_store #(.WIDTH(96),.AW(16)) payload
  (clk,rstn,push,allocation,{rdata,second_word,first_word},head,words);
 hw2_banked_store #(.WIDTH(16),.AW(16)) links
  (clk,rstn,push && counts[push_bucket]!=0,tails[push_bucket],allocation,head,next_node);
 assign valid=available;assign three_valid=available && read_component==0;
 assign fast_enable=BURST_ENABLE!=0;
 assign data=(read_component==0)?words[31:0]:((read_component==1)?words[63:32]:words[95:64]);
 assign data1=words[63:32];assign data2=words[95:64];
 genvar l;
 generate for(l=0;l<LOOKAHEAD;l=l+1)begin: early
  if(l==0)begin
   assign peek_words[l*96+:96]=words;
   assign peek_valid[l]=three_valid;
  end else begin
   assign peek_words[l*96+:96]=96'd0;
   assign peek_valid[l]=1'b0;
  end
 end endgenerate
 assign done=(issued==total) && !v0 && !v1 && buffered_triplets==0 && capture_component==0;
 assign response_pending=v0 || v1;
 integer k;
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   addr<=0;issued<=0;v0<=0;v1<=0;tag<=0;
   capture_component<=0;read_component<=0;first_word<=0;second_word<=0;allocation<=0;
   buffered_triplets<=0;locked_bucket<=0;
   for(k=0;k<64;k=k+1)begin heads[k]<=0;tails[k]<=0;counts[k]<=0;end
  end else begin
   v0<=issue;v1<=v0;
   if(issue)begin addr<=issued;issued<=issued+20'd1;end
   if(v1)begin
    if(capture_component==0)first_word<=rdata;
    if(capture_component==1)second_word<=rdata;
    if(capture_component==2)begin capture_component<=0;allocation<=allocation+16'd1;end
    else capture_component<=capture_component+2'd1;
   end
   case({push,retire})
    2'b10:buffered_triplets<=buffered_triplets+17'd1;
    2'b01:buffered_triplets<=buffered_triplets-17'd1;
    default:begin end
   endcase
   if(pop)begin
    tag<=tag+{16'd0,consume_count};
    if(retire)read_component<=0;
    else begin read_component<=read_component+2'd1;locked_bucket<=selected;end
   end
   for(k=0;k<64;k=k+1)begin
    case({push && push_bucket==k[5:0],retire && selected==k[5:0]})
     2'b10:begin
      counts[k]<=counts[k]+17'd1;tails[k]<=allocation;
      if(counts[k]==0)heads[k]<=allocation;
     end
     2'b01:begin counts[k]<=counts[k]-17'd1;heads[k]<=next_node;end
     2'b11:begin
      tails[k]<=allocation;
      heads[k]<=(counts[k]==17'd1)?allocation:next_node;
     end
     default:begin end
    endcase
   end
  end
 end
endmodule
`endif
