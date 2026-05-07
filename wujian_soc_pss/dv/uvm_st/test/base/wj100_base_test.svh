class wj100_base_test extends uvm_test;
  `uvm_component_utils(wj100_base_test)

  localparam int WJ100_SRAM_WORDS = 'h4000;
  localparam bit [31:0] WJ100_NOP = 32'h0000_0013;

  wj100_soc_env env;
  wj100_env_cfg env_cfg;
  virtual wj100_ctrl_if ctrl_vif;

  string test_pat;
  string default_test_pat;
  time timeout_ns;
  int timeout_arg;

  function new(string name = "wj100_base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    env_cfg = wj100_env_cfg::type_id::create("env_cfg");

    if (!uvm_config_db#(virtual wj100_ctrl_if)::get(this, "", "ctrl_vif", ctrl_vif)) begin
      `uvm_fatal("NOCTRL", "wj100_base_test cannot get control interface")
    end

    timeout_ns = 1_500_000_000;
    if ($value$plusargs("UVM_TIMEOUT_NS=%d", timeout_arg)) begin
      timeout_ns = timeout_arg;
    end

    default_test_pat = "../../wujian_soc_pss/dv/uvm_st/tests/minimal_pass/test.pat";
    if (!$value$plusargs("TEST_PAT=%s", test_pat)) begin
      test_pat = default_test_pat;
    end

    configure_case();
    uvm_config_db#(wj100_env_cfg)::set(this, "env", "cfg", env_cfg);
    env = wj100_soc_env::type_id::create("env", this);
  endfunction

  virtual function void configure_case();
  endfunction

  virtual function string case_name();
    return "base";
  endfunction

  protected function void enable_gpio_helper();
    ctrl_vif.enable_gpio_helper = 1'b1;
  endfunction

  protected function void enable_pwm_helper();
    ctrl_vif.enable_pwm_helper = 1'b1;
  endfunction

  protected function void enable_usi_uart_agent();
    env_cfg.enable_usi_uart_agent = 1'b1;
    env_cfg.usi_uart_cfg.enable_loopback = 1'b1;
  endfunction

  protected function void enable_uart_checker();
    env_cfg.enable_uart_checker = 1'b1;
  endfunction

  protected function void enable_timer_checker();
    env_cfg.enable_timer_checker = 1'b1;
  endfunction

  protected function void enable_gpio_checker();
    env_cfg.enable_gpio_checker = 1'b1;
  endfunction

  protected function void enable_dma_checker();
    env_cfg.enable_dma_checker = 1'b1;
  endfunction

  protected function void expect_min_uart_tx_count(int unsigned count);
    env_cfg.min_uart_tx_count = count;
  endfunction

  protected function void expect_min_timer_start_count(int unsigned count);
    env_cfg.min_timer_start_count = count;
  endfunction

  protected function void expect_min_gpio_input_reads(int unsigned count);
    env_cfg.min_gpio_input_reads = count;
  endfunction

  protected function void expect_min_gpio_output_matches(int unsigned count);
    env_cfg.min_gpio_output_matches = count;
  endfunction

  protected function void expect_min_dma_start_count(int unsigned count);
    env_cfg.min_dma_start_count = count;
  endfunction

  protected function void enable_basic_cov();
    env_cfg.enable_cov = 1'b1;
  endfunction

  protected function void enable_sw_stage_sync(bit [31:0] start_addr,
                                               bit [31:0] stage_addr,
                                               bit [31:0] done_addr,
                                               bit [31:0] signature_addr = 32'hffff_ffff,
                                               bit [31:0] op_addr = 32'h2000_7c70,
                                               bit [31:0] arg0_addr = 32'h2000_7c74,
                                               bit [31:0] arg1_addr = 32'h2000_7c78);
    env_cfg.enable_sw_stage_sync = 1'b1;
    env_cfg.sw_start_addr = start_addr;
    env_cfg.sw_stage_addr = stage_addr;
    env_cfg.sw_done_addr = done_addr;
    env_cfg.sw_signature_addr = signature_addr;
    env_cfg.sw_op_addr = op_addr;
    env_cfg.sw_arg0_addr = arg0_addr;
    env_cfg.sw_arg1_addr = arg1_addr;
  endfunction

  protected function void enable_default_sw_stage_sync();
    enable_sw_stage_sync(32'h2000_7c60,
                         32'h2000_7c64,
                         32'h2000_7c68,
                         32'h2000_7c6c);
  endfunction

  protected function void enable_usi_i2c_helper();
    ctrl_vif.enable_usi_i2c_helper = 1'b1;
  endfunction

  protected function void enable_usi_spi_helper();
    ctrl_vif.enable_usi_spi_helper = 1'b1;
  endfunction

  protected function void deposit_mem_byte(string path, byte unsigned value);
    uvm_hdl_data_t hdl_value;

    hdl_value = value;
    if (!uvm_hdl_deposit(path, hdl_value)) begin
      `uvm_fatal("HDLDEPOSIT", $sformatf("Cannot deposit path: %s", path))
    end
  endfunction

  protected function void deposit_isram_word(int unsigned word_idx, bit [31:0] word);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_isram_top.x_sms_sram.x_fpga_spram.x_fpga_byte3_spram.mem[%0d]", word_idx), word[7:0]);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_isram_top.x_sms_sram.x_fpga_spram.x_fpga_byte2_spram.mem[%0d]", word_idx), word[15:8]);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_isram_top.x_sms_sram.x_fpga_spram.x_fpga_byte1_spram.mem[%0d]", word_idx), word[23:16]);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_isram_top.x_sms_sram.x_fpga_spram.x_fpga_byte0_spram.mem[%0d]", word_idx), word[31:24]);
  endfunction

  protected function void deposit_dsram_word(int unsigned word_idx, bit [31:0] word);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_sms0_top.x_sms_sram.x_fpga_spram.x_fpga_byte3_spram.mem[%0d]", word_idx), word[7:0]);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_sms0_top.x_sms_sram.x_fpga_spram.x_fpga_byte2_spram.mem[%0d]", word_idx), word[15:8]);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_sms0_top.x_sms_sram.x_fpga_spram.x_fpga_byte1_spram.mem[%0d]", word_idx), word[23:16]);
    deposit_mem_byte($sformatf("wj100_uvm_top.x_wujian100_open_top.x_retu_top.x_smu_top.x_sms_top.x_sms0_top.x_sms_sram.x_fpga_spram.x_fpga_byte0_spram.mem[%0d]", word_idx), word[31:24]);
  endfunction

  protected task clear_dsram();
    int unsigned idx;
    for (idx = 0; idx < WJ100_SRAM_WORDS; idx++) begin
      deposit_dsram_word(idx, 32'h0000_0000);
    end
  endtask

  protected task init_isram();
    int unsigned idx;
    for (idx = 0; idx < WJ100_SRAM_WORDS; idx++) begin
      deposit_isram_word(idx, WJ100_NOP);
    end
  endtask

  protected task load_test_pat(string pat_path);
    int fd;
    int lineno;
    int rc;
    int unsigned word_addr;
    int unsigned word_data;
    int first_ch;
    int second_ch;
    string line;
    string trimmed;

    fd = $fopen(pat_path, "r");
    if (fd == 0) begin
      `uvm_fatal("TESTPAT", $sformatf("Cannot open test.pat: %s", pat_path))
    end

    lineno = 0;
    word_addr = 0;

    while (!$feof(fd)) begin
      void'($fgets(line, fd));
      lineno++;
      trimmed = line.toupper();

      if (trimmed.len() == 0) continue;
      first_ch = trimmed.getc(0);
      if ((first_ch == 0) || (first_ch == 32) || (first_ch == 9) ||
          (first_ch == 10) || (first_ch == 13)) continue;
      if (first_ch == 35) continue;

      if (trimmed.len() >= 2) second_ch = trimmed.getc(1);
      else second_ch = 0;

      if ((first_ch == 47) && (second_ch == 47)) continue;

      if (first_ch == 64) begin
        rc = $sscanf(trimmed, "@%h %h", word_addr, word_data);
        if (rc != 2) begin
          `uvm_fatal("TESTPAT", $sformatf("Bad test.pat line %0d: %s", lineno, line))
        end
        if (word_addr >= WJ100_SRAM_WORDS) begin
          `uvm_fatal("TESTPAT",
                     $sformatf("Word address 0x%0h out of ISRAM range at line %0d", word_addr, lineno))
        end
        deposit_isram_word(word_addr, word_data[31:0]);
        word_addr++;
      end
      else begin
        rc = $sscanf(trimmed, "%h", word_data);
        if (rc != 1) begin
          `uvm_fatal("TESTPAT", $sformatf("Bad raw-data line %0d: %s", lineno, line))
        end
        if (word_addr >= WJ100_SRAM_WORDS) begin
          `uvm_fatal("TESTPAT",
                     $sformatf("Sequential word address 0x%0h out of ISRAM range at line %0d", word_addr, lineno))
        end
        deposit_isram_word(word_addr, word_data[31:0]);
        word_addr++;
      end
    end

    $fclose(fd);
  endtask

  protected task prepare_software_image();
    `uvm_info("BASE_TEST",
              $sformatf("Load software image for case=%s from %s", case_name(), test_pat),
              UVM_LOW)
    init_isram();
    clear_dsram();
    load_test_pat(test_pat);
  endtask

  protected function void report_helper_config();
    `uvm_info("BASE_TEST",
              $sformatf("helpers gpio=%0d pwm=%0d usi_uart_agent=%0d usi_i2c=%0d usi_spi=%0d",
                        ctrl_vif.enable_gpio_helper,
                        ctrl_vif.enable_pwm_helper,
                        env_cfg.enable_usi_uart_agent,
                        ctrl_vif.enable_usi_i2c_helper,
                        ctrl_vif.enable_usi_spi_helper),
              UVM_LOW)
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);

    report_helper_config();
    prepare_software_image();
    if (env.sw_rt_mgr != null) begin
      env.sw_rt_mgr.note_image_loaded(case_name(), test_pat);
    end

    `uvm_info("BASE_TEST",
              $sformatf("Waiting for SoC completion, timeout=%0t ns", timeout_ns),
              UVM_LOW)
    if (env.sw_rt_mgr != null) begin
      env.sw_rt_mgr.note_wait_for_completion(timeout_ns);
    end

    fork
      begin
        env.scb.done_ev.wait_trigger();
      end
      begin
        #timeout_ns;
        `uvm_fatal("TIMEOUT",
                   $sformatf("Timeout waiting for completion after %0t ns", timeout_ns))
      end
    join_any
    disable fork;

    case (env.scb.result)
      WJ100_PASS: `uvm_info("BASE_TEST", "SoC software reported PASS", UVM_LOW)
      WJ100_FAIL: `uvm_fatal("BASE_TEST", "SoC software reported FAIL")
      default:    `uvm_fatal("BASE_TEST", "Scoreboard finished without a final result")
    endcase

    if (uvm_report_server::get_server().get_severity_count(UVM_ERROR) != 0) begin
      `uvm_fatal("BASE_TEST",
                 $sformatf("UVM environment reported %0d error(s)",
                           uvm_report_server::get_server().get_severity_count(UVM_ERROR)))
    end

    phase.drop_objection(this);
  endtask
endclass
