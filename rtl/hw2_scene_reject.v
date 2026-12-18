`ifndef HW2_SCENE_REJECT_V
`define HW2_SCENE_REJECT_V
// Universal zero-coverage certificate on all transformed vertices.
// Unsupported scenes leave the original triangle pipeline unchanged.
module hw2_scene_reject(input clk,rstn,input enable,input valid,
 input [15:0] tag,input [63:0] xy,input [15:0] nvertex,
 input [7:0] width,height,input all_vertices_done,
 output reg empty,output reg evaluated,output reg [16:0] seen);
 `include "hw2_fp_functions.vh"
 `include "hw2_offscreen_scaled_functions.vh"
 reg possible;
 reg [2:0] row_count;
 reg [31:0] rows[0:3];
 reg [31:0] xmin,xmax,ymin,ymax;
 reg [7:0] min_exp_x,min_exp_y;
 wire [31:0] x=xy[31:0],y=xy[63:32];
 wire [31:0] canonical_y=(y[30:0]==0)?32'b0:y;
 reg row_match;
 integer k;
 always @* begin
  row_match=0;
  for(integer j=0;j<4;j=j+1)
   if(j<row_count && rows[j]==canonical_y) row_match=1;
 end

 function automatic scene_certificate;
  input eligible;
  input [2:0] count;
  input [31:0] xl_bits,xh_bits,yl_bits,yh_bits;
  input [7:0] ex,ey,w,h;
  input [127:0] row_bits;
  reg scope;
  reg [31:0] mx_bits,my_bits;
  reg signed [8:0] fx,fy;
  reg signed [127:0] xl,xh,yl,yh,px0,px1,py0,py1;
  reg signed [127:0] ri[0:3];
  reg signed [63:0] c64;
  reg signed [127:0] dmax,diff,gap,delta,distance,span,mx,total,margin,error_bound;
  reg signed [128:0] difference_wide;
  integer i,j,threshold;
  begin
   scene_certificate=0;
   scope=eligible && w!=0 && h!=0 && count!=0 && count<=4;
   mx_bits=((xl_bits&32'h7fffffff)>(xh_bits&32'h7fffffff))?
    (xl_bits&32'h7fffffff):(xh_bits&32'h7fffffff);
   my_bits=((yl_bits&32'h7fffffff)>(yh_bits&32'h7fffffff))?
    (yl_bits&32'h7fffffff):(yh_bits&32'h7fffffff);
   fx=(mx_bits<=32'h4a800000)?9'sd40:(9'sd188-$signed({1'b0,mx_bits[30:23]}));
   fy=(my_bits<=32'h4a800000)?9'sd40:(9'sd188-$signed({1'b0,my_bits[30:23]}));
   xl=0;xh=0;yl=0;yh=0;px0=0;px1=0;py0=0;py1=0;c64=0;
   dmax=0;diff=0;gap=128'sh7fffffffffffffffffffffffffffffff;delta=0;
   distance=0;span=0;mx=0;total=0;margin=0;error_bound=0;threshold=0;
   difference_wide=129'sd0;
   for(i=0;i<4;i=i+1) ri[i]=0;
   if(scope && count==1) scene_certificate=1;
   else if(scope) begin
    scope=mx_bits<=32'h7d800000 && my_bits<=32'h7d800000 &&
     ($signed({24'b0,ex})+$signed({{23{fx[8]}},fx}))>=32'sd150 &&
     ($signed({24'b0,ey})+$signed({{23{fy[8]}},fy}))>=32'sd150;
    if(scope) begin
     c64=offscreen_scaled_coord(xl_bits,fx);xl={{64{c64[63]}},c64};
     c64=offscreen_scaled_coord(xh_bits,fx);xh={{64{c64[63]}},c64};
     c64=offscreen_scaled_coord(yl_bits,fy);yl={{64{c64[63]}},c64};
     c64=offscreen_scaled_coord(yh_bits,fy);yh={{64{c64[63]}},c64};
     px0=offscreen_scaled_pixel_lo(fx);px1=offscreen_scaled_pixel_hi(w,fx);
     py0=offscreen_scaled_pixel_lo(fy);py1=offscreen_scaled_pixel_hi(h,fy);
     if(xl>px1) distance=xl-px1;
     else if(xh<px0) distance=px0-xh;
     if(distance<=0) scope=0;
     for(i=0;i<4;i=i+1) begin
      if(i<count) begin
       c64=offscreen_scaled_coord(row_bits[i*32+:32],fy);ri[i]={{64{c64[63]}},c64};
      end
     end
     for(i=0;i<4;i=i+1) begin
      for(j=0;j<4;j=j+1) begin
       if(i<j && i<count && j<count) begin
        // Preserve the original low-128-bit subtraction explicitly. Under
        // the scope guards every difference also fits signed128 exactly.
        difference_wide=ri[i]-ri[j];
        delta=offscreen_scaled_abs128($signed(difference_wide[127:0]));
        if(delta<gap) gap=delta;
       end
      end
     end
     difference_wide=yl-py0;
     dmax=offscreen_scaled_abs128($signed(difference_wide[127:0]));
     difference_wide=yl-py1;
     diff=offscreen_scaled_abs128($signed(difference_wide[127:0]));if(diff>dmax) dmax=diff;
     difference_wide=yh-py0;
     diff=offscreen_scaled_abs128($signed(difference_wide[127:0]));if(diff>dmax) dmax=diff;
     difference_wide=yh-py1;
     diff=offscreen_scaled_abs128($signed(difference_wide[127:0]));if(diff>dmax) dmax=diff;
     span=xh-xl;mx=offscreen_scaled_abs128(xl);
     diff=offscreen_scaled_abs128(xh);if(diff>mx) mx=diff;
     total=((mx*dmax) <<< 1)+px1*(yh-yl);
     margin=distance*gap-span*dmax;
     error_bound=((total >>> 24)+128'sd1)*128'sd5;
     threshold=32'sd124+$signed({{23{fx[8]}},fx})+$signed({{23{fy[8]}},fy});
     if(threshold<=0) begin
      if(total!=0) scope=0;
     end else if(threshold<126) begin
      if(total>=(128'sd1 <<< threshold)) scope=0;
     end
     scene_certificate=scope && gap>0 && margin>error_bound;
    end
   end
  end
 endfunction
 wire certificate=scene_certificate(possible,row_count,xmin,xmax,ymin,ymax,
  min_exp_x,min_exp_y,width,height,{rows[3],rows[2],rows[1],rows[0]});
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin
   empty<=0;evaluated<=0;seen<=0;possible<=1;row_count<=0;
   xmin<=0;xmax<=0;ymin<=0;ymax<=0;min_exp_x<=8'hff;min_exp_y<=8'hff;
   for(k=0;k<4;k=k+1) rows[k]<=0;
  end else begin
   if(enable && valid && !evaluated) begin
    seen<=seen+17'd1;
    if(tag!=seen[15:0] || x[30:23]==8'hff || y[30:23]==8'hff ||
       (!row_match && row_count>=3'd4)) possible<=0;
    if(x[30:0]!=0 && x[30:23]<min_exp_x) min_exp_x<=x[30:23];
    if(y[30:0]!=0 && y[30:23]<min_exp_y) min_exp_y<=y[30:23];
    if(seen==0) begin xmin<=x;xmax<=x;ymin<=y;ymax<=y;end
    else begin
     if(fp_lt(x,xmin)) xmin<=x;if(fp_lt(xmax,x)) xmax<=x;
     if(fp_lt(y,ymin)) ymin<=y;if(fp_lt(ymax,y)) ymax<=y;
    end
    if(!row_match) begin
     if(row_count<4) begin rows[row_count[1:0]]<=canonical_y;row_count<=row_count+3'd1;end
    end
   end
   if(enable && all_vertices_done && nvertex!=0 && seen=={1'b0,nvertex} && !evaluated) begin
    evaluated<=1;empty<=certificate;
   end
  end
 end
endmodule
`endif
