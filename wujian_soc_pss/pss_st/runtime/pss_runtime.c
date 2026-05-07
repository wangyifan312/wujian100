#include "pss_runtime.h"

#include "stdio.h"
#include "vtimer.h"
#include "datatype.h"
#include "sw_runtime_sync.h"

#define USI0_BADDR  0x50028000U
#define USI1_BADDR  0x60028000U
#define REG32(addr) *((volatile unsigned int *)(addr))

#define USI_CTRL    0x00U
#define MODE_SEL    0x04U
#define TX_FIFO     0x08U
#define RX_FIFO     0x08U
#define FIFO_STA    0x0cU
#define CLK_DIV0    0x10U
#define UART_CTRL   0x18U
#define UART_STA    0x1cU

#define TIMER1_BASE   0x50000000U
#define TIMER1_LOAD   0x00U
#define TIMER1_CTRL   0x08U
#define TIMER1_EOI    0x0cU
#define TIMER1_STAT   0x10U

#define DMAC0_BASE      0x40000000U
#define DMAC_CH_STRIDE  0x30U
#define DMAC_SAR        0x00U
#define DMAC_DAR        0x04U
#define DMAC_CHCTRLA    0x08U
#define DMAC_CHCTRLB    0x0cU
#define DMAC_CHINTM     0x10U
#define DMAC_CHINTS     0x14U
#define DMAC_CHINTC     0x18U
#define DMAC_CHSREQ     0x1cU
#define DMAC_CHEN       0x20U
#define DMAC_DMACCFG    0x33cU
#define DMAC_DONE_MASK  0x0eU

#define WJ100_DSRAM_BASE  0x20000000U
#define WJ100_DSRAM_LIMIT 0x20030000U

/* Keep DMA source data out of ISRAM because direct-C tests execute there. */
#define PSS_DMA_SRC_BASE   0x20024000U
#define PSS_DMA_DST_BASE   0x20025000U
#define PSS_MEM_LOG_BASE   0x20026000U
#define PSS_DMA_SLOT_STRIDE 0x20U

#ifndef PSS_RUNTIME_ENABLE_TRACE
#define PSS_RUNTIME_ENABLE_TRACE 0
#endif

#if PSS_RUNTIME_ENABLE_TRACE
#define PSS_TRACE_PRINTF(...) printf(__VA_ARGS__)
#else
#define PSS_TRACE_PRINTF(...) ((void)0)
#endif

static pss_soc_stats_t g_direct_stats;
static pss_soc_expected_t g_direct_expected;

static void pss_soc_reset_direct_state(void)
{
  g_direct_stats.uart_tx = 0U;
  g_direct_stats.uart_rx_check = 0U;
  g_direct_stats.timer_poll = 0U;
  g_direct_stats.mem_write = 0U;
  g_direct_stats.mem_check = 0U;
  g_direct_stats.dma_memcpy = 0U;

  g_direct_expected.uart_tx = 0U;
  g_direct_expected.uart_rx_check = 0U;
  g_direct_expected.timer_poll = 0U;
  g_direct_expected.mem_write = 0U;
  g_direct_expected.mem_check = 0U;
  g_direct_expected.dma_memcpy = 0U;
}

static unsigned int pss_soc_pack_counts(unsigned int uart_tx,
                                        unsigned int uart_rx,
                                        unsigned int timer_poll,
                                        unsigned int mem_write,
                                        unsigned int mem_check,
                                        unsigned int dma_memcpy)
{
  return ((uart_tx & 0xfU) << 20) |
         ((uart_rx & 0xfU) << 16) |
         ((timer_poll & 0xfU) << 12) |
         ((mem_write & 0xfU) << 8) |
         ((mem_check & 0xfU) << 4) |
         (dma_memcpy & 0xfU);
}

