# Wujian100 PSS Direct-C 验证环境后续修改任务书

## 0. 文档用途

本文档用于指导 Codex 对当前 `wujian100` 仓库中的 PSS/UVM 验证环境进行后续修改。

当前仓库已经完成了主框架改造：

```text
pss_top.pss
  -> Perspec direct-C realization
  -> generated C calls pss_runtime API
  -> RISC-V GCC build test.pat
  -> UVM preload ISRAM
  -> E902 real-core execution
  -> UVM passive checking
```

后续修改目标不是重构整个环境，而是：

```text
1. 提升 direct-C flow 的编译鲁棒性；
2. 增强 PSS action 与 UVM 观测之间的同步关系；
3. 让 UVM 从 smoke-level checking 升级到 action/signature-level checking；
4. 为后续 coverage-driven / scenario-driven 实验打基础。
```

---

## 1. 当前状态总结

### 1.1 当前默认 flow

当前 `wujian_soc_pss/pss_st/scripts/run_real_core_vcs.sh` 中：

```bash
PSS_FLOW_MODE="${PSS_FLOW_MODE:-direct_c}"
```

默认模式已经是 `direct_c`。

当前 direct-C 分支大致流程为：

```text
run_real_core_vcs.sh
  -> perspec generate -pss model/pss_top.pss
  -> find_generated_c()
  -> copy pss_runtime.h/c, slnp_macros.h, perspec_direct_support.c
  -> inject_runtime_header()
  -> ensure_wrapper_main()
  -> dv/uvm_st/run_vcs.sh --sw-test <generated C>
```

legacy 回退路径仍然存在：

```text
PSS_FLOW_MODE=legacy_python
  -> perspec generate -pss model/pss_top_legacy.pss
  -> generate_wj100_real_core_c.py
  -> generated C testcase
  -> dv/uvm_st/run_vcs.sh --sw-test
```

这个大方向是正确的。

---

### 1.2 当前不应修改的内容

第一阶段不要修改：

```text
wujian100_open/                         # DUT RTL / SDK / 原始 SoC 文件
wujian_soc_pss/dv/uvm_st/env/主体结构    # UVM env 主结构
wujian_soc_pss/dv/uvm_st/tb/             # 顶层 testbench
wujian_soc_pss/dv/uvm_st/filelist/       # 编译 filelist
```

短期也不要删除：

```text
wujian_soc_pss/pss_st/scripts/generate_wj100_real_core_c.py
wujian_soc_pss/pss_st/model/pss_top_legacy.pss
```

它们仍作为 `legacy_python` fallback 使用。

---

## 2. 修改优先级总览

| 优先级 | 修改内容 | 文件范围 | 是否必须 |
|---|---|---|---|
| P0 | 修 direct-C generated C 编译链路鲁棒性 | `run_real_core_vcs.sh` | 必须 |
| P0 | 修 wrapper 头文件假设 | `run_real_core_vcs.sh` | 必须 |
| P0 | 修 header/macro 重复注入风险 | `run_real_core_vcs.sh` | 必须 |
| P1 | 增加 action op/arg0/arg1 mailbox | `sw_runtime_sync.h`, `pss_runtime.c`, `wj100_sw_runtime_mgr.svh` | 建议尽快 |
| P1 | UVM 解码 signature/action count | `wj100_sw_runtime_mgr.svh`, 可能涉及 scoreboard/test | 建议尽快 |
| P1 | DMA status 用 mask 判断 | `pss_runtime.c` | 建议 |
| P1 | memory log 改为固定 DSRAM 地址访问 | `pss_runtime.c` | 建议 |
| P2 | direct-C trace / action coverage | runtime/UVM/report 脚本 | 后续 |
| P2 | 新增 GPIO/WDT/RTC action | PSS/runtime/UVM | 后续 |

---

## 3. P0 修改一：修 `ensure_wrapper_main()` 的头文件假设

### 3.1 当前问题

当前 `run_real_core_vcs.sh` 中的 `ensure_wrapper_main()` 会根据 generated C 文件名推导同名 header：

