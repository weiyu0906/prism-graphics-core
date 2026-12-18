`ifndef HW2_XYZ_READER_V
`define HW2_XYZ_READER_V
`include "hw2_banked_store.v"
// Ordered 1-word/cycle external reads; atomic complete-XYZ internal admission.
// Reservations include both pending responses. No same-edge Z-to-pop bypass.
module hw2_xyz_reader #(parameter AW=5)
 (input clk,input rstn,input enable,input [19:0] total,
  output reg [19:0] addr,input [31:0] rdata,
  input ready,output valid,output reg [15:0] tag,
  output [95:0] xyz,output done,output reg [19:0] issued,output response_pending);
 localparam [AW+1:0] CAPACITY_WORDS={2'b11,{AW{1'b0}}};
 localparam [AW+1:0] TWO_WORDS={{AW{1'b0}},2'b10};
 localparam [AW+1:0] THREE_WORDS={{AW{1'b0}},2'b11};
 reg v0,v1;
 assign response_pending=v0 || v1;
 reg [19:0] t0,t1;
 reg [AW+1:0] reserved_words,buffered_words;
 reg [AW:0] complete_count;
 reg [AW-1:0] write_row,read_row;
 reg [1:0] capture_component,next_capture_component;
 reg [15:0] capture_vertex;
 wire pop=ready && valid;
 wire issue=enable && issued<total &&
  (reserved_words<CAPACITY_WORDS || pop);
 wire push=v1 && capture_component==2'd2;
 wire [2:0] bank_we={v1 && capture_component==2'd2,
  v1 && capture_component==2'd1,v1 && capture_component==2'd0};
 assign valid=(complete_count!=0);
 assign done=(issued==total) && !v0 && !v1 &&
  (complete_count==0) && (buffered_words==0);
 genvar xyz_bank;
 generate for(xyz_bank=0;xyz_bank<3;xyz_bank=xyz_bank+1)begin: component_banks
  hw2_banked_store #(.WIDTH(32),.AW(AW),.WP(1),.RP(1)) storage
   (clk,rstn,bank_we[xyz_bank],write_row,rdata,read_row,xyz[xyz_bank*32+:32]);
 end endgenerate
 always @* begin
  next_capture_component=capture_component;
  if(v1)begin
   if(capture_component==2'd2)next_capture_component=2'd0;
   else next_capture_component=capture_component+2'd1;
  end
 end
 always @(posedge clk or negedge rstn)begin
  if(!rstn)begin
   addr<=0;issued<=0;v0<=0;v1<=0;t0<=0;t1<=0;
   reserved_words<=0;buffered_words<=0;complete_count<=0;
   write_row<=0;read_row<=0;capture_component<=0;capture_vertex<=0;tag<=0;
  end else begin
   capture_component<=next_capture_component;
   v0<=issue;v1<=v0;t1<=t0;
   if(issue)begin addr<=issued;t0<=issued;issued<=issued+20'd1;end
   case({issue,pop})
    2'b10:reserved_words<=reserved_words+1'b1;
    2'b01:reserved_words<=reserved_words-THREE_WORDS;
    2'b11:reserved_words<=reserved_words-TWO_WORDS;
    default:begin end
   endcase
   case({v1,pop})
    2'b10:buffered_words<=buffered_words+1'b1;
    2'b01:buffered_words<=buffered_words-THREE_WORDS;
    2'b11:buffered_words<=buffered_words-TWO_WORDS;
    default:begin end
   endcase
   case({push,pop})
    2'b10:complete_count<=complete_count+1'b1;
    2'b01:complete_count<=complete_count-1'b1;
    default:begin end
   endcase
   if(v1)begin
    if(capture_component==2'd2)begin
     write_row<=write_row+1'b1;capture_vertex<=capture_vertex+16'd1;
    end
   end
   if(pop)begin read_row<=read_row+1'b1;tag<=tag+16'd1;end
  end
 end
endmodule
`endif
