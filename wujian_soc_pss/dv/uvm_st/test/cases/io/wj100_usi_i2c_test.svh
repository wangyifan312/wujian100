class wj100_usi_i2c_test extends wj100_base_test;
  `uvm_component_utils(wj100_usi_i2c_test)

  function new(string name = "wj100_usi_i2c_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void configure_case();
    enable_usi_i2c_helper();
  endfunction

  virtual function string case_name();
    return "usi_i2c";
  endfunction
endclass
