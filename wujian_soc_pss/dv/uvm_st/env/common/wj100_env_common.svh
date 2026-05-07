localparam bit [31:0] WJ100_END_MARK_ADDR = 32'h2000_7c50;
localparam bit [31:0] WJ100_SW_SYNC_START_ADDR = 32'h2000_7c60;
localparam bit [31:0] WJ100_SW_SYNC_STAGE_ADDR = 32'h2000_7c64;
localparam bit [31:0] WJ100_SW_SYNC_DONE_ADDR = 32'h2000_7c68;
localparam bit [31:0] WJ100_SW_SYNC_SIGNATURE_ADDR = 32'h2000_7c6c;
localparam bit [31:0] WJ100_SW_SYNC_OP_ADDR = 32'h2000_7c70;
localparam bit [31:0] WJ100_SW_SYNC_ARG0_ADDR = 32'h2000_7c74;
localparam bit [31:0] WJ100_SW_SYNC_ARG1_ADDR = 32'h2000_7c78;
localparam bit [31:0] WJ100_UART0_BASE    = 32'h5002_8000;
localparam bit [31:0] WJ100_UART1_BASE    = 32'h6002_8000;
localparam bit [31:0] WJ100_USI_FIFO      = 32'h0000_0008;
localparam bit [31:0] WJ100_USI_FIFO_STA  = 32'h0000_000c;
localparam bit [31:0] WJ100_USI_UART_STA  = 32'h0000_001c;
localparam bit [31:0] WJ100_TIMER1_BASE   = 32'h5000_0000;
localparam bit [31:0] WJ100_TIMER_LOAD    = 32'h0000_0000;
localparam bit [31:0] WJ100_TIMER_CTRL    = 32'h0000_0008;
localparam bit [31:0] WJ100_TIMER_EOI     = 32'h0000_000c;
localparam bit [31:0] WJ100_TIMER_STAT    = 32'h0000_0010;
localparam bit [31:0] WJ100_GPIO_BASE     = 32'h6001_8000;
localparam bit [31:0] WJ100_GPIO_DATA     = 32'h0000_0000;
localparam bit [31:0] WJ100_GPIO_DDR      = 32'h0000_0004;
localparam bit [31:0] WJ100_GPIO_SWCTL    = 32'h0000_0008;
localparam bit [31:0] WJ100_GPIO_EXT      = 32'h0000_0050;
localparam bit [31:0] WJ100_DMAC0_BASE    = 32'h4000_0000;
localparam bit [31:0] WJ100_DMAC_CH_STRIDE = 32'h0000_0030;
localparam bit [31:0] WJ100_DMAC_SAR      = 32'h0000_0000;
localparam bit [31:0] WJ100_DMAC_DAR      = 32'h0000_0004;
localparam bit [31:0] WJ100_DMAC_CHCTRLA  = 32'h0000_0008;
localparam bit [31:0] WJ100_DMAC_CHCTRLB  = 32'h0000_000c;
localparam bit [31:0] WJ100_DMAC_CHINTM   = 32'h0000_0010;
localparam bit [31:0] WJ100_DMAC_CHINTS   = 32'h0000_0014;
localparam bit [31:0] WJ100_DMAC_CHINTC   = 32'h0000_0018;
localparam bit [31:0] WJ100_DMAC_CHSREQ   = 32'h0000_001c;
localparam bit [31:0] WJ100_DMAC_CHEN     = 32'h0000_0020;
localparam bit [31:0] WJ100_DMAC_DMACCFG  = 32'h0000_033c;

typedef enum int {
  WJ100_RUNNING,
  WJ100_PASS,
  WJ100_FAIL
} wj100_result_e;

typedef enum int {
  WJ100_SW_IDLE,
  WJ100_SW_IMAGE_READY,
  WJ100_SW_WAITING,
  WJ100_SW_STARTED,
  WJ100_SW_STAGE_ACTIVE,
  WJ100_SW_DONE,
  WJ100_SW_PASS,
  WJ100_SW_FAIL
} wj100_sw_state_e;

typedef enum int {
  WJ100_BUS_OTHER,
  WJ100_BUS_END_MARK,
  WJ100_BUS_UART0,
  WJ100_BUS_UART1,
  WJ100_BUS_TIMER1,
  WJ100_BUS_GPIO,
  WJ100_BUS_DMAC0
} wj100_bus_kind_e;

class wj100_env_cfg extends uvm_object;
  `uvm_object_utils(wj100_env_cfg)

  bit enable_usi_uart_agent;
  bit enable_uart_checker;
  bit enable_timer_checker;
  bit enable_gpio_checker;
  bit enable_dma_checker;
  bit enable_sw_runtime_mgr;
  bit enable_sw_stage_sync;
  bit enable_cov;
  int unsigned min_uart_tx_count;
  int unsigned min_timer_start_count;
  int unsigned min_gpio_input_reads;
  int unsigned min_gpio_output_matches;
  int unsigned min_dma_start_count;
  bit [31:0] sw_start_addr;
  bit [31:0] sw_stage_addr;
  bit [31:0] sw_done_addr;
  bit [31:0] sw_signature_addr;
  bit [31:0] sw_op_addr;
  bit [31:0] sw_arg0_addr;
  bit [31:0] sw_arg1_addr;
  wj100_usi_uart_agent_cfg usi_uart_cfg;

  function new(string name = "wj100_env_cfg");
    super.new(name);
    enable_usi_uart_agent = 1'b0;
    enable_uart_checker   = 1'b0;
    enable_timer_checker  = 1'b0;
    enable_gpio_checker   = 1'b0;
    enable_dma_checker    = 1'b0;
    enable_sw_runtime_mgr = 1'b1;
    enable_sw_stage_sync  = 1'b0;
    enable_cov            = 1'b1;
    min_uart_tx_count     = 0;
    min_timer_start_count = 0;
    min_gpio_input_reads  = 0;
    min_gpio_output_matches = 0;
    min_dma_start_count   = 0;
    sw_start_addr         = WJ100_SW_SYNC_START_ADDR;
    sw_stage_addr         = WJ100_SW_SYNC_STAGE_ADDR;
    sw_done_addr          = WJ100_SW_SYNC_DONE_ADDR;
    sw_signature_addr     = WJ100_SW_SYNC_SIGNATURE_ADDR;
    sw_op_addr            = WJ100_SW_SYNC_OP_ADDR;
    sw_arg0_addr          = WJ100_SW_SYNC_ARG0_ADDR;
    sw_arg1_addr          = WJ100_SW_SYNC_ARG1_ADDR;
    usi_uart_cfg = wj100_usi_uart_agent_cfg::type_id::create("usi_uart_cfg");
  endfunction
endclass

class wj100_ahb_txn extends uvm_sequence_item;
  rand bit [31:0] addr;
  rand bit [31:0] data;
  rand bit        write;
  rand bit [1:0]  htrans;
  time            sample_time;

  `uvm_object_utils_begin(wj100_ahb_txn)
    `uvm_field_int(addr,        UVM_ALL_ON)
    `uvm_field_int(data,        UVM_ALL_ON)
    `uvm_field_int(write,       UVM_ALL_ON)
    `uvm_field_int(htrans,      UVM_ALL_ON)
    `uvm_field_int(sample_time, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "wj100_ahb_txn");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf("ts=%0t %s addr=0x%08x data=0x%08x htrans=%0b",
                     sample_time,
                     write ? "WR" : "RD",
                     addr,
                     data,
                     htrans);
  endfunction
endclass
