class wj100_bus_cov extends uvm_component;
  `uvm_component_utils(wj100_bus_cov)

  uvm_analysis_imp #(wj100_ahb_txn, wj100_bus_cov) imp;
  wj100_bus_kind_e cov_kind;
  bit cov_write;
  int unsigned sample_count;

  covergroup bus_cg;
    option.per_instance = 1;
    cp_kind: coverpoint cov_kind;
    cp_write: coverpoint cov_write;
    kind_x_write: cross cp_kind, cp_write;
  endgroup

  function new(string name = "wj100_bus_cov", uvm_component parent = null);
    super.new(name, parent);
    imp = new("imp", this);
    bus_cg = new();
  endfunction

  function wj100_bus_kind_e classify(bit [31:0] addr);
    if (addr == WJ100_END_MARK_ADDR) begin
      return WJ100_BUS_END_MARK;
    end
    if ((addr & 32'hffff_ff00) == WJ100_UART0_BASE) begin
      return WJ100_BUS_UART0;
    end
    if ((addr & 32'hffff_ff00) == WJ100_UART1_BASE) begin
      return WJ100_BUS_UART1;
    end
    if ((addr & 32'hffff_ff00) == WJ100_TIMER1_BASE) begin
      return WJ100_BUS_TIMER1;
    end
    if ((addr & 32'hffff_ff00) == WJ100_GPIO_BASE) begin
      return WJ100_BUS_GPIO;
    end
    if ((addr & 32'hffff_fc00) == WJ100_DMAC0_BASE) begin
      return WJ100_BUS_DMAC0;
    end
    return WJ100_BUS_OTHER;
  endfunction

  function void write(wj100_ahb_txn txn);
    cov_kind = classify(txn.addr);
    cov_write = txn.write;
    sample_count++;
    bus_cg.sample();
  endfunction
endclass
