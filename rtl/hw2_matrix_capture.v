`ifndef HW2_MATRIX_CAPTURE_V
`define HW2_MATRIX_CAPTURE_V
module hw2_matrix_capture
 (input clk,input rstn,input valid,input [31:0] matrix,
  input [7:0] width,height,input [15:0] nvertex,ntriangle,
  output reg started,output reg complete,output reg [5:0] count,
  output reg [1023:0] words,output reg [7:0] w,h,
  output reg [15:0] nv,nt);
 always @(posedge clk or negedge rstn) begin
  if (!rstn) begin
   started<=0; complete<=0; count<=0; words<=0;w<=0; h<=0; nv<=0; nt<=0;
  end else if (valid && !complete) begin
   if (!started) begin started<=1; w<=width; h<=height; nv<=nvertex; nt<=ntriangle; end
   words[{count[4:0],5'b0} +: 32] <= matrix;
   if (count == 31) begin complete<=1; count<=32; end
   else count<=count+1'b1;
  end
 end
endmodule
`endif
