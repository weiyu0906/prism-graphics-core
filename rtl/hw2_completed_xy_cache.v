`ifndef HW2_COMPLETED_XY_CACHE_V
`define HW2_COMPLETED_XY_CACHE_V
// 完整ordered transformed XY；只由core的安全完成edge插入。
module hw2_completed_xy_cache #(parameter ENTRIES=32, AW=5)(
 input clk,input rstn,input [191:0] query0,query1,
 output reg hit0,hit1,input insert,input [191:0] completed_key);
 reg [ENTRIES-1:0] valid;
 reg [7:0] key0[0:ENTRIES-1];
 reg [7:0] key1[0:ENTRIES-1];
 reg [7:0] key2[0:ENTRIES-1];
 reg [7:0] key3[0:ENTRIES-1];
 reg [7:0] key4[0:ENTRIES-1];
 reg [7:0] key5[0:ENTRIES-1];
 reg [7:0] key6[0:ENTRIES-1];
 reg [7:0] key7[0:ENTRIES-1];
 reg [7:0] key8[0:ENTRIES-1];
 reg [7:0] key9[0:ENTRIES-1];
 reg [7:0] key10[0:ENTRIES-1];
 reg [7:0] key11[0:ENTRIES-1];
 reg [7:0] key12[0:ENTRIES-1];
 reg [7:0] key13[0:ENTRIES-1];
 reg [7:0] key14[0:ENTRIES-1];
 reg [7:0] key15[0:ENTRIES-1];
 reg [7:0] key16[0:ENTRIES-1];
 reg [7:0] key17[0:ENTRIES-1];
 reg [7:0] key18[0:ENTRIES-1];
 reg [7:0] key19[0:ENTRIES-1];
 reg [7:0] key20[0:ENTRIES-1];
 reg [7:0] key21[0:ENTRIES-1];
 reg [7:0] key22[0:ENTRIES-1];
 reg [7:0] key23[0:ENTRIES-1];
 reg [AW-1:0] replace_slot;
 reg already_completed;
 integer i,j;
 always @* begin
  hit0=0;hit1=0;already_completed=0;
  for(i=0;i<ENTRIES;i=i+1) begin
   if(valid[i]) begin
    if({key23[i],key22[i],key21[i],key20[i],key19[i],key18[i],key17[i],key16[i],key15[i],key14[i],key13[i],key12[i],key11[i],key10[i],key9[i],key8[i],key7[i],key6[i],key5[i],key4[i],key3[i],key2[i],key1[i],key0[i]}==query0) hit0=1;
    if({key23[i],key22[i],key21[i],key20[i],key19[i],key18[i],key17[i],key16[i],key15[i],key14[i],key13[i],key12[i],key11[i],key10[i],key9[i],key8[i],key7[i],key6[i],key5[i],key4[i],key3[i],key2[i],key1[i],key0[i]}==query1) hit1=1;
    if({key23[i],key22[i],key21[i],key20[i],key19[i],key18[i],key17[i],key16[i],key15[i],key14[i],key13[i],key12[i],key11[i],key10[i],key9[i],key8[i],key7[i],key6[i],key5[i],key4[i],key3[i],key2[i],key1[i],key0[i]}==completed_key) already_completed=1;
   end
  end
 end
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   valid<=0;replace_slot<=0;
   for(j=0;j<ENTRIES;j=j+1) begin
    key0[j]<=0;
    key1[j]<=0;
    key2[j]<=0;
    key3[j]<=0;
    key4[j]<=0;
    key5[j]<=0;
    key6[j]<=0;
    key7[j]<=0;
    key8[j]<=0;
    key9[j]<=0;
    key10[j]<=0;
    key11[j]<=0;
    key12[j]<=0;
    key13[j]<=0;
    key14[j]<=0;
    key15[j]<=0;
    key16[j]<=0;
    key17[j]<=0;
    key18[j]<=0;
    key19[j]<=0;
    key20[j]<=0;
    key21[j]<=0;
    key22[j]<=0;
    key23[j]<=0;
   end
  end else if(insert && !already_completed) begin
   valid[replace_slot]<=1;
   key0[replace_slot]<=completed_key[7:0];
   key1[replace_slot]<=completed_key[15:8];
   key2[replace_slot]<=completed_key[23:16];
   key3[replace_slot]<=completed_key[31:24];
   key4[replace_slot]<=completed_key[39:32];
   key5[replace_slot]<=completed_key[47:40];
   key6[replace_slot]<=completed_key[55:48];
   key7[replace_slot]<=completed_key[63:56];
   key8[replace_slot]<=completed_key[71:64];
   key9[replace_slot]<=completed_key[79:72];
   key10[replace_slot]<=completed_key[87:80];
   key11[replace_slot]<=completed_key[95:88];
   key12[replace_slot]<=completed_key[103:96];
   key13[replace_slot]<=completed_key[111:104];
   key14[replace_slot]<=completed_key[119:112];
   key15[replace_slot]<=completed_key[127:120];
   key16[replace_slot]<=completed_key[135:128];
   key17[replace_slot]<=completed_key[143:136];
   key18[replace_slot]<=completed_key[151:144];
   key19[replace_slot]<=completed_key[159:152];
   key20[replace_slot]<=completed_key[167:160];
   key21[replace_slot]<=completed_key[175:168];
   key22[replace_slot]<=completed_key[183:176];
   key23[replace_slot]<=completed_key[191:184];
   replace_slot<=replace_slot+1'b1;
  end
 end
endmodule
`endif
