`ifndef HW2_FIFO_V
`define HW2_FIFO_V
`include "hw2_storage.v"
module hw2_fifo #(parameter WIDTH=32, parameter DEPTH=64,
                  parameter AW=6, parameter CW=7)
 (input clk, input rstn, input push, input [WIDTH-1:0] din,
  input pop, output [WIDTH-1:0] dout, output empty, output full,
  output reg [CW-1:0] count);
 reg [AW-1:0] wp, rp;
 wire take = pop && !empty;
 wire put = push && (!full || take);
 assign empty = (count == 0);
 assign full = (count == DEPTH);
 hw2_banked_store #(.WIDTH(WIDTH),.AW(AW)) payload
  (clk,rstn,put,wp,din,rp,dout);
 always @(posedge clk or negedge rstn) begin
  if (!rstn) begin wp <= 0; rp <= 0; count <= 0; end
  else begin
   if (put) begin
    wp <= (wp == DEPTH-1) ? 0 : wp + 1'b1;
   end
   if (take) rp <= (rp == DEPTH-1) ? 0 : rp + 1'b1;
   case ({put,take})
    2'b10: count <= count + 1'b1;
    2'b01: count <= count - 1'b1;
    default: count <= count;
   endcase
  end
 end
endmodule
`endif
