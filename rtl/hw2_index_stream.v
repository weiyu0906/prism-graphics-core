`ifndef HW2_INDEX_STREAM_V
`define HW2_INDEX_STREAM_V
`include "hw2_storage.v"

// Three component banks preserve the scalar stream while allowing atomic
// intake of one complete triplet. Reads retain the original FIFO visibility.
module hw2_index_queue #(parameter TRIPLET_AW=16, BURST_ENABLE=1,LOOKAHEAD=1)
 (input clk,input rstn,input push,input [31:0] din,
  input [3:0] pop_count,output [31:0] data,data1,data2,
  output valid,output three_valid,output fast_enable,
  output [19:0] tag,output reg [TRIPLET_AW+1:0] count,
 output [LOOKAHEAD*96-1:0] peek_words,output [LOOKAHEAD-1:0] peek_valid);
 localparam integer DEPTH=3*(32'd1<<TRIPLET_AW);
 localparam integer CW=TRIPLET_AW+2;
 localparam [CW-1:0] BURST_THRESHOLD=64;
 reg [1:0] rd_component,wr_component;
 reg [TRIPLET_AW-1:0] rd_row,wr_row;
 reg [19:0] consumed;
 reg fast_mode;
 wire [31:0] b0,b1,b2;
 localparam [TRIPLET_AW-1:0] STEP1=1,STEP2=2,STEP3=3,STEP4=4;
 wire [TRIPLET_AW-1:0] rows_popped=(pop_count==4'd12)?STEP4:
  ((pop_count==4'd9)?STEP3:((pop_count==4'd6)?STEP2:STEP1));
 wire [CW:0] count_after_pop={1'b0,count}-{{(CW-3){1'b0}},pop_count};
 wire [CW:0] next_count=count_after_pop+{{CW{1'b0}},push};
 wire [1:0] next_component=(pop_count>=4'd3)?2'd0:
   ((pop_count==2'd1)?((rd_component==2'd2)?2'd0:rd_component+2'd1):rd_component);
 assign valid=(count!=0);
 assign three_valid=(count>=3 && rd_component==0);
 assign fast_enable=BURST_ENABLE && (fast_mode || count>=BURST_THRESHOLD);
 assign tag=consumed;
 assign data=(rd_component==0)?b0:((rd_component==1)?b1:b2);
 assign data1=b1;
 assign data2=b2;
 genvar lane,bank,comp;
 generate
  for(lane=0;lane<LOOKAHEAD;lane=lane+1)begin: validity
   localparam [CW-1:0] REQUIRED=3*(lane+1);
   assign peek_valid[lane]=(rd_component==0 && count>=REQUIRED);
  end
  if(LOOKAHEAD==1)begin: single
 hw2_banked_store #(.WIDTH(32),.AW(TRIPLET_AW)) bank0
  (clk,rstn,push && wr_component==0,wr_row,din,rd_row,b0);
 hw2_banked_store #(.WIDTH(32),.AW(TRIPLET_AW)) bank1
  (clk,rstn,push && wr_component==1,wr_row,din,rd_row,b1);
 hw2_banked_store #(.WIDTH(32),.AW(TRIPLET_AW)) bank2
  (clk,rstn,push && wr_component==2,wr_row,din,rd_row,b2);
   assign peek_words={b2,b1,b0};
  end else begin: striped
   localparam integer LG=(LOOKAHEAD==2)?1:2;
   localparam integer LOCAL_AW=TRIPLET_AW-LG;
   wire [31:0] bank_data[0:3*LOOKAHEAD-1];
   wire [95:0] row_data[0:LOOKAHEAD-1];
   for(bank=0;bank<LOOKAHEAD;bank=bank+1)begin: banks
    localparam [LG-1:0] BANK_ID=bank;
    wire [LOCAL_AW-1:0] local_read=rd_row[TRIPLET_AW-1:LG]+(rd_row[LG-1:0]>BANK_ID);
    for(comp=0;comp<3;comp=comp+1)begin: components
     localparam [1:0] BANK_COMPONENT_ID=comp;
     hw2_banked_store #(.WIDTH(32),.AW(LOCAL_AW)) payload
      (clk,rstn,push && wr_component==BANK_COMPONENT_ID && wr_row[LG-1:0]==BANK_ID,
       wr_row[TRIPLET_AW-1:LG],din,local_read,bank_data[comp*LOOKAHEAD+bank]);
    end
   end
   for(lane=0;lane<LOOKAHEAD;lane=lane+1)begin: rows
    localparam [LG-1:0] OFFSET=lane;
    wire [LG-1:0] selector=rd_row[LG-1:0]+OFFSET;
    assign row_data[lane]={bank_data[2*LOOKAHEAD+selector],bank_data[LOOKAHEAD+selector],bank_data[selector]};
    assign peek_words[lane*96+:96]=row_data[lane];
   end
   assign {b2,b1,b0}=row_data[0];
  end
 endgenerate
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   rd_component<=0;wr_component<=0;rd_row<=0;wr_row<=0;
   consumed<=0;count<=0;fast_mode<=0;
  end else begin
   count<=next_count[CW-1:0];
   fast_mode<=fast_enable && !(count_after_pop<3 && next_component==0);
   if(push) begin
    if(wr_component==2) begin wr_component<=0;wr_row<=wr_row+1'b1;end
    else wr_component<=wr_component+2'd1;
   end
   rd_component<=next_component;
   if(pop_count!=0) begin
    consumed<=consumed+{16'b0,pop_count};
    if(pop_count>=3) rd_row<=rd_row+rows_popped;
    else if(rd_component==2) rd_row<=rd_row+1'b1;
   end
  end
 end
endmodule

// Same registered address, SRAM sample and two response-valid stages as SG02.
module hw2_index_stream #(parameter TRIPLET_AW=16,BURST_ENABLE=1,LOOKAHEAD=1)
 (input clk,input rstn,input enable,input [19:0] total,
  output reg [19:0] addr,input [31:0] rdata,
  input ready,output valid,output [19:0] tag,
  output [31:0] data,output done,output reg [19:0] issued,
  input [3:0] consume_count,output three_valid,
  output [31:0] data1,data2,output fast_enable,
 output [LOOKAHEAD*96-1:0] peek_words,output [LOOKAHEAD-1:0] peek_valid,
 output response_pending);
 localparam integer CW=TRIPLET_AW+2;
 localparam integer CAPACITY_WORDS=3*(32'd1<<TRIPLET_AW);
 // The supported AW range fits exactly; make the parameter width explicit.
 localparam [CW:0] CAPACITY=CAPACITY_WORDS[CW:0];
 reg v0,v1;
 reg [19:0] t0,t1;
 wire [CW-1:0] count;
 wire [CW:0] reserved={1'b0,count}+{{CW{1'b0}},v0}+{{CW{1'b0}},v1};
 wire issue=enable && issued<total && reserved<CAPACITY;
 wire [3:0] pop_count=(ready && valid)?consume_count:4'd0;
 hw2_index_queue #(.TRIPLET_AW(TRIPLET_AW),.BURST_ENABLE(BURST_ENABLE),.LOOKAHEAD(LOOKAHEAD)) q
  (clk,rstn,v1,rdata,pop_count,data,data1,data2,valid,three_valid,fast_enable,tag,count,peek_words,peek_valid);
 assign done=(issued==total) && !v0 && !v1 && !valid;
 assign response_pending=v0 || v1;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin addr<=0;issued<=0;v0<=0;v1<=0;t0<=0;t1<=0;end
  else begin
   v0<=issue;v1<=v0;t1<=t0;
   if(issue) begin addr<=issued;t0<=issued;issued<=issued+1'b1;end
  end
 end
endmodule
`endif
