`ifndef HW2_FRAME_WRITER_V
`define HW2_FRAME_WRITER_V
// Accepted command at k commits to the supplied SRAM at k+1.
module hw2_frame_writer
 (input clk,input rstn,input valid,input [15:0] pixel,
  input producers_done,output ready,output reg [19:0] addr,
  output reg we,output [31:0] wdata,output reg finish,
  output reg [31:0] writes);
 assign ready = !finish;
 assign wdata = 32'h000080ff;
 always @(posedge clk or negedge rstn) begin
  if (!rstn) begin addr<=0; we<=0; finish<=0; writes<=0; end
  else begin
   we <= valid && ready;
   if (valid && ready) begin addr<={4'b0,pixel}; writes<=writes+1'b1; end
   // Old we commits at this edge. Finish waits one more edge for clarity.
   if (producers_done && !valid && !we) finish<=1;
  end
 end
endmodule
`endif
