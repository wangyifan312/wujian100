class wj100_uart_checker extends uvm_component;
  `uvm_component_utils(wj100_uart_checker)

  wj100_env_cfg cfg;
  uvm_analysis_imp_ahb #(wj100_ahb_txn, wj100_uart_checker) ahb_imp;
  uvm_analysis_imp_uartline #(wj100_usi_uart_line_evt, wj100_uart_checker) line_imp;

  byte unsigned exp_rx_q[$];
  int unsigned  tx_count;
  int unsigned  rx_count;
  int unsigned  line_evt_count;

  function new(string name = "wj100_uart_checker", uvm_component parent = null);
    super.new(name, parent);
    ahb_imp = new("ahb_imp", this);
    line_imp = new("line_imp", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(wj100_env_cfg)::get(this, "", "cfg", cfg)) begin
      `uvm_fatal("UART_NOCFG", "wj100_uart_checker cannot get env cfg")
    end
  endfunction

  function void write_ahb(wj100_ahb_txn txn);
    if (txn.write && (txn.addr == (WJ100_UART0_BASE + WJ100_USI_FIFO))) begin
      exp_rx_q.push_back(txn.data[7:0]);
      tx_count++;
      `uvm_info("UART_CHK",
                $sformatf("TX FIFO write payload=0x%02x", txn.data[7:0]),
                UVM_HIGH)
    end
    else if (!txn.write && (txn.addr == (WJ100_UART1_BASE + WJ100_USI_FIFO))) begin
      byte unsigned observed;
      observed = txn.data[7:0];
      rx_count++;
      `uvm_info("UART_CHK",
                $sformatf("RX FIFO read payload=0x%02x", observed),
                UVM_HIGH)
      if (exp_rx_q.size() == 0) begin
        `uvm_error("UART_CHK",
                   $sformatf("Unexpected RX byte 0x%02x with empty expectation queue", observed))
      end
      else begin
        byte unsigned expected;
        expected = exp_rx_q.pop_front();
        if (observed !== expected) begin
          `uvm_error("UART_CHK",
                     $sformatf("RX mismatch observed=0x%02x expected=0x%02x", observed, expected))
        end
      end
    end
  endfunction

  function void write_uartline(wj100_usi_uart_line_evt evt);
    line_evt_count++;
  endfunction

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (tx_count < cfg.min_uart_tx_count) begin
      `uvm_error("UART_CHK",
                 $sformatf("UART TX activity below expectation tx=%0d min=%0d",
                           tx_count, cfg.min_uart_tx_count))
    end
    if (tx_count > 0 && line_evt_count == 0) begin
      `uvm_error("UART_CHK", "Observed UART TX traffic on bus without any line activity")
    end
    if (exp_rx_q.size() != 0) begin
      `uvm_error("UART_CHK",
                 $sformatf("Unmatched UART expectation queue depth=%0d", exp_rx_q.size()))
    end
    if (tx_count != rx_count) begin
      `uvm_error("UART_CHK",
                 $sformatf("UART TX/RX count mismatch tx=%0d rx=%0d", tx_count, rx_count))
    end
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("UART_CHK_SUMMARY",
              $sformatf("tx=%0d rx=%0d line_evt=%0d pending_q=%0d",
                        tx_count, rx_count, line_evt_count, exp_rx_q.size()),
              UVM_LOW)
  endfunction
endclass