static void pss_soc_fail(void)
{
  wj100_sw_test_stage(WJ100_SW_STAGE_FAIL);
  wj100_sw_test_signature(0xdead0001U);
  wj100_sw_test_done(0x0000fa11U);
  PSS_TRACE_PRINTF("PSS WJ100 fail\n");
  sim_fail();
  while (1) {
  }
}

static unsigned int pss_addr_in_dsram(unsigned int addr, unsigned int size_bytes)
{
  unsigned int end_addr;

  if (size_bytes == 0U) {
    return 0U;
  }

  end_addr = addr + size_bytes - 1U;
  if (end_addr < addr) {
    return 0U;
  }

  return (addr >= WJ100_DSRAM_BASE) && (end_addr < WJ100_DSRAM_LIMIT);
}

static void pss_soc_validate_dma_window(unsigned int src_addr,
                                        unsigned int dst_addr,
                                        unsigned int byte_len)
{
  if (!pss_addr_in_dsram(src_addr, byte_len) ||
      !pss_addr_in_dsram(dst_addr, byte_len)) {
    PSS_TRACE_PRINTF("PSS WJ100 DMA buffer must stay in DSRAM src=0x%08x dst=0x%08x bytes=%u\n",
                     src_addr, dst_addr, byte_len);
    pss_soc_fail();
  }
}

static void pss_soc_uart_tx(unsigned char payload)
{
  unsigned int reg;
  unsigned int tx_empty;
  unsigned int uart_busy;

  PSS_TRACE_PRINTF("PSS WJ100 UART TX payload=0x%02x\n", payload);
  REG32(USI0_BADDR + TX_FIFO) = payload;

  do {
    reg = REG32(USI0_BADDR + FIFO_STA);
    tx_empty = reg & 0x1U;

    reg = REG32(USI0_BADDR + UART_STA);
    uart_busy = reg & 0x1U;
  } while ((tx_empty == 0U) || (uart_busy == 1U));
}

static void pss_soc_uart_rx_check(unsigned char expected)
{
  unsigned int reg;
  unsigned int rx_empty;
  unsigned int observed;
  unsigned int timeout;

  timeout = 2000000U;
  do {
    reg = REG32(USI1_BADDR + FIFO_STA);
    rx_empty = reg & 0x4U;
    if (rx_empty == 0U) {
      observed = REG32(USI1_BADDR + RX_FIFO) & 0xffU;
      PSS_TRACE_PRINTF("PSS WJ100 UART RX observed=0x%02x expected=0x%02x\n",
                       observed, expected);
      if (observed != expected) {
        pss_soc_fail();
      }
      return;
    }
    timeout--;
  } while (timeout != 0U);

  PSS_TRACE_PRINTF("PSS WJ100 UART RX timeout expected=0x%02x\n", expected);
  pss_soc_fail();
}

static void pss_soc_timer_poll(unsigned int load_count)
{
  unsigned int status;
  unsigned int timeout;

  if (load_count == 0U) {
    load_count = 1U;
  }

  REG32(TIMER1_BASE + TIMER1_CTRL) = 0x2U;
  REG32(TIMER1_BASE + TIMER1_LOAD) = load_count;
  REG32(TIMER1_BASE + TIMER1_CTRL) = 0x3U;

  timeout = 2000000U + load_count;
  do {
    status = REG32(TIMER1_BASE + TIMER1_STAT);
    if ((status & 0x1U) != 0U) {
      break;
    }
    timeout--;
  } while (timeout != 0U);

  if ((status & 0x1U) == 0U) {
    PSS_TRACE_PRINTF("PSS WJ100 timer timeout load=0x%04x status=0x%08x\n",
                     load_count, status);
    pss_soc_fail();
  }

  (void)REG32(TIMER1_BASE + TIMER1_EOI);
  REG32(TIMER1_BASE + TIMER1_CTRL) = 0x2U;
  PSS_TRACE_PRINTF("PSS WJ100 timer poll done load=0x%04x\n", load_count);
}

