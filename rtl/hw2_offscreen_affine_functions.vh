// Correlation-preserving exact affine reference with a rigorous bound on
// the ORIGINAL separately rounded binary32 edge graph. Scope failure falls back.
function automatic signed [63:0] offscreen_q40;
 input [31:0] a;
 reg signed [63:0] magnitude;
 integer amount;
 begin
  magnitude=0;amount=0;
  if(a[30:0]!=0) begin
   amount={24'b0,a[30:23]}-32'd110;
   magnitude=$signed({40'b0,1'b1,a[22:0]}) <<< amount;
  end
  offscreen_q40=a[31]?(~magnitude+64'sd1):magnitude;
 end
endfunction
function automatic signed [127:0] offscreen_abs128;
 input signed [127:0] a;
 begin offscreen_abs128=(a<0)?(~a+128'sd1):a;end
endfunction
// {valid, error_Q80, maximum_exact_Q80, minimum_exact_Q80}
function automatic [384:0] offscreen_affine_bounds;
 input [63:0] a,b;
 input [7:0] w,h;
 reg scope;
 reg signed [63:0] ax40,ay40,bx40,by40;
 reg signed [127:0] ax,ay,bx,by,xlo,xhi,ylo,yhi,dx,dy,c;
 reg signed [127:0] d0lo,d0hi,d1lo,d1hi,d0max,d1max,total,error_bound,lo,hi;
 reg [8:0] last_x,last_y;
 begin
  scope=w!=0 && h!=0 &&
   (a[31:0]&32'h7fffffff)<=32'h4a800000 &&
   (a[63:32]&32'h7fffffff)<=32'h4a800000 &&
   (b[31:0]&32'h7fffffff)<=32'h4a800000 &&
   (b[63:32]&32'h7fffffff)<=32'h4a800000 &&
   (a[30:0]==0 || a[30:23]>=8'd111) &&
   (a[62:32]==0 || a[62:55]>=8'd111) &&
   (b[30:0]==0 || b[30:23]>=8'd111) &&
   (b[62:32]==0 || b[62:55]>=8'd111);
  ax40=0;ay40=0;bx40=0;by40=0;
  ax=0;ay=0;bx=0;by=0;xlo=0;xhi=0;ylo=0;yhi=0;
  dx=0;dy=0;c=0;d0lo=0;d0hi=0;d1lo=0;d1hi=0;d0max=0;d1max=0;total=0;error_bound=0;lo=0;hi=0;
  last_x=0;last_y=0;
  if(scope) begin
   ax40=offscreen_q40(a[31:0]);ay40=offscreen_q40(a[63:32]);
   bx40=offscreen_q40(b[31:0]);by40=offscreen_q40(b[63:32]);
   ax={{64{ax40[63]}},ax40};ay={{64{ay40[63]}},ay40};
   bx={{64{bx40[63]}},bx40};by={{64{by40[63]}},by40};
   last_x={1'b0,w}-9'd1;last_y={1'b0,h}-9'd1;
   xlo=128'sh8000000000;ylo=128'sh8000000000;
   xhi=($signed({119'b0,last_x}) <<< 40)+128'sh8000000000;
   yhi=($signed({119'b0,last_y}) <<< 40)+128'sh8000000000;
   dx=bx-ax;dy=ay-by;c=ax*by-bx*ay;
   lo=c+((dy<0)?xhi:xlo)*dy+((dx<0)?yhi:ylo)*dx;
   hi=c+((dy<0)?xlo:xhi)*dy+((dx<0)?ylo:yhi)*dx;
   d0lo=by-ylo;d0hi=by-yhi;d1lo=ylo-ay;d1hi=yhi-ay;
   d0max=offscreen_abs128(d0lo);
   if(offscreen_abs128(d0hi)>d0max) d0max=offscreen_abs128(d0hi);
   d1max=offscreen_abs128(d1lo);
   if(offscreen_abs128(d1hi)>d1max) d1max=offscreen_abs128(d1hi);
   total=offscreen_abs128(ax)*d0max+offscreen_abs128(bx)*d1max+xhi*offscreen_abs128(dy);
   // Shift BEFORE multiplying by five; total itself fits signed128.
   // This integer bound is strictly >= ceil(5*u*sum(abs(exact terms))).
   error_bound=((total >>> 24)+128'sd1)*128'sd5;
  end
  offscreen_affine_bounds={scope,error_bound,hi,lo};
 end
endfunction
function automatic offscreen_affine_edge;
 input [63:0] a,b;
 input [7:0] w,h;
 input negative;
 reg [384:0] certificate;
 reg signed [127:0] lo,hi,error_bound;
 reg signed [127:0] negative_error_bound;
 begin
  certificate=offscreen_affine_bounds(a,b,w,h);
  lo=$signed(certificate[127:0]);hi=$signed(certificate[255:128]);
  error_bound=$signed(certificate[383:256]);
  // Preserve the original 128-bit two's-complement unary-minus result.
  negative_error_bound=(~error_bound)+128'sd1;
  offscreen_affine_edge=certificate[384] &&
   (negative?(lo>error_bound):(hi<negative_error_bound));
 end
endfunction
function automatic offscreen_affine_triangle;
 input [191:0] t;
 input [7:0] w,h;
 input [31:0] orientation;
 begin
  offscreen_affine_triangle=orientation[30:23]!=8'hff && orientation[30:0]!=0 &&
   (offscreen_affine_edge(t[63:0],t[127:64],w,h,orientation[31]) ||
    offscreen_affine_edge(t[127:64],t[191:128],w,h,orientation[31]) ||
    offscreen_affine_edge(t[191:128],t[63:0],w,h,orientation[31]));
 end
endfunction
