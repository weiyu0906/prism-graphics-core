function automatic edge_accept;
 input [31:0] d;input negative;
 begin edge_accept=!fp_nan(d) && (d[30:0]==0 || d[31]==negative);end
endfunction
