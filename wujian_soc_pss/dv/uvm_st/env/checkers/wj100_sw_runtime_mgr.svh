class wj100_sw_runtime_mgr extends uvm_component;
  `uvm_component_utils(wj100_sw_runtime_mgr)

  wj100_env_cfg cfg;
  uvm_analysis_imp #(wj100_ahb_txn, wj100_sw_runtime_mgr) imp;

  wj100_sw_state_e state;
  string loaded_case_name;
  string loaded_pat_path;
  time   wait_timeout_ns;
  int unsigned start_count;
  int unsigned stage_count;
  int unsigned done_count;
  int unsigned signature_count;
  int unsigned op_count;
  int unsigned arg0_count;
  int unsigned arg1_count;
  int unsigned pass_mark_count;
  int unsigned fail_mark_count;
  bit [31:0] last_op;
  bit [31:0] last_arg0;
  bit [31:0] last_arg1;
  bit [31:0] last_stage_value;
  bit [31:0] last_signature_value;
  bit [7:0]  sig_uart_tx_count;
  bit [7:0]  sig_timer_poll_count;
  bit [7:0]  sig_dma_memcpy_count;
  bit [7:0]  sig_mem_write_count;

  function new(string name = "wj100_sw_runtime_mgr", uvm_component parent = null);
    super.new(name, parent);
    imp = new("imp", this);
    state = WJ100_SW_IDLE;
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(wj100_env_cfg)::get(this, "", "cfg", cfg)) begin
      `uvm_fatal("SWRT_NOCFG", "wj100_sw_runtime_mgr cannot get env cfg")
    end
  endfunction

  function string state_name();
    case (state)
      WJ100_SW_IDLE:         return "IDLE";
      WJ100_SW_IMAGE_READY:  return "IMAGE_READY";
      WJ100_SW_WAITING:      return "WAITING";
      WJ100_SW_STARTED:      return "STARTED";
      WJ100_SW_STAGE_ACTIVE: return "STAGE_ACTIVE";
      WJ100_SW_DONE:         return "DONE";
      WJ100_SW_PASS:         return "PASS";
      WJ100_SW_FAIL:         return "FAIL";
      default:               return "UNKNOWN";
    endcase
  endfunction

  function string stage_name(bit [31:0] value);
    case (value)
      32'h0000_0001: return "BOOT";
      32'h0000_0002: return "UART_CONFIG";
      32'h0000_0003: return "TIMER_PREP";
      32'h0000_ffff: return "FINALIZE";
      32'h0000_fffe: return "FAIL";
      default: begin
        if ((value & 32'h0000_ff00) == 32'h0000_0100) begin
          return $sformatf("ACTION(op=0x%02x)", value[7:0]);
        end
        return $sformatf("STAGE_0x%08x", value);
      end
    endcase
  endfunction

  function void note_image_loaded(string case_name, string pat_path);
    loaded_case_name = case_name;
    loaded_pat_path  = pat_path;
    state = WJ100_SW_IMAGE_READY;
    `uvm_info("SW_RT",
              $sformatf("Software image prepared case=%s pat=%s",
                        loaded_case_name, loaded_pat_path),
              UVM_LOW)
  endfunction

  function void note_wait_for_completion(time timeout_ns);
    wait_timeout_ns = timeout_ns;
    if (state == WJ100_SW_IMAGE_READY || state == WJ100_SW_IDLE) begin
      state = WJ100_SW_WAITING;
    end
    `uvm_info("SW_RT",
              $sformatf("Software runtime wait armed timeout=%0t ns", wait_timeout_ns),
              UVM_LOW)
  endfunction

  function void write(wj100_ahb_txn txn);
    if (!txn.write) begin
      if (cfg.enable_sw_stage_sync && (txn.addr == cfg.sw_done_addr)) begin
        done_count++;
        state = WJ100_SW_DONE;
      end
    end

    if (txn.addr == WJ100_END_MARK_ADDR) begin
      case (txn.data)
        32'h0000_2002: begin
          pass_mark_count++;
          if (pass_mark_count >= 2) state = WJ100_SW_PASS;
        end
        32'h0000_1001: begin
          fail_mark_count++;
          if (fail_mark_count >= 2) state = WJ100_SW_FAIL;
        end
        default: begin end
      endcase
      return;
    end

    if (!cfg.enable_sw_stage_sync || !txn.write) begin
      return;
    end

    if (txn.addr == cfg.sw_start_addr) begin
      start_count++;
      state = WJ100_SW_STARTED;
      `uvm_info("SW_RT",
                $sformatf("Software TEST_START observed value=0x%08x count=%0d",
                          txn.data, start_count),
                UVM_MEDIUM)
    end
    else if (txn.addr == cfg.sw_stage_addr) begin
      stage_count++;
      last_stage_value = txn.data;
      state = WJ100_SW_STAGE_ACTIVE;
      `uvm_info("SW_RT",
                $sformatf("Software TEST_STAGE observed value=0x%08x (%s) count=%0d op=0x%08x arg0=0x%08x arg1=0x%08x",
                          last_stage_value, stage_name(last_stage_value), stage_count,
                          last_op, last_arg0, last_arg1),
                UVM_MEDIUM)
    end
    else if (txn.addr == cfg.sw_done_addr) begin
      done_count++;
      state = WJ100_SW_DONE;
      `uvm_info("SW_RT",
                $sformatf("Software TEST_DONE observed value=0x%08x count=%0d",
                          txn.data, done_count),
                UVM_MEDIUM)
    end
    else if (txn.addr == cfg.sw_signature_addr) begin
      signature_count++;
      last_signature_value = txn.data;
      sig_uart_tx_count = txn.data[31:24];
      sig_timer_poll_count = txn.data[23:16];
      sig_dma_memcpy_count = txn.data[15:8];
      sig_mem_write_count = txn.data[7:0];
      `uvm_info("SW_RT",
                $sformatf("Software TEST_SIGNATURE observed value=0x%08x count=%0d",
                          last_signature_value, signature_count),
                UVM_MEDIUM)
    end
    else if (txn.addr == cfg.sw_op_addr) begin
      op_count++;
      last_op = txn.data;
      `uvm_info("SW_RT",
                $sformatf("SW op = 0x%08x", txn.data),
                UVM_MEDIUM)
    end
    else if (txn.addr == cfg.sw_arg0_addr) begin
      arg0_count++;
      last_arg0 = txn.data;
      `uvm_info("SW_RT",
                $sformatf("SW arg0 = 0x%08x", txn.data),
                UVM_MEDIUM)
    end
    else if (txn.addr == cfg.sw_arg1_addr) begin
      arg1_count++;
      last_arg1 = txn.data;
      `uvm_info("SW_RT",
                $sformatf("SW arg1 = 0x%08x", txn.data),
                UVM_MEDIUM)
    end
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("SW_RUNTIME_SUMMARY",
              $sformatf("state=%s start=%0d stage=%0d done=%0d signature=%0d op=%0d arg0=%0d arg1=%0d pass_mark=%0d fail_mark=%0d last_stage=0x%08x (%s) last_sig=0x%08x last_op=0x%08x last_arg0=0x%08x last_arg1=0x%08x",
                        state_name(),
                        start_count,
                        stage_count,
                        done_count,
                        signature_count,
                        op_count,
                        arg0_count,
                        arg1_count,
                        pass_mark_count,
                        fail_mark_count,
                        last_stage_value,
                        stage_name(last_stage_value),
                        last_signature_value,
                        last_op,
                        last_arg0,
                        last_arg1),
              UVM_LOW)
    `uvm_info("PSS_SIGNATURE",
              $sformatf("signature=0x%08x uart_tx=%0d timer=%0d dma=%0d mem_wr=%0d",
                        last_signature_value,
                        sig_uart_tx_count,
                        sig_timer_poll_count,
                        sig_dma_memcpy_count,
                        sig_mem_write_count),
              UVM_LOW)
  endfunction
endclass
