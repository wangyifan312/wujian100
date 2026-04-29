class wj100_soc_env extends uvm_env;
  `uvm_component_utils(wj100_soc_env)

  wj100_env_cfg        cfg;
  wj100_soc_monitor    mon;
  wj100_soc_scoreboard scb;
  wj100_usi_uart_agent usi_uart_agent;
  wj100_uart_checker   uart_chk;
  wj100_timer_checker  timer_chk;
  wj100_gpio_checker   gpio_chk;
  wj100_dma_checker    dma_chk;
  wj100_sw_runtime_mgr sw_rt_mgr;
  wj100_bus_cov        bus_cov;
  wj100_soc_monitor    dma_mon;

  function new(string name = "wj100_soc_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    if (!uvm_config_db#(wj100_env_cfg)::get(this, "", "cfg", cfg)) begin
      cfg = wj100_env_cfg::type_id::create("cfg");
    end

    uvm_config_db#(wj100_env_cfg)::set(this, "*", "cfg", cfg);

    mon = wj100_soc_monitor::type_id::create("mon", this);
    scb = wj100_soc_scoreboard::type_id::create("scb", this);

    if (cfg.enable_sw_runtime_mgr) begin
      sw_rt_mgr = wj100_sw_runtime_mgr::type_id::create("sw_rt_mgr", this);
    end

    if (cfg.enable_dma_checker) begin
      uvm_config_db#(string)::set(this, "dma_mon", "vif_key", "dma_vif");
      dma_mon = wj100_soc_monitor::type_id::create("dma_mon", this);
    end

    if (cfg.enable_usi_uart_agent) begin
      uvm_config_db#(wj100_usi_uart_agent_cfg)::set(this, "usi_uart_agent*", "cfg", cfg.usi_uart_cfg);
      usi_uart_agent = wj100_usi_uart_agent::type_id::create("usi_uart_agent", this);
    end

    if (cfg.enable_uart_checker) begin
      uart_chk = wj100_uart_checker::type_id::create("uart_chk", this);
    end

    if (cfg.enable_timer_checker) begin
      timer_chk = wj100_timer_checker::type_id::create("timer_chk", this);
    end

    if (cfg.enable_gpio_checker) begin
      gpio_chk = wj100_gpio_checker::type_id::create("gpio_chk", this);
    end

    if (cfg.enable_dma_checker) begin
      dma_chk = wj100_dma_checker::type_id::create("dma_chk", this);
    end

    if (cfg.enable_cov) begin
      bus_cov = wj100_bus_cov::type_id::create("bus_cov", this);
    end
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);

    mon.ap.connect(scb.imp);

    if (cfg.enable_sw_runtime_mgr && (sw_rt_mgr != null)) begin
      mon.ap.connect(sw_rt_mgr.imp);
    end

    if (cfg.enable_uart_checker && (uart_chk != null)) begin
      mon.ap.connect(uart_chk.ahb_imp);
    end

    if (cfg.enable_timer_checker && (timer_chk != null)) begin
      mon.ap.connect(timer_chk.imp);
    end

    if (cfg.enable_gpio_checker && (gpio_chk != null)) begin
      mon.ap.connect(gpio_chk.imp);
    end

    if (cfg.enable_dma_checker && (dma_chk != null)) begin
      mon.ap.connect(dma_chk.cfg_imp);
      if (dma_mon != null) begin
        dma_mon.ap.connect(dma_chk.mst_imp);
      end
    end

    if (cfg.enable_cov && (bus_cov != null)) begin
      mon.ap.connect(bus_cov.imp);
    end

    if (cfg.enable_uart_checker && (uart_chk != null) &&
        cfg.enable_usi_uart_agent && (usi_uart_agent != null)) begin
      usi_uart_agent.mon.ap.connect(uart_chk.line_imp);
    end
  endfunction
endclass