```bash
generated_h="$(basename "${generated_c%.c}.h")"
...
#include "${generated_h}"
...
${PERSPEC_MAIN_FUNCTION}();
```

问题是：Perspec 不一定生成同名 `.h` 文件。

如果 Perspec 生成：

```text
foo.c
```

但没有生成：

```text
foo.h
```

则 wrapper 会生成：

```c
#include "foo.h"
```

导致软件编译失败。

### 3.2 推荐替换实现

请在 `run_real_core_vcs.sh` 中替换 `ensure_wrapper_main()`：

```bash
ensure_wrapper_main() {
  local generated_dir="$1"
  local generated_c="$2"
  local wrapper_c="$generated_dir/pss_direct_wrapper.c"
  local generated_h

  generated_h="$(basename "${generated_c%.c}.h")"

  if grep -Rqs '^int[[:space:]]\+main[[:space:]]*(' "$generated_dir" --include='*.c'; then
    return 0
  fi

  {
    echo '#include "pss_runtime.h"'

    if [[ -f "$generated_dir/$generated_h" ]]; then
      echo "#include \"$generated_h\""
    else
      echo "extern void ${PERSPEC_MAIN_FUNCTION}(void);"
    fi

    echo ''
    echo 'int main(void)'
    echo '{'
    echo "  ${PERSPEC_MAIN_FUNCTION}();"
    echo '  return 0;'
    echo '}'
  } > "$wrapper_c"
}
```

### 3.3 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

通过标准：

```text
1. 如果 Perspec 生成同名 header，wrapper include header；
2. 如果没有同名 header，wrapper 使用 extern void sln_main(void)；
3. 不因缺失 generated_h 编译失败。
```

---

## 4. P0 修改二：修 `inject_runtime_header()` 重复注入风险

### 4.1 当前问题

当前 direct-C 分支中可能有两次判断：

```bash
if ! grep -q '#include "pss_runtime.h"' "$GENERATED_C"; then
  inject_runtime_header "$GENERATED_C"
fi

if ! grep -q 'PSS_TOP_ACTION_NAME' "$GENERATED_C"; then
  inject_runtime_header "$GENERATED_C"
fi
```

但 `inject_runtime_header()` 每次都会同时插入：

```c
#define PSS_TOP_ACTION_NAME ...
#define PSS_SEED_VALUE ...
#include "pss_runtime.h"
```

这会导致重复注入风险。

### 4.2 推荐实现

将 `inject_runtime_header()` 替换为幂等函数：

```bash
patch_runtime_header_once() {
  local generated_c="$1"
  local tmp_file="${generated_c}.tmp"

  local need_include=0
  local need_top_action=0
  local need_seed=0

  grep -q '#include "pss_runtime.h"' "$generated_c" || need_include=1
  grep -q 'PSS_TOP_ACTION_NAME' "$generated_c" || need_top_action=1
  grep -q 'PSS_SEED_VALUE' "$generated_c" || need_seed=1

  if [[ "$need_include" -eq 0 && "$need_top_action" -eq 0 && "$need_seed" -eq 0 ]]; then
    return 0
  fi

  {
    if [[ "$need_top_action" -eq 1 ]]; then
      printf '#define PSS_TOP_ACTION_NAME "%s"\n' "$TOP_ACTION"
    fi

    if [[ "$need_seed" -eq 1 ]]; then
      printf '#define PSS_SEED_VALUE "%s"\n' "$SEED"
    fi

    if [[ "$need_include" -eq 1 ]]; then
      printf '#include "pss_runtime.h"\n'
    fi

    cat "$generated_c"
  } > "$tmp_file"

  mv "$tmp_file" "$generated_c"
}
```

direct-C 分支中只调用一次：

```bash
patch_runtime_header_once "$GENERATED_C"
```

### 4.3 验收标准

```bash
grep -R '#include "pss_runtime.h"' build/generated_case_*/*.c
grep -R 'PSS_TOP_ACTION_NAME' build/generated_case_*/*.c
grep -R 'PSS_SEED_VALUE' build/generated_case_*/*.c
```

