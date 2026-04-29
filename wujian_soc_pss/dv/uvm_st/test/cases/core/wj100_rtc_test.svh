class wj100_rtc_test extends wj100_base_test;
  `uvm_component_utils(wj100_rtc_test)

  function new(string name = "wj100_rtc_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function string case_name();
    return "rtc";
  endfunction
endclass
