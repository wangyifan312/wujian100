class wj100_had_soc_test extends wj100_base_test;
  `uvm_component_utils(wj100_had_soc_test)

  function new(string name = "wj100_had_soc_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function string case_name();
    return "had_soc";
  endfunction
endclass
