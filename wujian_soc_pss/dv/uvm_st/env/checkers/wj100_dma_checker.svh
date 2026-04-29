class wj100_dma_checker extends uvm_component;
  `uvm_component_utils(wj100_dma_checker)

  wj100_env_cfg cfg;
  uvm_analysis_imp_dma_cfg #(wj100_ahb_txn, wj100_dma_checker) cfg_imp;
  uvm_analysis_imp_dma_mst #(wj100_ahb_txn, wj100_dma_checker) mst_imp;

  bit [31:0] sar;
  bit [31:0] dar;
  bit [31:0] chctrla;
  bit [31:0] chctrlb;
  bit        sar_valid;
  bit        dar_valid;
  bit        chctrla_valid;
  bit        chctrlb_valid;
  bit        chen_enabled;
  bit        global_enable_seen;
  bit        op_active;
  bit        op_done_seen;
  bit [31:0] expected_len_bytes;
  bit [31:0] src_lo;
  bit [31:0] src_hi;
  bit [31:0] dst_lo;
  bit [31:0] dst_hi;
  int unsigned start_count;
  int unsigned done_count;
  int unsigned stop_count;
  int unsigned master_read_count;
  int unsigned master_write_count;
  int unsigned op_master_reads;
  int unsigned op_master_writes;

  function new(string name = "wj100_dma_checker", uvm_component parent = null);
    super.new(name, parent);
    cfg_imp = new("cfg_imp", this);
    mst_imp = new("mst_imp", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(wj100_env_cfg)::get(this, "", "cfg", cfg)) begin
      `uvm_fatal("DMA_NOCFG", "wj100_dma_checker cannot get env cfg")
    end
  endfunction

  function bit is_dmac_reg_addr(bit [31:0] addr);
    return (((addr >= WJ100_DMAC0_BASE) && (addr < (WJ100_DMAC0_BASE + WJ100_DMAC_CH_STRIDE))) ||
            (addr == (WJ100_DMAC0_BASE + WJ100_DMAC_DMACCFG)));
  endfunction

  function bit addr_in_range(bit [31:0] addr, bit [31:0] lo, bit [31:0] hi);
    return (addr >= lo) && (addr <= hi);
  endfunction

  function bit [31:0] dma_len_bytes(bit [31:0] ctrla);
    return ((ctrla >> 12) & 32'hfff) + 1;
  endfunction

  function void start_dma_op();
    if (!sar_valid || !dar_valid || !chctrla_valid || !chctrlb_valid) begin
      `uvm_error("DMA_CHK", "DMA start observed without complete SAR/DAR/CTRLA/CTRLB configuration")
    end
    if (!chen_enabled) begin
      `uvm_error("DMA_CHK", "DMA software request observed before channel enable")
    end
    if (!global_enable_seen) begin
      `uvm_error("DMA_CHK", "DMA software request observed before DMAC global enable")
    end

    expected_len_bytes = dma_len_bytes(chctrla);
    src_lo = sar;
    src_hi = sar + expected_len_bytes - 1;
    dst_lo = dar;
    dst_hi = dar + expected_len_bytes - 1;

    start_count++;
    op_active = 1'b1;
    op_done_seen = 1'b0;
    op_master_reads = 0;
    op_master_writes = 0;

    `uvm_info("DMA_CHK",
              $sformatf("DMA start sar=0x%08x dar=0x%08x len=%0d ctrla=0x%08x ctrlb=0x%08x",
                        sar, dar, expected_len_bytes, chctrla, chctrlb),
              UVM_MEDIUM)
  endfunction

  function void finish_dma_op();
    done_count++;
    op_active = 1'b0;
    op_done_seen = 1'b1;
    if (op_master_reads == 0) begin
      `uvm_error("DMA_CHK", "DMA completed without any observed master read")
    end
    if (op_master_writes == 0) begin
      `uvm_error("DMA_CHK", "DMA completed without any observed master write")
    end
  endfunction

  function void write_dma_cfg(wj100_ahb_txn txn);
    bit [31:0] offset;
    if (!is_dmac_reg_addr(txn.addr)) begin
      return;
    end

    offset = txn.addr - WJ100_DMAC0_BASE;

    case (offset)
      WJ100_DMAC_SAR: if (txn.write) begin sar = txn.data; sar_valid = 1'b1; end
      WJ100_DMAC_DAR: if (txn.write) begin dar = txn.data; dar_valid = 1'b1; end
      WJ100_DMAC_CHCTRLA: if (txn.write) begin chctrla = txn.data; chctrla_valid = 1'b1; end
      WJ100_DMAC_CHCTRLB: if (txn.write) begin chctrlb = txn.data; chctrlb_valid = 1'b1; end
      WJ100_DMAC_CHEN: begin
        if (txn.write) begin
          if ((txn.data & 32'h1) != 0) begin
            chen_enabled = 1'b1;
          end else begin
            chen_enabled = 1'b0;
            stop_count++;
          end
        end
      end
      WJ100_DMAC_DMACCFG: begin
        if (txn.write && ((txn.data & 32'h1) != 0)) begin
          global_enable_seen = 1'b1;
        end
      end
      WJ100_DMAC_CHSREQ: begin
        if (txn.write && ((txn.data & 32'h1) != 0)) begin
          if (op_active) begin
            `uvm_error("DMA_CHK", "DMA software request observed while previous DMA op is still active")
          end
          start_dma_op();
        end
      end
      WJ100_DMAC_CHINTS: begin
        if (!txn.write && op_active && (txn.data == 32'h0000_000e)) begin
          finish_dma_op();
        end
      end
      default: begin end
    endcase
  endfunction

  function void write_dma_mst(wj100_ahb_txn txn);
    if (!op_active) begin
      return;
    end

    if (!txn.write) begin
      if (addr_in_range(txn.addr, src_lo, src_hi)) begin
        master_read_count++;
        op_master_reads++;
      end else begin
        `uvm_error("DMA_CHK",
                   $sformatf("DMA master read outside expected source range addr=0x%08x src=[0x%08x:0x%08x]",
                             txn.addr, src_lo, src_hi))
      end
    end else begin
      if (addr_in_range(txn.addr, dst_lo, dst_hi)) begin
        master_write_count++;
        op_master_writes++;
      end else begin
        `uvm_error("DMA_CHK",
                   $sformatf("DMA master write outside expected destination range addr=0x%08x dst=[0x%08x:0x%08x]",
                             txn.addr, dst_lo, dst_hi))
      end
    end
  endfunction

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (start_count < cfg.min_dma_start_count) begin
      `uvm_error("DMA_CHK",
                 $sformatf("DMA activity below expectation start=%0d min=%0d",
                           start_count, cfg.min_dma_start_count))
    end
    if (start_count != done_count) begin
      `uvm_error("DMA_CHK",
                 $sformatf("DMA start/done mismatch start=%0d done=%0d",
                           start_count, done_count))
    end
    if (op_active) begin
      `uvm_error("DMA_CHK", "DMA checker ended with an unfinished active transfer")
    end
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("DMA_CHK_SUMMARY",
              $sformatf("start=%0d done=%0d stop=%0d mst_rd=%0d mst_wr=%0d",
                        start_count, done_count, stop_count, master_read_count, master_write_count),
              UVM_LOW)
  endfunction
endclass
