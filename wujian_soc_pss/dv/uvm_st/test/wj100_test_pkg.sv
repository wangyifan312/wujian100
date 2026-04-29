package wj100_test_pkg;

  import uvm_pkg::*;
  import wj100_env_pkg::*;
  `include "uvm_macros.svh"

  `include "base/wj100_base_test.svh"
  `include "cases/core/wj100_smoke_test.svh"
  `include "cases/core/wj100_timer_test.svh"
  `include "cases/core/wj100_dma_test.svh"
  `include "cases/core/wj100_rtc_test.svh"
  `include "cases/core/wj100_wdt_test.svh"
  `include "cases/core/wj100_addr_map_test.svh"
  `include "cases/core/wj100_had_soc_test.svh"
  `include "cases/io/wj100_gpio_test.svh"
  `include "cases/io/wj100_pwm_test.svh"
  `include "cases/io/wj100_usi_uart_test.svh"
  `include "cases/io/wj100_usi_i2c_test.svh"
  `include "cases/io/wj100_usi_spi_test.svh"
  `include "cases/pss/wj100_pss_soc_test.svh"

endpackage
