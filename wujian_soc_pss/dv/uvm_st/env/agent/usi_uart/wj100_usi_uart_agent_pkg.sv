package wj100_usi_uart_agent_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  class wj100_usi_uart_line_evt extends uvm_sequence_item;
    time sample_time;
    bit  tx_level;
    bit  rx_level;

    `uvm_object_utils_begin(wj100_usi_uart_line_evt)
      `uvm_field_int(sample_time, UVM_DEFAULT)
      `uvm_field_int(tx_level,    UVM_DEFAULT)
      `uvm_field_int(rx_level,    UVM_DEFAULT)
    `uvm_object_utils_end

    function new(string name = "wj100_usi_uart_line_evt");
      super.new(name);
    endfunction
  endclass

  class wj100_usi_uart_agent_cfg extends uvm_object;
    `uvm_object_utils(wj100_usi_uart_agent_cfg)

    uvm_active_passive_enum is_active;
    bit enable_loopback;

    function new(string name = "wj100_usi_uart_agent_cfg");
      super.new(name);
      is_active = UVM_ACTIVE;
      enable_loopback = 1'b1;
    endfunction
  endclass

  class wj100_usi_uart_driver extends uvm_component;
    `uvm_component_utils(wj100_usi_uart_driver)

    virtual wj100_usi_uart_if vif;
    wj100_usi_uart_agent_cfg  cfg;

    function new(string name = "wj100_usi_uart_driver", uvm_component parent = null);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      if (!uvm_config_db#(virtual wj100_usi_uart_if)::get(this, "", "vif", vif)) begin
        `uvm_fatal("USI_UART_NOVIF", "wj100_usi_uart_driver cannot get virtual interface")
      end

      if (!uvm_config_db#(wj100_usi_uart_agent_cfg)::get(this, "", "cfg", cfg)) begin
        `uvm_fatal("USI_UART_NOCFG", "wj100_usi_uart_driver cannot get agent cfg")
      end
    endfunction

    task run_phase(uvm_phase phase);
      if (!cfg.enable_loopback) begin
        return;
      end

      vif.enable_loopback();
      vif.wait_loopback_started();
      `uvm_info("USI_UART_DRV", "USI UART loopback enabled", UVM_LOW)
    endtask
  endclass

  class wj100_usi_uart_monitor extends uvm_component;
    `uvm_component_utils(wj100_usi_uart_monitor)

    virtual wj100_usi_uart_if vif;
    uvm_analysis_port #(wj100_usi_uart_line_evt) ap;
    int unsigned edge_count;

    function new(string name = "wj100_usi_uart_monitor", uvm_component parent = null);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      if (!uvm_config_db#(virtual wj100_usi_uart_if)::get(this, "", "vif", vif)) begin
        `uvm_fatal("USI_UART_NOVIF", "wj100_usi_uart_monitor cannot get virtual interface")
      end
    endfunction

    task run_phase(uvm_phase phase);
      wj100_usi_uart_line_evt evt;

      wait (vif.loopback_enable == 1'b1);
      vif.wait_loopback_started();

      forever begin
        @(vif.tx_src_pad or vif.rx_sink_pad);
        evt = wj100_usi_uart_line_evt::type_id::create("evt");
        evt.sample_time = $time;
        evt.tx_level = vif.tx_src_pad;
        evt.rx_level = vif.rx_sink_pad;
        edge_count++;
        ap.write(evt);
      end
    endtask
  endclass

  class wj100_usi_uart_agent extends uvm_agent;
    `uvm_component_utils(wj100_usi_uart_agent)

    wj100_usi_uart_agent_cfg cfg;
    wj100_usi_uart_driver    drv;
    wj100_usi_uart_monitor   mon;

    function new(string name = "wj100_usi_uart_agent", uvm_component parent = null);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      if (!uvm_config_db#(wj100_usi_uart_agent_cfg)::get(this, "", "cfg", cfg)) begin
        `uvm_fatal("USI_UART_NOCFG", "wj100_usi_uart_agent cannot get agent cfg")
      end

      mon = wj100_usi_uart_monitor::type_id::create("mon", this);

      if (cfg.is_active == UVM_ACTIVE) begin
        drv = wj100_usi_uart_driver::type_id::create("drv", this);
      end
    endfunction
  endclass

endpackage
