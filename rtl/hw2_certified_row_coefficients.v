`ifndef HW2_CERTIFIED_ROW_COEFFICIENTS_V
`define HW2_CERTIFIED_ROW_COEFFICIENTS_V
// Proof domain and error radius are documented in HW2_SAFE_MULTIROW_RESEARCH.md.
module hw2_certified_row_coefficients(input [226:0] descriptor,
 output reg supported,output reg [383:0] bases,slopes,y_steps,errors);
 function automatic signed [63:0] q40;
  input [31:0] a;reg signed [63:0] magnitude;
  reg signed [64:0] negated;
  begin
   magnitude=0;
   // Guard before shifting: never evaluate an unsupported exponent shift.
   if(a[30:0]!=0 && a[30:23]>=8'd111 && a[30:0]<=31'h44800000)
    magnitude=$signed({40'd0,1'b1,a[22:0]})<<<(a[30:23]-8'd110);
   // magnitude <= 2^50 under the conversion guard, so its negation
   // is exactly representable in signed64. Explicitly retain those bits.
   negated=-magnitude;
   q40=a[31]?$signed(negated[63:0]):magnitude;
  end
 endfunction
 function automatic [63:0] magnitude64;
  input signed [63:0] a;
  begin magnitude64=a[63]?(~a+64'd1):a;end
 endfunction
 reg signed [63:0] x[0:2],y[0:2];
 reg signed [63:0] dx,dy,pxhi,pyhi,dylo,dyhi,otherlo,otherhi;
 reg [63:0] maxdy,maxother;
 reg signed [127:0] base,sx,sy,p0,p1,linear;
 reg [127:0] t0,t1,t2,pmax,bound;
 reg [31:0] a,b;
 integer k;
 always @*begin
  supported=!descriptor[225];bases=0;slopes=0;y_steps=0;errors=0;
  for(k=0;k<3;k=k+1)begin
   a=descriptor[k*64+:32];b=descriptor[k*64+32+:32];
   if(a[30:0]>31'h44800000 || b[30:0]>31'h44800000 ||
      (a[30:0]!=0 && a[30:23]<8'd111) ||
      (b[30:0]!=0 && b[30:23]<8'd111))supported=0;
   x[k]=q40(a);y[k]=q40(b);
  end
  pxhi=($signed({55'd0,1'b0,descriptor[207:200]})<<<40)+64'sh8000000000;
  pyhi=($signed({55'd0,1'b0,descriptor[223:216]})<<<40)+64'sh8000000000;
  dx=0;dy=0;dylo=0;dyhi=0;otherlo=0;otherhi=0;
  maxdy=0;maxother=0;base=0;sx=0;sy=0;p0=0;p1=0;linear=0;
  t0=0;t1=0;t2=0;pmax=0;bound=0;
  if(supported)for(k=0;k<3;k=k+1)begin
   dx=x[(k+1)%3]-x[k];dy=y[k]-y[(k+1)%3];
   p0=x[k]*y[(k+1)%3];p1=x[(k+1)%3]*y[k];
   linear=$signed({{64{dx[63]}},dx})+$signed({{64{dy[63]}},dy});
   base=p0-p1+(linear<<<39);
   sx=$signed({{64{dy[63]}},dy})<<<40;
   sy=$signed({{64{dx[63]}},dx})<<<40;
   dylo=y[(k+1)%3]-64'sh8000000000;dyhi=y[(k+1)%3]-pyhi;
   otherlo=64'sh8000000000-y[k];otherhi=pyhi-y[k];
   maxdy=(magnitude64(dylo)>magnitude64(dyhi))?magnitude64(dylo):magnitude64(dyhi);
   maxother=(magnitude64(otherlo)>magnitude64(otherhi))?magnitude64(otherlo):magnitude64(otherhi);
   t0=magnitude64(x[k])*maxdy;t1=magnitude64(x[(k+1)%3])*maxother;
   t2=$unsigned(pxhi)*magnitude64(dy);
   pmax=t0+t1+t2;bound=(pmax+(pmax<<2)+128'hffffff)>>24;
   if(descriptor[224])begin base=-base;sx=-sx;sy=-sy;end
   bases[k*128+:128]=base;slopes[k*128+:128]=sx;
   y_steps[k*128+:128]=sy;errors[k*128+:128]=bound;
  end
 end
endmodule
`endif
