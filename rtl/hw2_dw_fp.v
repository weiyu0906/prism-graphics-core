`ifndef HW2_DW_FP_V
`define HW2_DW_FP_V
// FP32 RNE, gradual underflow, full precision division; no pipeline registers.
module hw2_dw_fp #(parameter OP=0)(input [31:0] a,b,output [31:0] z);
 wire [31:0] raw;
 wire [7:0] status;
 generate
  if(OP==0) begin: add_op
   DW_fp_add #(.sig_width(23),.exp_width(8),.ieee_compliance(3))
    ip(.a(a),.b(b),.rnd(3'b000),.z(raw),.status(status));
  end else if(OP==1) begin: sub_op
   DW_fp_sub #(.sig_width(23),.exp_width(8),.ieee_compliance(3))
    ip(.a(a),.b(b),.rnd(3'b000),.z(raw),.status(status));
  end else if(OP==2) begin: mul_op
   DW_fp_mult #(.sig_width(23),.exp_width(8),.ieee_compliance(3))
    ip(.a(a),.b(b),.rnd(3'b000),.z(raw),.status(status));
  end else begin: div_op
   DW_fp_div #(.sig_width(23),.exp_width(8),.ieee_compliance(3),.faithful_round(0))
    ip(.a(a),.b(b),.rnd(3'b000),.z(raw),.status(status));
  end
 endgenerate
 // O04 uses this canonical NaN encoding. Other output bits are unchanged.
 assign z=(raw[30:23]==8'hff && raw[22:0]!=0)?32'h7fc00000:raw;
endmodule
`endif
