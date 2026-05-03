#ifndef WJ100_PSS_RUNTIME_H
#define WJ100_PSS_RUNTIME_H

typedef enum {
  PSS_SOC_UART_TX,
  PSS_SOC_UART_RX_CHECK,
  PSS_SOC_TIMER_POLL,
  PSS_SOC_MEM_WRITE,
  PSS_SOC_MEM_CHECK,
  PSS_SOC_DMA_MEMCPY
} pss_soc_op_t;

typedef struct {
  pss_soc_op_t op;
  unsigned int p0;
  unsigned int p1;
} pss_soc_action_t;

typedef struct {
  unsigned int uart_tx;
  unsigned int uart_rx_check;
  unsigned int timer_poll;
  unsigned int mem_write;
  unsigned int mem_check;
  unsigned int dma_memcpy;
} pss_soc_stats_t;

typedef struct {
  unsigned int uart_tx;
  unsigned int uart_rx_check;
  unsigned int timer_poll;
  unsigned int mem_write;
  unsigned int mem_check;
  unsigned int dma_memcpy;
} pss_soc_expected_t;

void pss_soc_boot(const char *top_action, const char *seed);
void pss_soc_uart_config(void);
void pss_soc_timer_prepare(void);
void pss_soc_execute_action(const pss_soc_action_t *action, pss_soc_stats_t *stats);
void pss_soc_finalize(const pss_soc_stats_t *stats, const pss_soc_expected_t *expected);
void pss_soc_direct_action(unsigned int op, unsigned int p0, unsigned int p1);
void pss_soc_finalize_direct(void);

#endif
