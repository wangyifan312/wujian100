class wj100_timer_test extends wj100_base_test;
  `uvm_component_utils(wj100_timer_test)

  function new(string name = "wj100_timer_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void configure_case();
    expect_min_timer_start_count(1);
    enable_timer_checker();
    enable_default_sw_stage_sync();
  endfunction

  virtual function string case_name();
    return "timer";
  endfunction
endclass
