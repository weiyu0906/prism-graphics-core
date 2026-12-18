`ifndef HW2_SETUP_V
`define HW2_SETUP_V
`include "hw2_dw_edge.v"
module hw2_setup(input clk,input rstn,input valid,output ready,
 input [191:0] triangle,input bad,input [7:0] width,height,
 output reg out_valid,input out_ready,output reg [226:0] descriptor,
 output reg [31:0] fallback_count,output reg [31:0] expanded_count);
 `include "hw2_fp_functions.vh"
 `include "hw2_geometry_functions.vh"
 `include "hw2_offscreen_affine_functions.vh"
 `include "hw2_offscreen_scaled_functions.vh"
 // Exact Q40 conversion under the certificate's stated finite range.
 function automatic signed [63:0] fixed40;
  input [31:0] a;reg signed [63:0] magnitude;
  begin
   magnitude=0;
   if(a[30:0]!=0) magnitude=$signed({40'b0,1'b1,a[22:0]}) << (a[30:23]-110);
   if(a[31]) magnitude=~magnitude+64'd1;
   fixed40=magnitude;
  end
 endfunction
 function automatic signed [127:0] abs128;
  input signed [127:0] a;
  reg signed [127:0] magnitude;
  begin
   magnitude=a;
   if(a<0) magnitude=~a+128'd1;
   abs128=magnitude;
  end
 endfunction
 function automatic [33:0] bounds;
  input [191:0] t;input [7:0] w,h;input [31:0] orientation;
  reg signed [63:0] x[0:2],y[0:2],xmin,xmax,ymin,ymax,pxmax,pymax;
  reg signed [127:0] area,area_abs,e,term,dy0,dy1,sxlo,sxhi,sylo,syhi,difference;
  reg signed [63:0] shifted_bound;
  reg signed [255:0] lhs,rhs;
  integer k,g,guard,base_xl,base_xh,base_yl,base_yh,xl,xh,yl,yh;
  reg signed [31:0] chosen_xl,chosen_xh,chosen_yl,chosen_yh;
  reg scope,cert,found,fallback,expanded;
  begin
   scope=1;found=0;fallback=0;expanded=0;
   for(k=0;k<3;k=k+1) begin
    if((t[k*64 +:32] & 32'h7fffffff)>32'h44800000 ||
       (t[k*64+32 +:32] & 32'h7fffffff)>32'h44800000 ||
       (t[k*64 +:31]!=0 && t[k*64+23 +:8]<111) ||
       (t[k*64+32 +:31]!=0 && t[k*64+55 +:8]<111)) scope=0;
    x[k]=fixed40(t[k*64 +:32]);y[k]=fixed40(t[k*64+32 +:32]);
   end
   xmin=x[0];xmax=x[0];ymin=y[0];ymax=y[0];
   for(k=1;k<3;k=k+1) begin
    if(x[k]<xmin) xmin=x[k];if(x[k]>xmax) xmax=x[k];
    if(y[k]<ymin) ymin=y[k];if(y[k]>ymax) ymax=y[k];
   end
   pxmax=($signed({1'b0,w}) <<< 40)-64'sh8000000000;
   pymax=($signed({1'b0,h}) <<< 40)-64'sh8000000000;
   area=$signed(x[0])*$signed(y[1]-y[2])+
        $signed(x[1])*$signed(y[2]-y[0])+
        $signed(x[2])*$signed(y[0]-y[1]);
   area_abs=abs128(area);
   if(area==0 || (area<0)!=orientation[31]) scope=0;
   // For each edge and every viewport sample, E=ceil(5*u*sum|exact products|).
   // All nonzero intermediates are normal in this Q40 certificate domain.
   e=0;
   for(k=0;k<3;k=k+1) begin
    difference=$signed({{64{y[(k+1)%3][63]}},y[(k+1)%3]})-128'sh8000000000;
    dy0=abs128(difference);
    difference=$signed({{64{y[(k+1)%3][63]}},y[(k+1)%3]})-$signed({{64{pymax[63]}},pymax});
    if(abs128(difference)>dy0) dy0=abs128(difference);
    difference=128'sh8000000000-$signed({{64{y[k][63]}},y[k]});
    dy1=abs128(difference);
    difference=$signed({{64{pymax[63]}},pymax})-$signed({{64{y[k][63]}},y[k]});
    if(abs128(difference)>dy1) dy1=abs128(difference);
    difference=$signed({{64{y[k][63]}},y[k]})-$signed({{64{y[(k+1)%3][63]}},y[(k+1)%3]});
    term=abs128({{64{x[k][63]}},x[k]})*dy0+abs128({{64{x[(k+1)%3][63]}},x[(k+1)%3]})*dy1+
         $signed({{64{pxmax[63]}},pxmax})*abs128(difference);
    term=(term*5+128'shffffff) >>> 24;
    if(term>e) e=term;
   end
   sxlo=($signed({{64{x[0][63]}},x[0]})-$signed({{64{xmin[63]}},xmin}))+
        ($signed({{64{x[1][63]}},x[1]})-$signed({{64{xmin[63]}},xmin}))+
        ($signed({{64{x[2][63]}},x[2]})-$signed({{64{xmin[63]}},xmin}));
   sxhi=($signed({{64{xmax[63]}},xmax})-$signed({{64{x[0][63]}},x[0]}))+
        ($signed({{64{xmax[63]}},xmax})-$signed({{64{x[1][63]}},x[1]}))+
        ($signed({{64{xmax[63]}},xmax})-$signed({{64{x[2][63]}},x[2]}));
   sylo=($signed({{64{y[0][63]}},y[0]})-$signed({{64{ymin[63]}},ymin}))+
        ($signed({{64{y[1][63]}},y[1]})-$signed({{64{ymin[63]}},ymin}))+
        ($signed({{64{y[2][63]}},y[2]})-$signed({{64{ymin[63]}},ymin}));
   syhi=($signed({{64{ymax[63]}},ymax})-$signed({{64{y[0][63]}},y[0]}))+
        ($signed({{64{ymax[63]}},ymax})-$signed({{64{y[1][63]}},y[1]}))+
        ($signed({{64{ymax[63]}},ymax})-$signed({{64{y[2][63]}},y[2]}));
   shifted_bound=(xmin-64'sh8000000000+64'shffffffffff) >>> 40;base_xl=$signed(shifted_bound[31:0]);
   shifted_bound=(xmax-64'sh8000000000) >>> 40;base_xh=$signed(shifted_bound[31:0]);
   shifted_bound=(ymin-64'sh8000000000+64'shffffffffff) >>> 40;base_yl=$signed(shifted_bound[31:0]);
   shifted_bound=(ymax-64'sh8000000000) >>> 40;base_yh=$signed(shifted_bound[31:0]);
   chosen_xl=0;chosen_xh={24'b0,w}-32'd1;chosen_yl=0;chosen_yh={24'b0,h}-32'd1;
   // First try the exact sample-center bbox, then finite conservative guards.
   for(g=0;g<10;g=g+1) begin
    guard=(g==0)?32'd0:(32'd1<<(g-1));
    xl=base_xl-guard;xh=base_xh+guard;yl=base_yl-guard;yh=base_yh+guard;
    if(xl<0) xl=0;if(xl>w) xl={24'b0,w};if(xh< -1) xh=-1;if(xh>=$signed({24'b0,w})) xh={24'b0,w}-32'd1;
    if(yl<0) yl=0;if(yl>h) yl={24'b0,h};if(yh< -1) yh=-1;if(yh>=$signed({24'b0,h})) yh={24'b0,h}-32'd1;
    cert=scope;
    if(xl>0) begin
     lhs=$signed(xmin-(($signed(xl)<<<40)-64'sh8000000000))*area_abs;rhs=e*sxlo;
     if(lhs<=rhs) cert=0;
    end
    if(xh<$signed({24'b0,w})-32'sd1) begin
     lhs=$signed((($signed(xh+1)<<<40)+64'sh8000000000)-xmax)*area_abs;rhs=e*sxhi;
     if(lhs<=rhs) cert=0;
    end
    if(yl>0) begin
     lhs=$signed(ymin-(($signed(yl)<<<40)-64'sh8000000000))*area_abs;rhs=e*sylo;
     if(lhs<=rhs) cert=0;
    end
    if(yh<$signed({24'b0,h})-32'sd1) begin
     lhs=$signed((($signed(yh+1)<<<40)+64'sh8000000000)-ymax)*area_abs;rhs=e*syhi;
     if(lhs<=rhs) cert=0;
    end
    if(cert && !found) begin
     chosen_xl=xl;chosen_xh=xh;chosen_yl=yl;chosen_yh=yh;found=1;expanded=(g!=0);
    end
   end
   if(!found) fallback=1;
   if(w==0 || h==0 || chosen_xl>chosen_xh || chosen_yl>chosen_yh)
    bounds={fallback,expanded,32'h00010000}; // xl=0,xh=0,yl=1,yh=0: empty
   else bounds={fallback,expanded,chosen_yh[7:0],chosen_yl[7:0],chosen_xh[7:0],chosen_xl[7:0]};
  end
 endfunction
 wire [31:0] orientation;
 hw2_dw_edge dw_orientation(triangle[63:0],triangle[127:64],triangle[159:128],triangle[191:160],orientation);
 wire dw_interval_reject;
 hw2_dw_offscreen_triangle dw_interval(triangle,width,height,orientation,dw_interval_reject);
 wire [33:0] box=bounds(triangle,width,height,orientation);
 // Each certificate encloses the complete viewport independently of bbox dispatch.
 wire offscreen_zero=dw_interval_reject ||
  offscreen_scaled_triangle(triangle,width,height,orientation);
 wire empty=bad || width==0 || height==0 || orientation[30:0]==0 || fp_nan(orientation) ||
            box[7:0]>box[15:8] || box[23:16]>box[31:24] || offscreen_zero;
 assign ready=!out_valid || out_ready;
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin out_valid<=0;descriptor<=0;fallback_count<=0;expanded_count<=0;end
  else if(ready) begin
   out_valid<=valid;
   if(valid) begin
    // Preserve the original low 226 bits; the new high bit is dispatch metadata.
    descriptor<={box[33],empty,orientation[31],box[31:0],triangle};
    if(box[33] && !empty) fallback_count<=fallback_count+1'b1;
    if(box[32] && !empty) expanded_count<=expanded_count+1'b1;
   end
  end
 end
endmodule
`endif