static void pss_soc_mem_write(unsigned int slot, unsigned int data)
{
  unsigned int index;

  index = slot & 0xfU;
  REG32(PSS_MEM_LOG_BASE + index * 4U) = data & 0xffffU;
  PSS_TRACE_PRINTF("PSS WJ100 mem write slot=%u data=0x%04x\n", index, data & 0xffffU);
}

static void pss_soc_mem_check(unsigned int slot, unsigned int expected)
{
  unsigned int index;
  unsigned int observed;

  index = slot & 0xfU;
  observed = REG32(PSS_MEM_LOG_BASE + index * 4U) & 0xffffU;
  PSS_TRACE_PRINTF("PSS WJ100 mem check slot=%u observed=0x%04x expected=0x%04x\n",
                   index, observed, expected & 0xffffU);
  if (observed != (expected & 0xffffU)) {
    pss_soc_fail();
  }
}

static void pss_soc_dma_memcpy(unsigned int slot, unsigned int words)
{
  unsigned int index;
  unsigned int count;
  unsigned int src_addr;
  unsigned int dst_addr;
  unsigned int i;
  unsigned int expected;
  unsigned int observed;
  unsigned int status;
  unsigned int timeout;
  unsigned int ch_base;
  unsigned int byte_len;

  index = slot & 0x7U;
  count = words & 0xffU;

  if (count == 0U) {
    count = 1U;
  }
  if (count > 8U) {
    count = 8U;
  }

  src_addr = PSS_DMA_SRC_BASE + index * PSS_DMA_SLOT_STRIDE;
  dst_addr = PSS_DMA_DST_BASE + index * PSS_DMA_SLOT_STRIDE;

  for (i = 0U; i < count; ++i) {
    expected = 0xa5000000U | (index << 12) | (count << 4) | i;
    REG32(src_addr + i * 4U) = expected;
    REG32(dst_addr + i * 4U) = 0U;
  }

  ch_base = DMAC0_BASE;
  byte_len = count * 4U;
  pss_soc_validate_dma_window(src_addr, dst_addr, byte_len);

  REG32(ch_base + DMAC_CHEN) = 0U;
  REG32(ch_base + DMAC_CHINTC) = 0x1fU;
  REG32(ch_base + DMAC_SAR) = src_addr;
  REG32(ch_base + DMAC_DAR) = dst_addr;
  REG32(ch_base + DMAC_CHCTRLA) = ((byte_len - 1U) << 12) | 0xAU;
  REG32(ch_base + DMAC_CHCTRLB) = 0x4U;
  REG32(ch_base + DMAC_CHINTM) = 0x13U;
  REG32(ch_base + DMAC_CHEN) = 0x1U;
  REG32(DMAC0_BASE + DMAC_DMACCFG) = 0x1U;
  REG32(ch_base + DMAC_CHSREQ) = 0x1U;

  timeout = 2000000U + byte_len * 32U;
  do {
    status = REG32(ch_base + DMAC_CHINTS);
    if ((status & DMAC_DONE_MASK) == DMAC_DONE_MASK) {
      break;
    }
    timeout--;
  } while (timeout != 0U);

  if ((status & DMAC_DONE_MASK) != DMAC_DONE_MASK) {
    PSS_TRACE_PRINTF("PSS WJ100 DMA timeout slot=%u words=%u status=0x%08x\n",
                     index, count, status);
    pss_soc_fail();
  }

  for (i = 0U; i < count; ++i) {
    expected = REG32(src_addr + i * 4U);
    observed = REG32(dst_addr + i * 4U);
    if (observed != expected) {
      PSS_TRACE_PRINTF("PSS WJ100 DMA mismatch slot=%u idx=%u observed=0x%08x expected=0x%08x\n",
                       index, i, observed, expected);
      pss_soc_fail();
    }
  }

  REG32(ch_base + DMAC_CHINTC) = 0x1fU;
  REG32(ch_base + DMAC_CHSREQ) = 0U;
  REG32(ch_base + DMAC_CHEN) = 0U;
  PSS_TRACE_PRINTF("PSS WJ100 DMA memcpy done slot=%u words=%u\n", index, count);
}