通过标准：

```text
1. 不重复出现多份 PSS_TOP_ACTION_NAME；
2. 不重复出现多份 PSS_SEED_VALUE；
3. 不重复出现多份 #include "pss_runtime.h"；
4. 编译通过。
```

---

## 5. P0 修改三：清洗 direct-C generated case 目录

### 5.1 当前问题

`build_sw.sh` 对 `.c` testcase 会复制 testcase 所在目录下所有文件：

```bash
cp "${CASE_DIR}/"* "${BUILD_DIR}/"
```

如果 direct-C 模式直接把 Perspec 原始输出目录作为 case directory，则 Perspec 输出目录下所有 `.c` 都可能被编译。

潜在问题：

```text
1. Perspec 原始目录中可能有 host-only C；
2. 可能存在多个 main；
3. 可能存在多个 generated wrapper；
4. 可能存在符号冲突；
5. 可能包含裸机环境不支持的文件 IO / malloc / host API。
```

### 5.2 修改目标

direct-C 分支不要把 Perspec 原始输出目录直接作为最终 case 源码目录。

改为：

```text
Perspec 原始输出目录：
  $PERSPEC_TARGET_DIR

清洗后的 bare-metal case 目录：
  $CASE_SRC_DIR

最终传给 UVM：
  $CASE_SRC_DIR/wj100_pss_soc_case.c
```

### 5.3 推荐 direct-C 源码组织方式

```bash
PERSPEC_C="$(find_generated_c "$PERSPEC_TARGET_DIR")"

if [[ -z "$PERSPEC_C" || ! -f "$PERSPEC_C" ]]; then
  echo "[error] Cannot locate Perspec-generated C testcase under $PERSPEC_TARGET_DIR" >&2
  echo "[error] Check $PERSPEC_LOG" >&2
  exit 1
fi

rm -rf "$CASE_SRC_DIR"
mkdir -p "$CASE_SRC_DIR"

cp "$PERSPEC_C" "$GENERATED_C"

# 复制 Perspec 生成的 header，但不要盲目复制所有 .c
find "$(dirname "$PERSPEC_C")" -maxdepth 1 -type f -name '*.h' -exec cp {} "$CASE_SRC_DIR/" \;

PERSPEC_H="${PERSPEC_C%.c}.h"
if [[ -f "$PERSPEC_H" ]]; then
  cp "$PERSPEC_H" "$CASE_SRC_DIR/"
fi

cp "$RUNTIME_DIR/pss_runtime.h" "$CASE_SRC_DIR/"
cp "$RUNTIME_DIR/pss_runtime.c" "$CASE_SRC_DIR/"
cp "$RUNTIME_DIR/slnp_macros.h" "$CASE_SRC_DIR/"
cp "$RUNTIME_DIR/perspec_direct_support.c" "$CASE_SRC_DIR/"

patch_runtime_header_once "$GENERATED_C"
ensure_wrapper_main "$CASE_SRC_DIR" "$GENERATED_C"
```

注意：不要无条件复制 Perspec 输出目录下所有 `.c`。如果实跑发现必须复制某个特定 support C，再使用白名单添加。

