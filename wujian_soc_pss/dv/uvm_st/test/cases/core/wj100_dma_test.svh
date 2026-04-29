class wj100_dma_test extends wj100_base_test;
  `uvm_component_utils(wj100_dma_test)

  function new(string name = "wj100_dma_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function string case_name();
    return "dma";
  endfunction

  virtual function void configure_case();
    enable_dma_checker();
    expect_min_dma_start_count(1);
    enable_default_sw_stage_sync();
  endfunction
endclass
