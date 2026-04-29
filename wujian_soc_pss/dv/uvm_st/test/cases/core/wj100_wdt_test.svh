class wj100_wdt_test extends wj100_base_test;
  `uvm_component_utils(wj100_wdt_test)

  function new(string name = "wj100_wdt_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function string case_name();
    return "wdt";
  endfunction
endclass
