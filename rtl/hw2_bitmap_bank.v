`ifndef HW2_BITMAP_BANK_V
`define HW2_BITMAP_BANK_V
// Two resettable 4096-bit vectors retain one 8192-bit logical bitmap bank.
module hw2_bitmap_bank(input clk,input rstn,input set_bit,
 input [12:0] address,output covered);
 reg [4095:0] lower,upper;
 assign covered=address[12]?upper[address[11:0]]:lower[address[11:0]];
 always @(posedge clk or negedge rstn) begin
  if(!rstn) begin lower<=0;upper<=0;end
  else if(set_bit) begin
   if(address[12]) upper[address[11:0]]<=1'b1;
   else lower[address[11:0]]<=1'b1;
  end
 end
endmodule
`endif
