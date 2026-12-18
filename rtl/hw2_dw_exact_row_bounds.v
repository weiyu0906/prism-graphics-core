`ifndef HW2_DW_EXACT_ROW_BOUNDS_V
`define HW2_DW_EXACT_ROW_BOUNDS_V
`include "hw2_dw_fp.v"
// Exact sign bounds for the ORIGINAL rounded C + RN(px*D) graph.
// Midpoint proof and signed288 bounds: HW2_EXACT_FP32_ROW_SIGN_RESEARCH.md.
module hw2_fp32_edge_row_bounds(input [31:0] c,d,input negative,
 input [8:0] width,output supported,output reg [8:0] lo,hi);
 function automatic signed [287:0] units149;
  input [31:0] a;reg signed [287:0] magnitude,signed_magnitude;
  begin
   magnitude=0;
   signed_magnitude=0;
   if(a[30:23]==0)magnitude=$signed({265'd0,a[22:0]});
   else if(a[30:23]!=8'hff)
    magnitude=$signed({264'd0,1'b1,a[22:0]})<<<({24'd0,a[30:23]}-32'd1);
   // The largest finite FP32 magnitude is below 2^278 in this 2^-149
   // integer scale, so two's-complement negation fits in signed 288 bits.
   signed_magnitude=a[31]?(~magnitude+288'd1):magnitude;
   units149=signed_magnitude;
  end
 endfunction
 assign supported=(c[30:23]!=8'hff && d[30:23]!=8'hff && width!=0 && width<=9'd256);
 reg [31:0] target,previous,normalized_d;
 reg signed [287:0] boundary,origin,slope,last,value,candidate_value;
 reg [8:0] best_x,candidate,last_x;
 reg inclusive,all_good,all_bad,take;
 integer bit_index;
 always @*begin
  lo=1;hi=0;target={c[31]^negative^1'b1,c[30:0]};previous=0;
  normalized_d={d[31]^negative,d[30:0]};boundary=0;origin=0;slope=0;
  last=0;value=0;candidate_value=0;best_x=0;candidate=0;last_x=0;
  inclusive=0;all_good=0;all_bad=0;take=0;
  if(supported)begin
   if(target[30:0]==0)begin boundary=-288'sd1;inclusive=1;end
   else if(target==32'hff7fffff)begin
    boundary=-(288'sd1<<<278)+(288'sd1<<<253);inclusive=0;
   end else begin
    previous=target[31]?(target+32'd1):(target-32'd1);
    boundary=units149(target)+units149(previous);inclusive=!target[0];
   end
   // Strict comparison on an integer lattice becomes >= boundary+1.
   origin=units149(normalized_d)-boundary-(inclusive?288'sd0:288'sd1);
   slope=units149(normalized_d)<<<1;
   last_x=width-9'd1;last=origin+slope*$signed({1'b0,last_x});
   all_good=(slope>=0)?(origin>=0):(last>=0);
   all_bad=(slope>=0)?(last<0):(origin<0);
   if(all_good)begin lo=0;hi=last_x;end
   else if(!all_bad)begin
    value=origin;best_x=0;
    for(bit_index=7;bit_index>=0;bit_index=bit_index-1)begin
     candidate=best_x+(9'd1<<bit_index);
     candidate_value=value+(slope<<<bit_index);
     take=(candidate<width) && ((slope>0)?(candidate_value<0):(candidate_value>=0));
     if(take)begin best_x=candidate;value=candidate_value;end
    end
    lo=(slope>0)?best_x+9'd1:9'd0;
    hi=(slope<0)?best_x:last_x;
   end
  end
 end
endmodule

module hw2_dw_exact_row_bounds(input [191:0] triangle,input negative,
 input [7:0] y,xmin,xmax,output supported,output reg [8:0] lo,hi);
 `include "hw2_fp_functions.vh"
 wire [31:0] py=fp_center(y);
 wire [8:0] width={1'b0,xmax}+9'd1;
 wire [2:0] ok;
 wire [8:0] edge_lo[0:2],edge_hi[0:2];
 genvar e;
 generate for(e=0;e<3;e=e+1)begin: edges
  wire [63:0] a=triangle[e*64+:64],b=triangle[((e+1)%3)*64+:64];
  wire [31:0] d0,d1,dy,p0,p1,c;
  hw2_dw_fp #(.OP(1)) sub0(b[63:32],py,d0);
  hw2_dw_fp #(.OP(1)) sub1(py,a[63:32],d1);
  hw2_dw_fp #(.OP(1)) sub2(a[63:32],b[63:32],dy);
  hw2_dw_fp #(.OP(2)) mul0(a[31:0],d0,p0);
  hw2_dw_fp #(.OP(2)) mul1(b[31:0],d1,p1);
  hw2_dw_fp #(.OP(0)) sum(p0,p1,c);
  hw2_fp32_edge_row_bounds bounds(c,dy,negative,width,ok[e],edge_lo[e],edge_hi[e]);
 end endgenerate
 assign supported=(&ok) && xmin<=xmax;
 integer i;
 always @*begin
  lo={1'b0,xmin};hi={1'b0,xmax};
  for(i=0;i<3;i=i+1)begin
   if(edge_lo[i]>lo)lo=edge_lo[i];
   if(edge_hi[i]<hi)hi=edge_hi[i];
  end
 end
endmodule
`endif
