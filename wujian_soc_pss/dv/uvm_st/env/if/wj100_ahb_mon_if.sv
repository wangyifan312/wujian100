interface wj100_ahb_mon_if;
  logic         clk;
  logic         rst_n;
  logic [1:0]   htrans;
  logic         hready;
  logic [31:0]  haddr;
  logic [31:0]  hwdata;
  logic [31:0]  hrdata;
  logic         hwrite;
endinterface
