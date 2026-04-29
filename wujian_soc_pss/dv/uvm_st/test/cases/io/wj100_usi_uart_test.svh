class wj100_usi_uart_test extends wj100_base_test;
  `uvm_component_utils(wj100_usi_uart_test)

  function new(string name = "wj100_usi_uart_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void configure_case();
    enable_usi_uart_agent();
    enable_uart_checker();
    expect_min_uart_tx_count(1);
  endfunction

  virtual function string case_name();
    return "usi_uart";
  endfunction
endclass