class wj100_timer_checker extends uvm_component;
  `uvm_component_utils(wj100_timer_checker)

  wj100_env_cfg cfg;
  uvm_analysis_imp #(wj100_ahb_txn, wj100_timer_checker) imp;

  bit [31:0] last_load;
  bit        load_valid;
  bit        op_active;
  bit        op_done_wait_eoi;
  bit        allow_preclear_eoi;
  int unsigned start_count;
  int unsigned done_count;
  int unsigned eoi_count;
  int unsigned disable_count;

  function new(string name = "wj100_timer_checker", uvm_component parent = null);
    super.new(name, parent);
    imp = new("imp", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(wj100_env_cfg)::get(this, "", "cfg", cfg)) begin
      `uvm_fatal("TIMER_NOCFG", "wj100_timer_checker cannot get env cfg")
    end
  endfunction

  function void write(wj100_ahb_txn txn);
    if ((txn.addr & 32'hffff_ff00) != WJ100_TIMER1_BASE) begin
      return;
    end

    case (txn.addr - WJ100_TIMER1_BASE)
      WJ100_TIMER_LOAD: if (txn.write) begin
        last_load = txn.data;
        load_valid = 1'b1;
      end

      WJ100_TIMER_CTRL: begin
        if (txn.write && txn.data == 32'h0000_0002) begin
          disable_count++;
          allow_preclear_eoi = 1'b1;
        end
        else if (txn.write && txn.data == 32'h0000_0003) begin
          if (!load_valid) begin
            `uvm_error("TIMER_CHK", "Timer enabled without a preceding LOAD write")
          end
          start_count++;
          op_active = 1'b1;
          op_done_wait_eoi = 1'b0;
          allow_preclear_eoi = 1'b0;
          load_valid = 1'b0;
          `uvm_info("TIMER_CHK",
                    $sformatf("Timer start observed load=%0d", last_load),
                    UVM_HIGH)
        end
      end

      WJ100_TIMER_STAT: begin
        if (!txn.write && op_active && (txn.data != 32'h0)) begin
          done_count++;
          op_active = 1'b0;
          op_done_wait_eoi = 1'b1;
        end
      end

      WJ100_TIMER_EOI: begin
        if (!txn.write) begin
          if (allow_preclear_eoi && !op_done_wait_eoi && !op_active) begin
            allow_preclear_eoi = 1'b0;
          end
          else if (!op_done_wait_eoi) begin
            `uvm_error("TIMER_CHK", "Timer EOI observed without a completed timer operation")
          end
          else begin
            eoi_count++;
            op_done_wait_eoi = 1'b0;
          end
        end
      end
    endcase
  endfunction

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (start_count < cfg.min_timer_start_count) begin
      `uvm_error("TIMER_CHK",
                 $sformatf("Timer activity below expectation start=%0d min=%0d",
                           start_count, cfg.min_timer_start_count))
    end
    if (start_count != done_count) begin
      `uvm_error("TIMER_CHK",
                 $sformatf("Timer start/done mismatch start=%0d done=%0d", start_count, done_count))
    end
    if (done_count != eoi_count) begin
      `uvm_error("TIMER_CHK",
                 $sformatf("Timer done/eoi mismatch done=%0d eoi=%0d", done_count, eoi_count))
    end
    if (op_active || op_done_wait_eoi) begin
      `uvm_error("TIMER_CHK", "Timer checker ended with an unfinished operation")
    end
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("TIMER_CHK_SUMMARY",
              $sformatf("disable=%0d start=%0d done=%0d eoi=%0d",
                        disable_count, start_count, done_count, eoi_count),
              UVM_LOW)
  endfunction
endclass

class wj100_gpio_checker extends uvm_component;
  `uvm_component_utils(wj100_gpio_checker)

  wj100_env_cfg cfg;
  virtual wj100_gpio_mon_if gpio_vif;
  uvm_analysis_imp #(wj100_ahb_txn, wj100_gpio_checker) imp;

  bit [31:0] expected_output;
  bit        expect_output_valid;
  int unsigned ext_read_count;
  int unsigned output_match_count;

  function new(string name = "wj100_gpio_checker", uvm_component parent = null);
    super.new(name, parent);
    imp = new("imp", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(wj100_env_cfg)::get(this, "", "cfg", cfg)) begin
      `uvm_fatal("GPIO_NOCFG", "wj100_gpio_checker cannot get env cfg")
    end
    if (!uvm_config_db#(virtual wj100_gpio_mon_if)::get(this, "", "gpio_vif", gpio_vif)) begin
      `uvm_fatal("GPIO_NOVIF", "wj100_gpio_checker cannot get GPIO monitor interface")
    end
  endfunction

  function void write(wj100_ahb_txn txn);
    if ((txn.addr & 32'hffff_ff00) != WJ100_GPIO_BASE) begin
      return;
    end

    case (txn.addr - WJ100_GPIO_BASE)
      WJ100_GPIO_DATA: begin
        if (txn.write && (gpio_vif.gpio_ddr == 32'hffff_ffff)) begin
          expected_output = txn.data;
          expect_output_valid = 1'b1;
        end
      end

      WJ100_GPIO_EXT: begin
        if (!txn.write && (gpio_vif.gpio_ddr == 32'h0000_0000)) begin
          ext_read_count++;
          if (txn.data !== gpio_vif.gpio_ext_porta) begin
            `uvm_error("GPIO_CHK",
                       $sformatf("GPIO input read mismatch observed=0x%08x ext_porta=0x%08x",
                                 txn.data, gpio_vif.gpio_ext_porta))
          end
        end
      end
    endcase
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(posedge gpio_vif.clk);
      if (!gpio_vif.rst_n) begin
        expect_output_valid = 1'b0;
        continue;
      end

      if (expect_output_valid &&
          (gpio_vif.gpio_ddr == 32'hffff_ffff) &&
          (gpio_vif.gpio_pads == expected_output)) begin
        output_match_count++;
        expect_output_valid = 1'b0;
        `uvm_info("GPIO_CHK",
                  $sformatf("GPIO output match observed 0x%08x", gpio_vif.gpio_pads),
                  UVM_HIGH)
      end
    end
  endtask

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (ext_read_count < cfg.min_gpio_input_reads) begin
      `uvm_error("GPIO_CHK",
                 $sformatf("GPIO input activity below expectation reads=%0d min=%0d",
                           ext_read_count, cfg.min_gpio_input_reads))
    end
    if (output_match_count < cfg.min_gpio_output_matches) begin
      `uvm_error("GPIO_CHK",
                 $sformatf("GPIO output activity below expectation matches=%0d min=%0d",
                           output_match_count, cfg.min_gpio_output_matches))
    end
    if (expect_output_valid) begin
      `uvm_error("GPIO_CHK", "Pending GPIO output expectation was never observed on pads")
    end
    if (ext_read_count == 0 && output_match_count == 0) begin
      `uvm_warning("GPIO_CHK", "GPIO checker enabled but no GPIO input/output activity was observed")
    end
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("GPIO_CHK_SUMMARY",
              $sformatf("input_reads=%0d output_matches=%0d pending_output=%0d",
                        ext_read_count, output_match_count, expect_output_valid),
              UVM_LOW)
  endfunction
endclass