static void pss_soc_direct_expect(unsigned int op)
{
  switch ((pss_soc_op_t)op) {
  case PSS_SOC_UART_TX:
    g_direct_expected.uart_tx++;
    break;
  case PSS_SOC_UART_RX_CHECK:
    g_direct_expected.uart_rx_check++;
    break;
  case PSS_SOC_TIMER_POLL:
    g_direct_expected.timer_poll++;
    break;
  case PSS_SOC_MEM_WRITE:
    g_direct_expected.mem_write++;
    break;
  case PSS_SOC_MEM_CHECK:
    g_direct_expected.mem_check++;
    break;
  case PSS_SOC_DMA_MEMCPY:
    g_direct_expected.dma_memcpy++;
    break;
  default:
    pss_soc_fail();
    break;
  }
}

void pss_soc_boot(const char *top_action, const char *seed)
{
  pss_soc_reset_direct_state();
  wj100_sw_test_start(WJ100_SW_SYNC_MAGIC);
  wj100_sw_test_stage(WJ100_SW_STAGE_BOOT);
  PSS_TRACE_PRINTF("PSS WJ100 SoC boot top_action=%s seed=%s\n", top_action, seed);
}

void pss_soc_uart_config(void)
{
  wj100_sw_test_stage(WJ100_SW_STAGE_UART_CONFIG);
  REG32(USI0_BADDR + MODE_SEL) = 0x0U;
  REG32(USI0_BADDR + CLK_DIV0) = 0x81U;
  REG32(USI0_BADDR + UART_CTRL) = 0x3U;
  REG32(USI0_BADDR + USI_CTRL) = 0x7U;

  REG32(USI1_BADDR + MODE_SEL) = 0x0U;
  REG32(USI1_BADDR + CLK_DIV0) = 0x81U;
  REG32(USI1_BADDR + UART_CTRL) = 0x3U;
  REG32(USI1_BADDR + USI_CTRL) = 0xbU;

  PSS_TRACE_PRINTF("PSS WJ100 UART configured in loopback path\n");
}

void pss_soc_timer_prepare(void)
{
  wj100_sw_test_stage(WJ100_SW_STAGE_TIMER_PREP);
  REG32(TIMER1_BASE + TIMER1_CTRL) = 0x2U;
  (void)REG32(TIMER1_BASE + TIMER1_EOI);
  PSS_TRACE_PRINTF("PSS WJ100 timer prepared\n");
}

void pss_soc_execute_action(const pss_soc_action_t *action, pss_soc_stats_t *stats)
{
  wj100_sw_test_op((unsigned int)action->op);
  wj100_sw_test_arg0(action->p0);
  wj100_sw_test_arg1(action->p1);
  wj100_sw_test_stage(WJ100_SW_STAGE_ACTION | (action->op & 0xffU));
  switch (action->op) {
  case PSS_SOC_UART_TX:
    pss_soc_uart_tx((unsigned char)(action->p0 & 0xffU));
    stats->uart_tx++;
    break;
  case PSS_SOC_UART_RX_CHECK:
    pss_soc_uart_rx_check((unsigned char)(action->p0 & 0xffU));
    stats->uart_rx_check++;
    break;
  case PSS_SOC_TIMER_POLL:
    pss_soc_timer_poll(action->p0 & 0xffffU);
    stats->timer_poll++;
    break;
  case PSS_SOC_MEM_WRITE:
    pss_soc_mem_write(action->p0 & 0xffU, action->p1 & 0xffffU);
    stats->mem_write++;
    break;
  case PSS_SOC_MEM_CHECK:
    pss_soc_mem_check(action->p0 & 0xffU, action->p1 & 0xffffU);
    stats->mem_check++;
    break;
  case PSS_SOC_DMA_MEMCPY:
    pss_soc_dma_memcpy(action->p0 & 0xffU, action->p1 & 0xffU);
    stats->dma_memcpy++;
    break;
  default:
    pss_soc_fail();
    break;
  }
}

