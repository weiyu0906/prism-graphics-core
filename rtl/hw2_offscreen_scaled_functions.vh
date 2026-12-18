// Exact independent-axis SIGNED grids; no discarded significand bits.
// Correlation-preserving exact affine reference with a rigorous bound on
// the ORIGINAL separately rounded binary32 edge graph. Scope failure falls back.
function automatic signed [63:0] offscreen_scaled_coord;
 input [31:0] a; input signed [8:0] fraction_bits;
 reg signed [63:0] magnitude;
 integer amount;
 begin
  magnitude=0;amount=0;
  if(a[30:0]!=0) begin
   amount=$signed({24'b0,a[30:23]})-32'sd150+$signed({{23{fraction_bits[8]}},fraction_bits});
   magnitude=$signed({40'b0,1'b1,a[22:0]}) <<< amount;
  end
  offscreen_scaled_coord=a[31]?(~magnitude+64'sd1):magnitude;
 end
endfunction
// Directed viewport enclosure in the same grid, including F=0 and F<0.
function automatic signed [127:0] offscreen_scaled_pixel_lo;
 input signed [8:0] fraction_bits;
 integer amount;
 begin
  amount=$signed({{23{fraction_bits[8]}},fraction_bits})-32'sd1;
  offscreen_scaled_pixel_lo=0;
  if(fraction_bits>=9'sd1) offscreen_scaled_pixel_lo=128'sd1 <<< amount;
 end
endfunction
function automatic signed [127:0] offscreen_scaled_pixel_hi;
 input [7:0] dimension; input signed [8:0] fraction_bits;
 reg [15:0] numerator,bias,rounded_endpoint;
 reg signed [127:0] high_endpoint;
 integer amount;
 begin
  numerator=0;bias=0;rounded_endpoint=0;amount=0;
  high_endpoint=0;
  if(dimension!=0) begin
   if(fraction_bits>=9'sd1)
    high_endpoint=($signed({120'b0,dimension}) <<< fraction_bits)-offscreen_scaled_pixel_lo(fraction_bits);
   else if(fraction_bits==0) high_endpoint=$signed({120'b0,dimension});
   else begin
    amount=32'sd1-$signed({{23{fraction_bits[8]}},fraction_bits});
    if(amount>=9) high_endpoint=128'sd1;
    else begin
     numerator={7'b0,dimension,1'b0}-16'd1;
     bias=(16'd1 << amount)-16'd1;
     rounded_endpoint=(numerator+bias)>>amount;
     high_endpoint=$signed({112'b0,rounded_endpoint});
    end
   end
  end
  offscreen_scaled_pixel_hi=high_endpoint;
 end
endfunction
function automatic signed [127:0] offscreen_scaled_abs128;
 input signed [127:0] a;
 begin offscreen_scaled_abs128=(a<0)?(~a+128'sd1):a;end
endfunction
// {valid, error_Q(Fx+Fy), maximum_exact_Q(Fx+Fy), minimum_exact_Q(Fx+Fy)}
function automatic [384:0] offscreen_scaled_bounds;
 input [63:0] a,b;
 input [7:0] w,h;
 reg scope; reg [31:0] xmax_bits,ymax_bits; reg signed [8:0] fx,fy;
 reg signed [63:0] ax40,ay40,bx40,by40;
 reg signed [127:0] ax,ay,bx,by,xlo,xhi,ylo,yhi,dx,dy,c;
 reg signed [127:0] d0lo,d0hi,d1lo,d1hi,d0max,d1max,total,error_bound,lo,hi;
 integer threshold_exponent;
 begin
  xmax_bits=(a[31:0]&32'h7fffffff)>(b[31:0]&32'h7fffffff)?(a[31:0]&32'h7fffffff):(b[31:0]&32'h7fffffff);
  ymax_bits=(a[63:32]&32'h7fffffff)>(b[63:32]&32'h7fffffff)?(a[63:32]&32'h7fffffff):(b[63:32]&32'h7fffffff);
  fx=(xmax_bits<=32'h4a800000)?9'sd40:(9'sd188-$signed({1'b0,xmax_bits[30:23]}));
  fy=(ymax_bits<=32'h4a800000)?9'sd40:(9'sd188-$signed({1'b0,ymax_bits[30:23]}));
  scope=w!=0 && h!=0 && xmax_bits<=32'h7d800000 && ymax_bits<=32'h7d800000 &&
   (a[30:0]==0 || ($signed({24'b0,a[30:23]})+$signed({{23{fx[8]}},fx}))>=32'sd150) &&
   (a[62:32]==0 || ($signed({24'b0,a[62:55]})+$signed({{23{fy[8]}},fy}))>=32'sd150) &&
   (b[30:0]==0 || ($signed({24'b0,b[30:23]})+$signed({{23{fx[8]}},fx}))>=32'sd150) &&
   (b[62:32]==0 || ($signed({24'b0,b[62:55]})+$signed({{23{fy[8]}},fy}))>=32'sd150);
  ax40=0;ay40=0;bx40=0;by40=0;
  ax=0;ay=0;bx=0;by=0;xlo=0;xhi=0;ylo=0;yhi=0;
  dx=0;dy=0;c=0;d0lo=0;d0hi=0;d1lo=0;d1hi=0;d0max=0;d1max=0;total=0;error_bound=0;lo=0;hi=0;
  threshold_exponent=0;
  if(scope) begin
   ax40=offscreen_scaled_coord(a[31:0],fx);ay40=offscreen_scaled_coord(a[63:32],fy);
   bx40=offscreen_scaled_coord(b[31:0],fx);by40=offscreen_scaled_coord(b[63:32],fy);
   ax={{64{ax40[63]}},ax40};ay={{64{ay40[63]}},ay40};
   bx={{64{bx40[63]}},bx40};by={{64{by40[63]}},by40};
   xlo=offscreen_scaled_pixel_lo(fx);ylo=offscreen_scaled_pixel_lo(fy);
   xhi=offscreen_scaled_pixel_hi(w,fx);yhi=offscreen_scaled_pixel_hi(h,fy);
   dx=bx-ax;dy=ay-by;c=ax*by-bx*ay;
   lo=c+((dy<0)?xhi:xlo)*dy+((dx<0)?yhi:ylo)*dx;
   hi=c+((dy<0)?xlo:xhi)*dy+((dx<0)?ylo:yhi)*dx;
   d0lo=by-ylo;d0hi=by-yhi;d1lo=ylo-ay;d1hi=yhi-ay;
   d0max=offscreen_scaled_abs128(d0lo);
   if(offscreen_scaled_abs128(d0hi)>d0max) d0max=offscreen_scaled_abs128(d0hi);
   d1max=offscreen_scaled_abs128(d1lo);
   if(offscreen_scaled_abs128(d1hi)>d1max) d1max=offscreen_scaled_abs128(d1hi);
   total=offscreen_scaled_abs128(ax)*d0max+offscreen_scaled_abs128(bx)*d1max+xhi*offscreen_scaled_abs128(dy);
   // Shift BEFORE multiplying by five; total itself fits signed128.
   // This integer bound is strictly >= ceil(5*u*sum(abs(exact terms))).
   error_bound=((total >>> 24)+128'sd1)*128'sd5;
   // The ORIGINAL FP graph must remain finite: total_Q * 2^-(Fx+Fy) < 2^124.
   // Envelope: total < 2^126; all shifts below are strictly in 1..125.
   threshold_exponent=32'sd124+$signed({{23{fx[8]}},fx})+$signed({{23{fy[8]}},fy});
   if(threshold_exponent<=0) begin
    if(total!=0) scope=0;
   end else if(threshold_exponent<126) begin
    if(total>=(128'sd1 <<< threshold_exponent)) scope=0;
   end
  end
  offscreen_scaled_bounds=scope?{1'b1,error_bound,hi,lo}:385'b0;
 end
endfunction
function automatic offscreen_scaled_edge;
 input [63:0] a,b;
 input [7:0] w,h;
 input negative;
 reg [384:0] certificate;
 reg signed [127:0] lo,hi,error_bound;
 reg signed [127:0] negative_error_bound;
 begin
  certificate=offscreen_scaled_bounds(a,b,w,h);
  lo=$signed(certificate[127:0]);hi=$signed(certificate[255:128]);
  error_bound=$signed(certificate[383:256]);
  // Preserve the original 128-bit two's-complement unary-minus result.
  negative_error_bound=(~error_bound)+128'sd1;
  offscreen_scaled_edge=certificate[384] &&
   (negative?(lo>error_bound):(hi<negative_error_bound));
 end
endfunction
function automatic offscreen_scaled_triangle;
 input [191:0] t;
 input [7:0] w,h;
 input [31:0] orientation;
 begin
  offscreen_scaled_triangle=orientation[30:23]!=8'hff && orientation[30:0]!=0 &&
   (offscreen_scaled_edge(t[63:0],t[127:64],w,h,orientation[31]) ||
    offscreen_scaled_edge(t[127:64],t[191:128],w,h,orientation[31]) ||
    offscreen_scaled_edge(t[191:128],t[63:0],w,h,orientation[31]));
 end
endfunction
