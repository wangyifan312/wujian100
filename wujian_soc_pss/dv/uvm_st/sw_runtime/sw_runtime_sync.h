#ifndef WJ100_SW_RUNTIME_SYNC_H
#define WJ100_SW_RUNTIME_SYNC_H

#include "datatype.h"

#define WJ100_SW_TEST_START_ADDR      0x20007c60U
#define WJ100_SW_TEST_STAGE_ADDR      0x20007c64U
#define WJ100_SW_TEST_DONE_ADDR       0x20007c68U
#define WJ100_SW_TEST_SIGNATURE_ADDR  0x20007c6cU
#define WJ100_SW_TEST_OP_ADDR         0x20007c70U
#define WJ100_SW_TEST_ARG0_ADDR       0x20007c74U
#define WJ100_SW_TEST_ARG1_ADDR       0x20007c78U

#define WJ100_SW_SYNC_MAGIC           0x57533130U

#define WJ100_SW_STAGE_BOOT           0x00000001U
#define WJ100_SW_STAGE_UART_CONFIG    0x00000002U
#define WJ100_SW_STAGE_TIMER_PREP     0x00000003U
#define WJ100_SW_STAGE_ACTION         0x00000100U
#define WJ100_SW_STAGE_FINALIZE       0x0000ffffU
#define WJ100_SW_STAGE_FAIL           0x0000fffeU

static inline void wj100_sw_test_start(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_START_ADDR = value;
}

static inline void wj100_sw_test_stage(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_STAGE_ADDR = value;
}

static inline void wj100_sw_test_done(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_DONE_ADDR = value;
}

static inline void wj100_sw_test_signature(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_SIGNATURE_ADDR = value;
}

static inline void wj100_sw_test_op(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_OP_ADDR = value;
}

static inline void wj100_sw_test_arg0(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_ARG0_ADDR = value;
}

static inline void wj100_sw_test_arg1(uint32_t value)
{
  *(volatile uint32_t *)WJ100_SW_TEST_ARG1_ADDR = value;
}

#endif
