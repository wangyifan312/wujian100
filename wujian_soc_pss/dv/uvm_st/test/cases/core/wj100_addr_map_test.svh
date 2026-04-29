class wj100_addr_map_test extends wj100_base_test;
  `uvm_component_utils(wj100_addr_map_test)

  function new(string name = "wj100_addr_map_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function string case_name();
    return "addr_map";
  endfunction
endclass