### 5.4 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
ls -la build/generated_case_* | tail -n 20
```

通过标准：

```text
1. generated_case 目录下只包含必要源码；
2. 不包含大量 Perspec 原始 host/test harness 文件；
3. 至多一个 main；
4. 能生成 test.pat；
5. VCS 仿真可启动。
```

---

## 6. P1 修改一：增加 action op/arg0/arg1 mailbox

### 6.1 当前问题

当前 runtime 只写：

```c
wj100_sw_test_stage(WJ100_SW_STAGE_ACTION | (action->op & 0xffU));
```

UVM 只能看到：

```text
ACTION(op=0xXX)
```

但看不到：

```text
UART payload
Timer load_count
Memory slot/data
DMA slot/words
```

这限制了调试、trace 和 coverage。

### 6.2 修改 `sw_runtime_sync.h`

文件：

```text
wujian_soc_pss/dv/uvm_st/sw_runtime/sw_runtime_sync.h
```

新增：

```c
#define WJ100_SW_TEST_OP_ADDR    0x20007c70U
#define WJ100_SW_TEST_ARG0_ADDR  0x20007c74U
#define WJ100_SW_TEST_ARG1_ADDR  0x20007c78U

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
```

### 6.3 修改 `pss_runtime.c`

推荐在 `pss_soc_execute_action()` 中统一写入，这样 direct-C 和 legacy-python 都能受益：

```c
wj100_sw_test_op((unsigned int)action->op);
wj100_sw_test_arg0(action->p0);
wj100_sw_test_arg1(action->p1);
wj100_sw_test_stage(WJ100_SW_STAGE_ACTION | ((unsigned int)action->op & 0xffU));
```

建议写入顺序固定为：

```text
OP -> ARG0 -> ARG1 -> STAGE_ACTION
```

UVM 在看到 `STAGE_ACTION` 时可以认为 op/args 已经有效。

### 6.4 修改 `wj100_sw_runtime_mgr.svh`

新增字段：

```systemverilog
bit [31:0] last_op;
bit [31:0] last_arg0;
bit [31:0] last_arg1;

int unsigned op_count;
int unsigned arg0_count;
int unsigned arg1_count;
```

在 `write()` 中增加地址判断：

```systemverilog
else if (txn.addr == cfg.sw_op_addr) begin
    op_count++;
    last_op = txn.data;
    `uvm_info("SW_RUNTIME",
              $sformatf("SW op = 0x%08x", txn.data),
              UVM_MEDIUM)
end
else if (txn.addr == cfg.sw_arg0_addr) begin
    arg0_count++;
    last_arg0 = txn.data;
    `uvm_info("SW_RUNTIME",
              $sformatf("SW arg0 = 0x%08x", txn.data),
              UVM_MEDIUM)
end
else if (txn.addr == cfg.sw_arg1_addr) begin
    arg1_count++;
    last_arg1 = txn.data;
    `uvm_info("SW_RUNTIME",
              $sformatf("SW arg1 = 0x%08x", txn.data),
              UVM_MEDIUM)
end
```

如果没有 cfg 字段，需要同步增加：

```systemverilog
sw_op_addr
sw_arg0_addr
sw_arg1_addr
```

默认值：

```systemverilog
32'h2000_7c70
32'h2000_7c74
32'h2000_7c78
```

### 6.5 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_mixed_a SEED=456 bash ./scripts/run_real_core_vcs.sh
grep -E "SW op|SW arg0|SW arg1|SW_RUNTIME_SUMMARY" build/uvm_run_*/sim.log
```

通过标准：

```text
1. 每个 PSS action 之前能看到 op/arg0/arg1；
2. UVM summary 能打印最后一次 op/arg；
3. 不影响原有 PASS/FAIL；
4. legacy_python 模式不被破坏。
```

---

## 7. P1 修改二：UVM 解码 signature / action count

### 7.1 当前问题

当前 UVM PSS test 主要是：

```systemverilog
expect_min_uart_tx_count(1);
expect_min_timer_start_count(1);
```

这属于 smoke-level checking。PSS 随机场景可能生成多个 action，但 UVM 没有总结每种 action 的数量。

### 7.2 推荐修改

在 `wj100_sw_runtime_mgr.svh` 中，当捕获 `TEST_SIGNATURE` 时进行解码。

假设 signature 编码为：

```text
[31:24] uart_tx_count
[23:16] timer_poll_count
[15:8]  dma_memcpy_count
[7:0]   mem_write_count
```

新增字段：

```systemverilog
bit [7:0] sig_uart_tx_count;
bit [7:0] sig_timer_poll_count;
bit [7:0] sig_dma_memcpy_count;
bit [7:0] sig_mem_write_count;
```

捕获 signature 时：

```systemverilog
sig_uart_tx_count    = txn.data[31:24];
sig_timer_poll_count = txn.data[23:16];
sig_dma_memcpy_count = txn.data[15:8];
sig_mem_write_count  = txn.data[7:0];
```

report 中打印：

```systemverilog
`uvm_info("PSS_SIGNATURE",
          $sformatf("signature=0x%08x uart_tx=%0d timer=%0d dma=%0d mem_wr=%0d",
                    last_signature_value,
                    sig_uart_tx_count,
                    sig_timer_poll_count,
                    sig_dma_memcpy_count,
                    sig_mem_write_count),
          UVM_LOW)
```

