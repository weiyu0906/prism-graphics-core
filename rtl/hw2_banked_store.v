`ifndef HW2_BANKED_STORE_V
`define HW2_BANKED_STORE_V
// Every leaf payload variable is <=4096 bits (course default mthresh).
// Each generate descent removes 1..4 address bits, ending at a finite leaf.
// Combinational reads add no clock boundary; callers control read validity.
module hw2_banked_store #(parameter WIDTH=16,AW=8,WP=1,RP=1)
 (input clk,input rstn,input [WP-1:0] we,
  input [WP*AW-1:0] wa,input [WP*WIDTH-1:0] wd,
  input [RP*AW-1:0] ra,output [RP*WIDTH-1:0] rd);
 function automatic integer leaf_bits;
  input integer word_width;integer n;
  begin
   leaf_bits=0;
   for(n=0;n<=16;n=n+1) if((32'd1<<n)<=4096/word_width) leaf_bits=n;
  end
 endfunction
 localparam integer LEAF_A=leaf_bits(WIDTH);
 genvar bank,w,r;
 generate
  if(AW<=LEAF_A) begin: leaf
   reg [WIDTH-1:0] data[0:(1<<AW)-1];
   integer port_index,reset_index;
   for(r=0;r<RP;r=r+1) begin: readers
    assign rd[r*WIDTH +:WIDTH]=data[ra[r*AW +:AW]];
   end
   always @(posedge clk or negedge rstn) begin
    if(!rstn) begin
     for(reset_index=0;reset_index<(32'd1<<AW);reset_index=reset_index+1) data[reset_index]<=0;
    end else begin
    for(port_index=0;port_index<WP;port_index=port_index+1)
     if(we[port_index]) data[wa[port_index*AW +:AW]]<=wd[port_index*WIDTH +:WIDTH];
    end
   end
  end else begin: split
   localparam integer SELECT_A=(AW<=LEAF_A)?1:(((AW-LEAF_A)>4)?4:(AW-LEAF_A));
   localparam integer CHILD_A=AW-SELECT_A;
   localparam integer BANKS=32'd1<<SELECT_A;
   wire [RP*WIDTH-1:0] bank_data[0:BANKS-1];
   for(bank=0;bank<BANKS;bank=bank+1) begin: children
    localparam [SELECT_A-1:0] BANK_ID=bank;
    wire [WP-1:0] child_we;
    wire [WP*CHILD_A-1:0] child_wa;
    wire [WP*WIDTH-1:0] child_wd;
    wire [RP*CHILD_A-1:0] child_ra;
    for(w=0;w<WP;w=w+1) begin: writers
     assign child_we[w]=we[w] && wa[w*AW+CHILD_A +:SELECT_A]==BANK_ID;
     assign child_wa[w*CHILD_A +:CHILD_A]=child_we[w]?wa[w*AW +:CHILD_A]:{CHILD_A{1'b0}};
     assign child_wd[w*WIDTH +:WIDTH]=child_we[w]?wd[w*WIDTH +:WIDTH]:{WIDTH{1'b0}};
    end
    for(r=0;r<RP;r=r+1) begin: readers
     assign child_ra[r*CHILD_A +:CHILD_A]=(ra[r*AW+CHILD_A +:SELECT_A]==BANK_ID)?
      ra[r*AW +:CHILD_A]:{CHILD_A{1'b0}};
    end
    hw2_banked_store #(.WIDTH(WIDTH),.AW(CHILD_A),.WP(WP),.RP(RP)) storage
     (clk,rstn,child_we,child_wa,child_wd,child_ra,bank_data[bank]);
   end
   for(r=0;r<RP;r=r+1) begin: outputs
    assign rd[r*WIDTH +:WIDTH]=bank_data[ra[r*AW+CHILD_A +:SELECT_A]][r*WIDTH +:WIDTH];
   end
  end
 endgenerate
endmodule

`endif
