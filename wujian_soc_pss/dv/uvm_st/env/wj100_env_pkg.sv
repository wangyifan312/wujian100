package wj100_env_pkg;

  import uvm_pkg::*;
  import wj100_usi_uart_agent_pkg::*;
  `include "uvm_macros.svh"

  `uvm_analysis_imp_decl(_ahb)
  `uvm_analysis_imp_decl(_uartline)
  `uvm_analysis_imp_decl(_dma_cfg)
  `uvm_analysis_imp_decl(_dma_mst)

  `include "common/wj100_env_common.svh"
  `include "monitors/wj100_soc_monitor.svh"
  `include "checkers/wj100_dma_checker.svh"
  `include "checkers/wj100_sw_runtime_mgr.svh"
  `include "checkers/wj100_soc_scoreboard.svh"
  `include "checkers/wj100_periph_checkers.svh"
  `include "cov/wj100_bus_cov.svh"
  `include "wj100_soc_env.svh"

endpackage
