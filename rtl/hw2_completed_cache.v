`ifndef HW2_COMPLETED_CACHE_V
`define HW2_COMPLETED_CACHE_V
// Full ordered index identity; insertion is driven only by retired coverage.
module hw2_completed_cache #(parameter ENTRIES=128, AW=7, EARLY_ENABLE=0, EARLY_WAYS=1)(
 input clk,input rstn,input [47:0] query0,query1,
 output reg hit0,hit1,input insert,input [47:0] completed_key,
 input [EARLY_WAYS*48-1:0] early_query,output reg [EARLY_WAYS-1:0] early_hit);
 reg [ENTRIES-1:0] valid;
 reg [15:0] key0[0:ENTRIES-1],key1[0:ENTRIES-1],key2[0:ENTRIES-1];
 reg [AW-1:0] replace_slot;
 reg already_completed;
 integer i,j,p;
 always @* begin
  hit0=0;hit1=0;early_hit=0;already_completed=0;
  for(i=0;i<ENTRIES;i=i+1) begin
   if(valid[i]) begin
    for(p=0;p<EARLY_WAYS;p=p+1)
     if(EARLY_ENABLE && {key2[i],key1[i],key0[i]}==early_query[p*48+:48]) early_hit[p]=1;
    if({key2[i],key1[i],key0[i]}==query0) hit0=1;
    if({key2[i],key1[i],key0[i]}==query1) hit1=1;
    if({key2[i],key1[i],key0[i]}==completed_key) already_completed=1;
   end
  end
 end
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   valid<=0;replace_slot<=0;
   for(j=0;j<ENTRIES;j=j+1) begin key0[j]<=0;key1[j]<=0;key2[j]<=0;end
  end else if(insert && !already_completed) begin
   valid[replace_slot]<=1;
   key0[replace_slot]<=completed_key[15:0];
   key1[replace_slot]<=completed_key[31:16];
   key2[replace_slot]<=completed_key[47:32];
   replace_slot<=replace_slot+1'b1;
  end
 end
endmodule
`endif