### 7.3 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_mixed_a SEED=456 bash ./scripts/run_real_core_vcs.sh
grep -E "PSS_SIGNATURE|signature" build/uvm_run_*/sim.log
```

通过标准：

```text
1. UVM 能打印 signature；
2. 能解码 uart/timer/dma/mem_write count；
3. signature 不为 0；
4. case 仍 PASS。
```

---

## 8. P1 修改三：DMA status 使用 mask 判断

### 8.1 当前问题

当前 DMA 完成状态如果使用：

```c
if (status != 0xeU) {
    pss_soc_fail();
}
```

会对状态寄存器过于严格。如果寄存器中存在其他 sticky bit，真实完成状态可能被误判为失败。

### 8.2 推荐修改

在 `pss_runtime.c` 中定义：

```c
#define DMAC_DONE_MASK 0x0eU
```

轮询中使用：

```c
if ((status & DMAC_DONE_MASK) == DMAC_DONE_MASK) {
    break;
}
```

最终判断：

```c
if ((status & DMAC_DONE_MASK) != DMAC_DONE_MASK) {
    printf("PSS WJ100 DMA timeout slot=%u words=%u status=0x%08x\n",
           index, count, status);
    pss_soc_fail();
}
```

### 8.3 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_dma_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

通过标准：

```text
1. DMA case PASS；
2. DMA checker 不报错；
3. runtime 不因 status 多余 bit 误判。
```

---

## 9. P1 修改四：memory log 改为固定 DSRAM 地址窗口

### 9.1 当前问题

当前 memory action 如果写 C 静态数组：

```c
static volatile unsigned int pss_mem_log[16];
```

则更像软件自检，不够像真实 SoC memory transaction 场景。

### 9.2 推荐修改

在 `pss_runtime.c` 中定义：

```c
#define PSS_MEM_LOG_BASE 0x20026000U
#define PSS_MEM_LOG_WORDS 16U
```

修改 memory write/check：

```c
static void pss_soc_mem_write(unsigned int slot, unsigned int data)
{
    unsigned int index = slot & 0xfU;
    REG32(PSS_MEM_LOG_BASE + index * 4U) = data & 0xffffU;
}

static void pss_soc_mem_check(unsigned int slot, unsigned int expected)
{
    unsigned int index = slot & 0xfU;
    unsigned int observed = REG32(PSS_MEM_LOG_BASE + index * 4U) & 0xffffU;
    unsigned int exp = expected & 0xffffU;

    if (observed != exp) {
        printf("PSS WJ100 MEM mismatch slot=%u exp=0x%04x obs=0x%04x\n",
               index, exp, observed);
        pss_soc_fail();
    }
}
```

注意：先确认该地址不与 DMA buffer、stack、heap、test runtime 区域冲突。

### 9.3 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_mixed_a SEED=456 bash ./scripts/run_real_core_vcs.sh
```

通过标准：

```text
1. MEM_WRITE/MEM_CHECK 不失败；
2. AHB monitor 能观察到 0x20026000 附近访问；
3. 原有 DMA 不被破坏；
4. case PASS。
```

---

## 10. P2 后续增强：direct-C trace

### 10.1 背景

legacy Python flow 可以生成：

```text
scenario_trace.json
uart_expected.json
```

direct-C 默认路径没有等价 trace。

### 10.2 推荐轻量方案

不要让 Python 重新参与 C 生成。只做后处理：

```text
generated C
  -> parse pss_soc_direct_action(op,p0,p1)
  -> scenario_trace.json
```

新增脚本：

