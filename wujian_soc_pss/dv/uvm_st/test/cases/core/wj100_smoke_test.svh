class wj100_smoke_test extends wj100_base_test;
  `uvm_component_utils(wj100_smoke_test)

  function new(string name = "wj100_smoke_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function string case_name();
    return "smoke";
  endfunction
endclass
