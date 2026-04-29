class wj100_gpio_test extends wj100_base_test;
  `uvm_component_utils(wj100_gpio_test)

  function new(string name = "wj100_gpio_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void configure_case();
    enable_gpio_helper();
    enable_gpio_checker();
    expect_min_gpio_input_reads(1);
    expect_min_gpio_output_matches(1);
    enable_default_sw_stage_sync();
  endfunction

  virtual function string case_name();
    return "gpio";
  endfunction
endclass