```text
wujian_soc_pss/pss_st/scripts/extract_direct_c_trace.py
```

输入：

```bash
--generated-c "$GENERATED_C"
--out "$TRACE_DIR/scenario_trace.json"
```

输出：

```json
[
  {"idx": 0, "op": "PSS_SOC_UART_TX", "arg0": "0x55", "arg1": "0x0"},
  {"idx": 1, "op": "PSS_SOC_TIMER_POLL", "arg0": "0x80", "arg1": "0x0"}
]
```

### 10.3 验收标准

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_mixed_a SEED=456 bash ./scripts/run_real_core_vcs.sh
cat build/trace_*/scenario_trace.json
```

通过标准：

```text
1. direct-C flow 输出 scenario_trace.json；
2. trace 只用于报告，不参与生成 C；
3. 不破坏 direct-C 主流程。
```

---

## 11. P2 后续增强：action-level coverage

### 11.1 建议在 `wj100_sw_runtime_mgr.svh` 中加入 covergroup

示例：

```systemverilog
covergroup sw_action_cg;
    cp_op: coverpoint last_op[7:0] {
        bins uart_tx  = {8'h00};
        bins uart_rx  = {8'h01};
        bins timer    = {8'h02};
        bins mem_wr   = {8'h03};
        bins mem_ck   = {8'h04};
        bins dma      = {8'h05};
    }

    cp_arg0_low: coverpoint last_arg0[7:0];

    cross cp_op, cp_arg0_low;
endgroup
```

注意 enum 数值必须与 `pss_runtime.h` 中 `pss_soc_op_t` 一致。

### 11.2 采样位置

runtime 写入顺序建议为：

```text
OP -> ARG0 -> ARG1 -> STAGE_ACTION
```

UVM 在看到 `STAGE_ACTION` 时采样。此时 `last_op/last_arg0/last_arg1` 已经更新。

---

## 12. P2 后续增强：新增 GPIO action

### 12.1 修改 runtime enum

在 `pss_runtime.h` 中增加：

```c
PSS_SOC_GPIO_TOGGLE
```

### 12.2 修改 runtime 函数

```c
#define GPIO0_BASE         0x50006000U
#define GPIO_SWPORTA_DR    0x00U
#define GPIO_SWPORTA_DDR   0x04U

static void pss_soc_gpio_toggle(unsigned int mask)
{
    unsigned int m = mask & 0xffU;
    REG32(GPIO0_BASE + GPIO_SWPORTA_DDR) |= m;
    REG32(GPIO0_BASE + GPIO_SWPORTA_DR)  ^= m;
}
```

### 12.3 修改 dispatch

```c
case PSS_SOC_GPIO_TOGGLE:
    pss_soc_gpio_toggle(action->p0);
    stats->gpio_toggle++;
    break;
```

需要同步扩展：

```text
pss_soc_stats_t
pss_soc_expected_t
pss_soc_direct_expect()
pss_soc_finalize()
signature 编码或报告
```

### 12.4 修改 PSS

```pss
action gpio_toggle_a {
    rand bit[8] mask;
    constraint mask in [1..255];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_GPIO_TOGGLE, {{mask}}, 0);
    """;
};
```

然后加入 `soc_random_window_a` 的 `select` 中。

---

## 13. 建议实施顺序

### 第一阶段：稳定 direct-C 编译链路

只改：

```text
wujian_soc_pss/pss_st/scripts/run_real_core_vcs.sh
```

完成：

```text
1. wrapper 不依赖同名 header；
2. header/macro patch 幂等；
3. 使用 clean generated case dir；
4. 不无条件编译 Perspec 原始输出目录所有 .c。
```

验收：

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_mixed_a SEED=456 bash ./scripts/run_real_core_vcs.sh
PSS_FLOW_MODE=legacy_python TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

---

### 第二阶段：增强 runtime/UVM 同步

修改：

```text
sw_runtime_sync.h
pss_runtime.c
wj100_sw_runtime_mgr.svh
相关 cfg 文件
```

完成：

```text
1. 增加 OP/ARG0/ARG1 mailbox；
2. runtime 每次 action 前写 op/arg0/arg1；
3. sw_runtime_mgr 捕获并打印；
4. UVM 能在 sim.log 中看到 action 参数。
```

---

### 第三阶段：增强检查与报告

完成：

```text
1. 解码 signature；
2. 打印 action count；
3. 用 signature summary 补强 PSS case 验证结果；
4. 修 DMA status mask；
5. memory log 改固定 DSRAM 地址。
```

---

### 第四阶段：coverage 与外设扩展

完成：

```text
1. direct-C scenario_trace.json；
2. action-level coverage；
3. GPIO action；
4. 后续 WDT/RTC/PWM action。
```

---

## 14. Codex 执行约束

Codex 修改时必须遵守：

```text
1. 不要修改 wujian100_open RTL；
2. 不要重构 UVM env 主体；
3. 不要删除 legacy_python flow；
4. 不要删除 pss_top_legacy.pss；
5. 不要删除 generate_wj100_real_core_c.py；
6. 第一阶段只修 run_real_core_vcs.sh；
7. 每阶段修改后都必须保证 direct_c smoke 可以运行；
8. 修改 runtime enum 时必须同步 stats/expected/signature/dispatch；
9. 修改 mailbox 地址时必须同步 C 端和 SV 端；
10. 不要让 Python 重新承担 PSS-to-C 生成职责，Python 只能作为 trace/report 后处理。
```

---

## 15. 最小可执行任务给 Codex

第一阶段可直接给 Codex 的任务如下：

```text
请只修改 wujian_soc_pss/pss_st/scripts/run_real_core_vcs.sh，增强 direct_c 模式的 generated C 编译鲁棒性。

要求：
1. 修改 ensure_wrapper_main()，不要强制 include 与 generated C 同名的 .h；如果该 header 不存在，就生成 extern void ${PERSPEC_MAIN_FUNCTION}(void);。
2. 将 inject_runtime_header() 替换为幂等的 patch_runtime_header_once()，只补缺失的 PSS_TOP_ACTION_NAME、PSS_SEED_VALUE 和 #include "pss_runtime.h"，避免重复注入。
3. direct_c 分支不要直接使用 Perspec 原始输出目录作为最终 case 源码目录；将 find_generated_c() 找到的 C 复制到 CASE_SRC_DIR/wj100_pss_soc_case.c，只复制必要 header 和 runtime/support 文件到 CASE_SRC_DIR。
4. 不要无条件复制 Perspec 输出目录下所有 .c 文件。
5. 保持 legacy_python 分支不变。
6. 不修改 DUT、UVM、runtime、PSS 模型。
7. 完成后 direct_c smoke、direct_c mixed、legacy_python smoke 均应可运行。
```

---

## 16. 验收命令汇总

### direct-C smoke

```bash
cd wujian_soc_pss/pss_st

PSS_FLOW_MODE=direct_c \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

### direct-C mixed

```bash
PSS_FLOW_MODE=direct_c \
TOP_ACTION=scenario_soc_mixed_a \
SEED=456 \
bash ./scripts/run_real_core_vcs.sh
```

### direct-C DMA

```bash
PSS_FLOW_MODE=direct_c \
TOP_ACTION=scenario_soc_dma_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

### legacy fallback

```bash
PSS_FLOW_MODE=legacy_python \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

---

## 17. 预期最终效果

完成上述修改后，环境应达到：

```text
1. direct-C 主流程稳定；
2. Perspec generated C 编译链路不依赖偶然文件结构；
3. PSS action 参数可被 UVM 观察；
4. UVM 可报告每个 seed 的 action count；
5. DMA/memory 行为更适合作为 SoC-level 验证证据；
6. 后续可以自然扩展 coverage-driven 场景生成。
```

最终方法学表达可以收敛为：

```text
PSS 负责场景建模与约束求解；
Perspec 直接生成 C 调用；
pss_runtime 负责真实寄存器级软件行为；
E902 执行真实软件路径；
UVM 被动观测并统计 action/signature/coverage。
```
