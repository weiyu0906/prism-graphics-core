// Pure bit predicates and exact encodings; arithmetic is instantiated DW IP.
function automatic fp_nan;
 input [31:0] a;
 begin fp_nan=(a[30:23]==255 && a[22:0]!=0);end
endfunction
function automatic fp_lt;
 input [31:0] a,b;
 begin
  if(fp_nan(a) || fp_nan(b) || (a[30:0]==0 && b[30:0]==0)) fp_lt=0;
  else if(a[31]!=b[31]) fp_lt=a[31];
  else if(a[31]) fp_lt=a[30:0]>b[30:0];
  else fp_lt=a[30:0]<b[30:0];
 end
endfunction
// Every 16-bit unsigned integer is exactly representable in binary32.
function automatic [31:0] fp_uint;
 input [15:0] a;
 integer j,msb;reg [31:0] significand;reg [7:0] exponent;
 begin
  msb=0;significand=0;exponent=0;
  for(j=0;j<16;j=j+1) if(a[j]) msb=j;
  if(a==0) fp_uint=0;
  else begin
   significand={16'b0,a}<<(23-msb);exponent=127+msb;
   fp_uint={1'b0,exponent,significand[22:0]};
  end
 end
endfunction
// (2*x+1)/2 is exact for every 8-bit pixel coordinate; no FP arithmetic.
function automatic [31:0] fp_center;
 input [7:0] a;
 integer j,msb;reg [8:0] numerator;reg [31:0] significand;reg [7:0] exponent;
 begin
  numerator={a,1'b1};msb=0;
  for(j=0;j<9;j=j+1) if(numerator[j]) msb=j;
  significand={23'b0,numerator}<<(23-msb);exponent=126+msb;
  fp_center={1'b0,exponent,significand[22:0]};
 end
endfunction
