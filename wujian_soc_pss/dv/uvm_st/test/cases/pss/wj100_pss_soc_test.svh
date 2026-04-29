class wj100_pss_soc_test extends wj100_base_test;
  `uvm_component_utils(wj100_pss_soc_test)

  function new(string name = "wj100_pss_soc_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void configure_case();
    enable_usi_uart_agent();
    enable_uart_checker();
    enable_timer_checker();
    enable_dma_checker();
    enable_default_sw_stage_sync();
    expect_min_uart_tx_count(1);
    expect_min_timer_start_count(1);
  endfunction

  virtual function string case_name();
    return "pss_soc";
  endfunction
endclass
