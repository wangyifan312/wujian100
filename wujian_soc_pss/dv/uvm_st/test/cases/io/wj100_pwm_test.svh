class wj100_pwm_test extends wj100_base_test;
  `uvm_component_utils(wj100_pwm_test)

  function new(string name = "wj100_pwm_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void configure_case();
    enable_pwm_helper();
  endfunction

  virtual function string case_name();
    return "pwm";
  endfunction
endclass
