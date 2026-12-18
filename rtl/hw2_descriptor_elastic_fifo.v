`ifndef HW2_DESCRIPTOR_ELASTIC_FIFO_V
`define HW2_DESCRIPTOR_ELASTIC_FIFO_V
`include "hw2_fifo.v"
// Ordered empty-queue bypass. Payload has already completed triangle setup.
module hw2_descriptor_elastic_fifo #(parameter WIDTH=276,DEPTH=1024,AW=10,CW=11)(
 input clk,rstn,push,input [WIDTH-1:0] din,input pop,
 output [WIDTH-1:0] dout,output empty,full,output [CW-1:0] count);
 wire stored_empty;wire [WIDTH-1:0] stored_data;
 wire direct=stored_empty && push && pop;
 assign empty=stored_empty && !push;
 assign dout=stored_empty?din:stored_data;
 hw2_fifo #(.WIDTH(WIDTH),.DEPTH(DEPTH),.AW(AW),.CW(CW)) stored(
  clk,rstn,push && !direct,din,pop && !stored_empty,
  stored_data,stored_empty,full,count);
endmodule
`endif
