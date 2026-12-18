`ifndef HW2_CERTIFIED_ROW_ROOTS_V
`define HW2_CERTIFIED_ROW_ROOTS_V
// Static-coefficient, globally elastic row-bound pipeline. The owner must keep
// slopes/errors/width stable until empty. No FP32 operation is reassociated.
module hw2_certified_row_roots(
 input clk,rstn,clear,enable,in_valid,
 input [383:0] row_origin,slopes,errors,input [8:0] width,input [8:0] in_y,
 output out_valid,empty,output [8:0] out_y,
 output reg [8:0] outer_lo,outer_hi,inner_lo,inner_hi);
 reg [8:0] valids;
 reg [8:0] ys[0:8];
 wire [8:0] result_lo[0:5],result_hi[0:5];
 wire signed [127:0] slope[0:2],error[0:2],origin[0:2];
 wire signed [127:0] threshold[0:5];
 genvar e,r,s;
 generate for(e=0;e<3;e=e+1)begin: unpack
  assign slope[e]=$signed(slopes[e*128+:128]);
  assign error[e]=$signed(errors[e*128+:128]);
  assign origin[e]=$signed(row_origin[e*128+:128]);
  assign threshold[e]=-$signed(error[e]);
  assign threshold[e+3]=$signed(error[e])+128'sd1;
 end endgenerate
 function automatic [135:0] take_bit;
  input signed [127:0] value,slope_value,target;
  input [7:0] x;input [8:0] row_width;input [2:0] shift;
  reg [8:0] candidate;
  reg signed [127:0] candidate_value;
  reg accepted_bit;
  begin
   candidate={1'b0,x}+(9'd1<<shift);
   candidate_value=value+(slope_value<<<shift);
   accepted_bit=(candidate<row_width) &&
    ((slope_value>0)?(candidate_value<target):(candidate_value>=target));
   take_bit=accepted_bit?{candidate_value,candidate[7:0]}:{value,x};
  end
 endfunction
 generate for(r=0;r<6;r=r+1)begin: roots
  localparam integer EDGE=r%3;
  // Each physical root bank is below the course mthresh limit.
  reg search[0:8]; // Separate stage flops; each has exactly one driver.
  reg signed [127:0] values[0:8];
  reg [7:0] xs[0:8];
  reg [8:0] preset_lo[0:8],preset_hi[0:8];
  wire [8:0] last_x=width-9'd1;
  wire signed [127:0] last=origin[EDGE]+slope[EDGE]*$signed({1'b0,last_x});
  wire all_good=(slope[EDGE]>=0)?(origin[EDGE]>=threshold[r]):(last>=threshold[r]);
  wire all_bad=(slope[EDGE]>=0)?(last<threshold[r]):(origin[EDGE]<threshold[r]);
  always @(posedge clk or negedge rstn)begin
   if(!rstn)begin
    search[0]<=0;values[0]<=0;xs[0]<=0;
    preset_lo[0]<=0;preset_hi[0]<=0;
   end else if(enable)begin
    search[0]<=!all_good && !all_bad;
    values[0]<=origin[EDGE];xs[0]<=0;
    preset_lo[0]<=all_bad?9'd1:9'd0;
    preset_hi[0]<=all_bad?9'd0:width-9'd1;
   end
  end
  for(s=0;s<8;s=s+1)begin: stages
   localparam [2:0] SHIFT=7-s;
   wire [135:0] selected=take_bit(values[s],slope[EDGE],threshold[r],xs[s],width,SHIFT);
   always @(posedge clk or negedge rstn)begin
    if(!rstn)begin
     search[s+1]<=0;values[s+1]<=0;xs[s+1]<=0;
     preset_lo[s+1]<=0;preset_hi[s+1]<=0;
    end else if(enable)begin
     search[s+1]<=search[s];
     values[s+1]<=search[s]?$signed(selected[135:8]):values[s];
     xs[s+1]<=search[s]?selected[7:0]:xs[s];
     preset_lo[s+1]<=preset_lo[s];preset_hi[s+1]<=preset_hi[s];
    end
   end
  end
  assign result_lo[r]=(search[8] && slope[EDGE]>0)?({1'b0,xs[8]}+9'd1):preset_lo[8];
  assign result_hi[r]=(search[8] && slope[EDGE]<0)?{1'b0,xs[8]}:preset_hi[8];
 end endgenerate
 integer k,j;
 reg [8:0] lo,hi;
 always @*begin
  outer_lo=0;outer_hi=width-9'd1;inner_lo=0;inner_hi=width-9'd1;
  lo=0;hi=0;
  for(k=0;k<6;k=k+1)begin
   lo=result_lo[k];hi=result_hi[k];
   if(k<3)begin
    if(lo>outer_lo)outer_lo=lo;if(hi<outer_hi)outer_hi=hi;
   end else begin
    if(lo>inner_lo)inner_lo=lo;if(hi<inner_hi)inner_hi=hi;
   end
  end
 end
 assign out_valid=valids[8];assign empty=(valids==0);assign out_y=ys[8];
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin valids<=0;for(j=0;j<9;j=j+1)ys[j]<=0;end
  else if(clear)begin valids<=0;end
  else if(enable)begin
   valids<={valids[7:0],in_valid};ys[0]<=in_y;
   for(j=1;j<9;j=j+1)ys[j]<=ys[j-1];
  end
 end
endmodule
`endif