void pss_soc_direct_action(unsigned int op, unsigned int p0, unsigned int p1)
{
  pss_soc_action_t action;

  action.op = (pss_soc_op_t)op;
  action.p0 = p0;
  action.p1 = p1;

  pss_soc_direct_expect(op);
  pss_soc_execute_action(&action, &g_direct_stats);
}

void pss_soc_finalize_direct(void)
{
  pss_soc_finalize(&g_direct_stats, &g_direct_expected);
}

void pss_soc_finalize(const pss_soc_stats_t *stats, const pss_soc_expected_t *expected)
{
  uint32_t signature;
  unsigned int mismatch_mask;

  mismatch_mask = 0U;
  if (stats->uart_tx != expected->uart_tx) {
    mismatch_mask |= 1U << 0;
  }
  if (stats->uart_rx_check != expected->uart_rx_check) {
    mismatch_mask |= 1U << 1;
  }
  if (stats->timer_poll != expected->timer_poll) {
    mismatch_mask |= 1U << 2;
  }
  if (stats->mem_write != expected->mem_write) {
    mismatch_mask |= 1U << 3;
  }
  if (stats->mem_check != expected->mem_check) {
    mismatch_mask |= 1U << 4;
  }
  if (stats->dma_memcpy != expected->dma_memcpy) {
    mismatch_mask |= 1U << 5;
  }

  if (mismatch_mask != 0U) {
    wj100_sw_test_op(0x80000000U | mismatch_mask);
    if (mismatch_mask == (1U << 5)) {
      wj100_sw_test_arg0(stats->dma_memcpy);
      wj100_sw_test_arg1(expected->dma_memcpy);
    }
    else {
      wj100_sw_test_arg0(pss_soc_pack_counts(stats->uart_tx,
                                             stats->uart_rx_check,
                                             stats->timer_poll,
                                             stats->mem_write,
                                             stats->mem_check,
                                             stats->dma_memcpy));
      wj100_sw_test_arg1(pss_soc_pack_counts(expected->uart_tx,
                                             expected->uart_rx_check,
                                             expected->timer_poll,
                                             expected->mem_write,
                                             expected->mem_check,
                                             expected->dma_memcpy));
    }
    PSS_TRACE_PRINTF("PSS WJ100 count mismatch tx=%u/%u rx=%u/%u timer=%u/%u mem_wr=%u/%u mem_chk=%u/%u dma=%u/%u\n",
                     stats->uart_tx, expected->uart_tx,
                     stats->uart_rx_check, expected->uart_rx_check,
                     stats->timer_poll, expected->timer_poll,
                     stats->mem_write, expected->mem_write,
                     stats->mem_check, expected->mem_check,
                     stats->dma_memcpy, expected->dma_memcpy);
    pss_soc_fail();
  }

  signature = ((stats->uart_tx & 0xffU) << 24) |
              ((stats->timer_poll & 0xffU) << 16) |
              ((stats->dma_memcpy & 0xffU) << 8) |
              (stats->mem_write & 0xffU);
  wj100_sw_test_stage(WJ100_SW_STAGE_FINALIZE);
  wj100_sw_test_signature(signature);
  wj100_sw_test_done(0x0000d06eU);
  PSS_TRACE_PRINTF("PSS WJ100 scenario done tx=%u rx=%u timer=%u mem_wr=%u mem_chk=%u dma=%u\n",
                   stats->uart_tx, stats->uart_rx_check, stats->timer_poll,
                   stats->mem_write, stats->mem_check, stats->dma_memcpy);
  sim_end();
}
