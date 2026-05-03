# Wujian100 PSS Real-Core Flow 改造方案：从 Python 二次生成 C 切换为 Perspec Direct-C Realization

## 0. 文档目的

本文档用于指导 Codex / Claude Code / Cursor Agent 对当前仓库中的 `wujian_soc_pss/pss_st` 流程进行工程改造。

改造目标是将当前 PSS real-core 验证流从：

```text
pss_top.pss
  -> Perspec generate
  -> perspec_sv_test.c
  -> Python 正则解析 Perspec C 输出
  -> 二次生成 wj100_pss_soc_case.c
  -> RISC-V GCC 编译 test.pat
  -> UVM 装载 ISRAM
  -> E902 real-core 执行
  -> UVM monitor/checker 被动检查
```

改为：

```text
pss_top.pss
  -> Perspec Direct-C Realization
  -> 直接生成调用 pss_runtime API 的 C testcase
  -> RISC-V GCC 编译 test.pat
  -> UVM 装载 ISRAM
  -> E902 real-core 执行
  -> UVM monitor/checker 被动检查
```

核心原则：

```text
去掉 Python 作为 PSS-to-C 核心映射层；
保留 PSS 场景建模；
保留 E902 real-core 执行；
保留 UVM 被动检查；
保留 legacy Python flow 作为 fallback。
```

---

## 1. 当前验证方法概述

当前仓库使用的是 **PSS + real-core software-driven + UVM passive checking** 的 SoC 验证方法。

其核心思想不是让 UVM sequence 直接替 CPU 发总线访问，而是：

```text
PSS 负责生成 SoC 级抽象场景
    ↓
场景转换为 bare-metal C 软件
    ↓
真实 E902 CPU 取指执行
    ↓
CPU 通过 AHB/APB 访问 UART / Timer / Memory / DMA 等外设
    ↓
UVM monitor / checker / scoreboard 从外部被动观察和检查
```

这种方法保留了 SoC 验证中的关键路径：

```text
真实 CPU 取指
真实软件执行
真实地址映射
真实总线访问
真实外设寄存器行为
真实 UVM 外部观测
```

因此，本次改造不应改变验证方法本身，只应清理 PSS-to-C 的实现链路。

---

## 2. 当前流程存在的问题

### 2.1 Python 承担了不必要的核心映射职责

当前流程大致为：

```text
pss_top.pss
   ↓ Perspec generate
perspec_sv_test.c
   ↓ scripts/generate_wj100_real_core_c.py
wj100_pss_soc_case.c
   ↓ build_sw.sh / RISC-V GCC
test.pat
   ↓ UVM base_test preload
E902 execute
```

其中 `generate_wj100_real_core_c.py` 主要做：

```text
1. 正则解析 Perspec 生成的 perspec_sv_test.c；
2. 提取 pss_soc_uart_tx / pss_soc_timer_poll / pss_soc_dma_memcpy 等函数调用；
3. 重新生成 wujian100 可编译的 bare-metal C testcase；
4. 生成 scenario_trace.json / uart_expected.json 等辅助输出。
```

这导致 PSS-to-C 的核心 realization 被拆成了两段：

```text
PSS -> Perspec C
Perspec C -> Python -> new C
```

但 PSS/Perspec 本身支持 target C realization，PSS action 可以直接映射为 C 代码或 target C function 调用。因此 Python 不应作为 PSS-to-C 的核心映射层。

### 2.2 正则解析 Perspec 输出格式不稳定

当前 Python 依赖对 Perspec 输出 C 文件的格式进行正则匹配，例如匹配：

```c
pss_soc_uart_tx(...);
pss_soc_timer_poll(...);
pss_soc_mem_write(...);
pss_soc_dma_memcpy(...);
```

风险是：

```text
如果 Perspec 版本升级；
如果输出 C 格式变化；
如果函数调用被包装为临时变量；
如果调用形式由 f(x) 变成 (void)f(x)；
如果参数从 literal 变成局部变量；
```

则 Python 正则解析可能失效。

这种依赖工具输出格式的二次解析，不适合作为论文/项目中的主流程。

### 2.3 PSS action 语义被 Python 部分重构

当前 PSS 中可能包含：

```text
boot
config_uart
config_timer
uart_tx
uart_rx_check
timer_poll
mem_write
mem_check
dma_memcpy
done
```

但 Python 只解析部分动态 action，例如：

```text
uart_tx
uart_rx_check
timer_poll
mem_write
mem_check
dma_memcpy
```

而 boot/config/finalize 等阶段由生成器固定插入。

这会导致：

```text
PSS 顶层 activity graph 中的完整语义
    与
最终 C testcase 的完整执行语义
并非完全一一对应。
```

工程上可以跑通，但方法论上不够干净。

### 2.4 论文表述复杂

当前方法在论文或答辩中需要解释：

```text
为什么 PSS 已经生成 C 之后，还要用 Python 再解析一次？
为什么不是直接 target C？
Python 解析是否会影响 PSS 场景语义？
```

这会削弱方法的清晰度。

改造后可以简化为：

```text
PSS action 通过 target C realization 直接生成 real-core 可执行软件；
runtime 层负责将 action 映射为寄存器访问；
UVM 层负责外部独立检查。
```

---

## 3. 本次改造目标

### 3.1 核心目标

将默认 flow 改成：

```text
PSS action
  -> exec body C / target C realization
  -> generated C directly calls pss_runtime API
  -> RISC-V GCC
  -> E902 real execution
  -> UVM passive checking
```

也就是说，PSS leaf action 直接生成类似如下 C 调用：

```c
pss_soc_direct_action(PSS_SOC_UART_TX, payload, 0);
pss_soc_direct_action(PSS_SOC_TIMER_POLL, load_count, 0);
pss_soc_direct_action(PSS_SOC_DMA_MEMCPY, slot, words);
pss_soc_finalize_direct();
```

### 3.2 保留内容

必须保留：

```text
1. wujian100_open DUT RTL；
2. dv/uvm_st UVM 验证环境；
3. E902 real-core execution；
4. pss_runtime.h / pss_runtime.c；
5. UVM monitor/checker/scoreboard；
6. legacy Python flow 作为 fallback。
```

### 3.3 不做的事情

第一阶段不要做：

```text
1. 不要改 UVM checker 结构；
2. 不要引入 JSON trace 与 UVM expected trace 强绑定；
3. 不要大规模重构 pss_runtime.c；
4. 不要删除 generate_wj100_real_core_c.py；
5. 不要改 DUT RTL；
6. 不要改 wujian100_open SDK；
7. 不要改 dv/uvm_st 的 monitor/checker/scoreboard 主结构。
```

本次任务是 **PSS realization path cleanup**，不是整体验证环境重构。

---

## 4. 改造前后架构对比

### 4.1 改造前

```text
┌──────────────────────────────┐
│          pss_top.pss          │
│ action / constraint / graph   │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│       Perspec generate        │
│ produces perspec_sv_test.c    │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│ generate_wj100_real_core_c.py │
│ regex parse and regenerate C  │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│      wj100_pss_soc_case.c     │
│ static pss_soc_action_t[]     │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│        pss_runtime.c          │
│ action table interpreter      │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│      E902 real execution      │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│      UVM passive checking     │
└──────────────────────────────┘
```

### 4.2 改造后

```text
┌──────────────────────────────┐
│          pss_top.pss          │
│ action / constraint / graph   │
│ exec body C realization       │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│       Perspec generate        │
│ directly emits target C       │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│  generated C testcase         │
│ direct pss_runtime API calls  │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│        pss_runtime.c          │
│ direct_action -> execute      │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│      E902 real execution      │
└──────────────┬───────────────┘
               ↓
┌──────────────────────────────┐
│      UVM passive checking     │
└──────────────────────────────┘
```

---

## 5. 建模原则

### 5.1 不建模完整 RTL，只建模验证动作

PSS 中不应重新建模 UART/Timer/DMA 的完整 RTL 行为。

不推荐：

```text
uart_shift_register_model
uart_fifo_pointer_model
timer_counter_model
dma_state_machine_model
```

推荐：

```text
uart_config_a
uart_tx_a
uart_rx_check_a
timer_config_a
timer_poll_a
mem_write_a
mem_check_a
dma_memcpy_a
done_a
```

原因：

```text
PSS 层描述“软件想要执行什么验证动作”；
runtime 层描述“动作如何转换成寄存器访问”；
RTL 层执行真实硬件行为；
UVM 层独立观察和检查。
```

### 5.2 primitive action、composite action、top scenario 分层

推荐结构：

```text
pss_top.pss
│
├── primitive actions
│   ├── boot_soc_a
│   ├── uart_config_a
│   ├── timer_config_a
│   ├── uart_tx_a
│   ├── uart_rx_check_a
│   ├── timer_poll_a
│   ├── mem_write_a
│   ├── mem_check_a
│   ├── dma_memcpy_a
│   └── done_a
│
├── composite actions
│   ├── uart_tx_rx_pair_a
│   ├── mem_write_check_pair_a
│   ├── timer_then_mem_pair_a
│   ├── dma_then_mem_pair_a
│   └── soc_random_window_a
│
└── top scenarios
    ├── scenario_soc_smoke_a
    ├── scenario_soc_mixed_a
    └── scenario_soc_dma_smoke_a
```

解释：

```text
primitive action：
    对应一个 runtime API 调用或一类 atomic software operation。

composite action：
    组合多个 primitive action，形成常用行为片段。

top scenario：
    组合 boot/config/composite/random_window/done，形成 SoC 级测试场景。
```

### 5.3 顶层组合能力必须保留

direct-C realization 不会破坏顶层组合能力。

PSS 的组合发生在 activity graph 层，例如：

```pss
action scenario_soc_mixed_a {
    boot_soc_a boot;
    uart_config_a uart_cfg;
    timer_config_a timer_cfg;
    soc_random_window_a win0;
    soc_random_window_a win1;
    done_a done;

    activity {
        do boot;
        do uart_cfg;
        do timer_cfg;
        do win0;
        do win1;
        do done;
    }
}
```

每个 leaf action 的 `exec body C` 只是该 action 的 realization。

Perspec 仍然会：

```text
先求解 activity graph；
再将被调度到的 leaf action 展开为对应 C 代码。
```

---

## 6. 文件级修改计划

### 6.1 不修改的目录/文件

原则上不修改：

```text
wujian100_open/
wujian_soc_pss/dv/uvm_st/env/
wujian_soc_pss/dv/uvm_st/test/
wujian_soc_pss/dv/uvm_st/tb/
wujian_soc_pss/dv/uvm_st/filelist/
```

除非编译暴露出必要 include path 问题，否则第一阶段不要动 UVM 环境。

### 6.2 必须修改的文件

```text
wujian_soc_pss/pss_st/model/pss_top.pss
wujian_soc_pss/pss_st/runtime/pss_runtime.h
wujian_soc_pss/pss_st/runtime/pss_runtime.c
wujian_soc_pss/pss_st/scripts/run_real_core_vcs.sh
wujian_soc_pss/pss_st/README.md
```

### 6.3 保留但降级为 fallback 的文件

```text
wujian_soc_pss/pss_st/scripts/generate_wj100_real_core_c.py
```

该脚本不要删除。只在：

```bash
PSS_FLOW_MODE=legacy_python
```

时使用。

---

## 7. `pss_top.pss` 修改方案

### 7.1 当前模式

当前 leaf action 可能类似：

```pss
action core_uart_tx_a {
    rand bit[8] payload;

    exec body {
        comp.pss_soc_uart_tx(payload);
    }
}
```

这种方式依赖 Perspec 输出某种 C/SV bridge，然后 Python 再解析。

### 7.2 目标模式：leaf action 直接 `exec body C`

推荐将 leaf action 改为：

```pss
action core_uart_tx_a {
    rand bit[8] payload;

    constraint payload in [1..255];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_UART_TX, {{payload}}, 0);
    """;
}
```

这里推荐统一调用：

```c
pss_soc_direct_action(op, p0, p1);
```

而不是让每个 PSS action 分别调用：

```c
pss_soc_uart_tx(payload);
pss_soc_timer_poll(load);
pss_soc_dma_memcpy(slot, words);
```

原因：

```text
1. 对 pss_runtime.c 改动最小；
2. 不需要暴露原来 static leaf function；
3. 可以复用已有 pss_soc_execute_action()；
4. 方便 direct-C flow 和 legacy flow 共享统计、检查、finalize 逻辑；
5. PSS 层只需知道 op/p0/p1，不需知道底层实现细节。
```

### 7.3 示例：UART TX

```pss
action core_uart_tx_a {
    rand bit[8] payload;

    constraint payload in [1..255];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_UART_TX, {{payload}}, 0);
    """;
}
```

### 7.4 示例：UART RX Check

```pss
action core_uart_rx_check_a {
    rand bit[8] payload;

    constraint payload in [1..255];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_UART_RX_CHECK, {{payload}}, 0);
    """;
}
```

### 7.5 示例：Timer Poll

```pss
action timer_poll_a {
    rand bit[16] load_count;

    constraint load_count in [64..1024];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_TIMER_POLL, {{load_count}}, 0);
    """;
}
```

### 7.6 示例：Memory Write

```pss
action soc_mem_write_a {
    rand bit[8] slot;
    rand bit[16] data;

    constraint slot in [0..7];
    constraint data in [1..65535];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_MEM_WRITE, {{slot}}, {{data}});
    """;
}
```

### 7.7 示例：Memory Check

```pss
action soc_mem_check_a {
    rand bit[8] slot;
    rand bit[16] data;

    constraint slot in [0..7];
    constraint data in [1..65535];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_MEM_CHECK, {{slot}}, {{data}});
    """;
}
```

### 7.8 示例：DMA Memcpy

```pss
action dma_memcpy_a {
    rand bit[8] slot;
    rand bit[8] words;

    constraint slot in [0..7];
    constraint words in [1..8];

    exec body C = """
        pss_soc_direct_action(PSS_SOC_DMA_MEMCPY, {{slot}}, {{words}});
    """;
}
```

### 7.9 示例：Boot

boot action 可以直接调用 runtime 的 boot 函数：

```pss
action boot_soc_a {
    exec body C = """
        pss_soc_boot("pss_direct_c", "unknown_seed");
    """;
}
```

如果后续希望把 `TOP_ACTION` 和 `SEED` 传进去，可以由脚本生成宏：

```c
#define PSS_TOP_ACTION_NAME "scenario_soc_mixed_a"
#define PSS_SEED_VALUE      "123"
```

然后 PSS 生成：

```pss
action boot_soc_a {
    exec body C = """
        pss_soc_boot(PSS_TOP_ACTION_NAME, PSS_SEED_VALUE);
    """;
}
```

第一阶段建议先用固定字符串，降低风险。

### 7.10 示例：Done

done action 调用 direct finalize：

```pss
action done_a {
    exec body C = """
        pss_soc_finalize_direct();
    """;
}
```

### 7.11 Include 问题

Perspec 生成的 C 文件必须能看到：

```c
#include "pss_runtime.h"
```

优先方案：

```pss
exec declaration C = """
#include "pss_runtime.h"
""";
```

如果 Perspec 当前版本不支持该语法，则在 `run_real_core_vcs.sh` 中对生成 C 文件补 include：

```bash
if ! grep -q '#include "pss_runtime.h"' "$GENERATED_C"; then
    tmp="$GENERATED_C.tmp"
    {
        echo '#include "pss_runtime.h"'
        cat "$GENERATED_C"
    } > "$tmp"
    mv "$tmp" "$GENERATED_C"
fi
```

这属于轻量 postprocess，可以接受。

---

## 8. `pss_runtime.h` 修改方案

### 8.1 新增 direct-C flow API

在 `pss_runtime.h` 中增加：

```c
void pss_soc_direct_action(unsigned int op, unsigned int p0, unsigned int p1);
void pss_soc_finalize_direct(void);
```

若当前 enum 已存在，复用原 enum：

```c
typedef enum {
    PSS_SOC_UART_TX = 0,
    PSS_SOC_UART_RX_CHECK,
    PSS_SOC_TIMER_POLL,
    PSS_SOC_MEM_WRITE,
    PSS_SOC_MEM_CHECK,
    PSS_SOC_DMA_MEMCPY
} pss_soc_op_t;
```

如果 enum 值当前不是从 0 开始，保持原值，不要随意改，避免 legacy flow 行为变化。

### 8.2 不要暴露所有 static leaf function

不建议将以下函数全部改成 public：

```c
pss_soc_uart_tx()
pss_soc_uart_rx_check()
pss_soc_timer_poll()
pss_soc_mem_write()
pss_soc_mem_check()
pss_soc_dma_memcpy()
```

推荐仍由 `pss_soc_execute_action()` 统一调度。

---

## 9. `pss_runtime.c` 修改方案

### 9.1 目标

利用已有：

```c
pss_soc_execute_action(const pss_soc_action_t *action, pss_soc_stats_t *stats);
pss_soc_finalize(const pss_soc_stats_t *stats, const pss_soc_expected_t *expected);
```

新增 direct wrapper：

```c
pss_soc_direct_action(op, p0, p1)
pss_soc_finalize_direct()
```

使 direct-C 生成的代码可以直接调用统一入口。

### 9.2 示例实现

注意：字段名需要以实际 `pss_soc_stats_t` 和 `pss_soc_expected_t` 定义为准，Codex 需要检查现有结构体字段名后再修改。

示例：

```c
static pss_soc_stats_t g_direct_stats;
static pss_soc_expected_t g_direct_expected;

static void pss_soc_direct_expect(unsigned int op)
{
    switch ((pss_soc_op_t)op) {
    case PSS_SOC_UART_TX:
        g_direct_expected.uart_tx_count++;
        break;
    case PSS_SOC_UART_RX_CHECK:
        g_direct_expected.uart_rx_check_count++;
        break;
    case PSS_SOC_TIMER_POLL:
        g_direct_expected.timer_poll_count++;
        break;
    case PSS_SOC_MEM_WRITE:
        g_direct_expected.mem_write_count++;
        break;
    case PSS_SOC_MEM_CHECK:
        g_direct_expected.mem_check_count++;
        break;
    case PSS_SOC_DMA_MEMCPY:
        g_direct_expected.dma_memcpy_count++;
        break;
    default:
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
```

### 9.3 更稳妥的 expected 统计策略

如果 `pss_soc_execute_action()` 内部已经更新 `stats`，direct flow 只需要维护 expected。

如果当前 Python 生成 C 时会静态生成 expected count，例如：

```c
pss_soc_expected_t expected = {
    .uart_tx_count = 2,
    .timer_poll_count = 1,
    ...
};
```

则 direct flow 中可以通过 `pss_soc_direct_action()` 动态统计 expected count。

这种方式等价于：

```text
每执行一个 action，就记录一个 expected action。
```

优点：

```text
不需要提前知道 action list；
不需要 Python 统计 action 数量；
不需要额外生成 expected struct；
适合 Perspec 直接展开 C 代码的模式。
```

### 9.4 direct flow 初始化

需要确认全局静态变量默认清零是否满足需求。

如果希望更清晰，可以新增：

```c
void pss_soc_direct_init(void)
{
    memset(&g_direct_stats, 0, sizeof(g_direct_stats));
    memset(&g_direct_expected, 0, sizeof(g_direct_expected));
}
```

然后 boot action 中调用：

```c
pss_soc_direct_init();
pss_soc_boot(...);
```

但若 bare-metal C library 对 `memset` 可用性不确定，直接手写清零或依赖 BSS 初始化即可。

第一阶段建议：

```text
先依赖静态 BSS 默认清零；
不额外引入 memset。
```

---

## 10. `run_real_core_vcs.sh` 修改方案

### 10.1 新增 flow mode

在脚本开头加入：

```bash
PSS_FLOW_MODE="${PSS_FLOW_MODE:-direct_c}"
```

支持：

```text
direct_c       默认新流程
legacy_python 旧流程 fallback
```

### 10.2 direct_c 流程

伪代码：

```bash
if [ "$PSS_FLOW_MODE" = "direct_c" ]; then
    echo "[run] Using PSS direct-C realization flow"

    perspec generate \
        -pss "$MODEL_DIR/pss_top.pss" \
        -top_action "$TOP_ACTION" \
        -seed "$SEED" \
        -target_dir "$PERSPEC_TARGET_DIR" \
        > "$PERSPEC_LOG" 2>&1

    GENERATED_C="$(find "$PERSPEC_TARGET_DIR" -type f -name '*.c' | head -n 1)"

    if [ -z "$GENERATED_C" ]; then
        echo "[error] Cannot locate Perspec generated C testcase"
        echo "[error] Check $PERSPEC_LOG"
        exit 1
    fi

    cp "$RUNTIME_DIR/pss_runtime.h" "$(dirname "$GENERATED_C")/pss_runtime.h"
    cp "$RUNTIME_DIR/pss_runtime.c" "$(dirname "$GENERATED_C")/pss_runtime.c"

    if ! grep -q '#include "pss_runtime.h"' "$GENERATED_C"; then
        tmp="$GENERATED_C.tmp"
        {
            echo '#include "pss_runtime.h"'
            cat "$GENERATED_C"
        } > "$tmp"
        mv "$tmp" "$GENERATED_C"
    fi

    "$WJ100_DV_ROOT/run_vcs.sh" \
        --out-dir "$SIM_OUT_DIR" \
        --testname wj100_pss_soc_test \
        --sw-test "$GENERATED_C"
fi
```

### 10.3 C 文件定位策略

不要假设 Perspec 生成的 C 文件一定叫：

```text
perspec_sv_test.c
```

建议实现一个函数：

```bash
find_generated_c() {
    local dir="$1"

    # 优先选择带 main 的 C 文件
    local c
    c="$(grep -Rsl "int main" "$dir" --include='*.c' | head -n 1 || true)"
    if [ -n "$c" ]; then
        echo "$c"
        return 0
    fi

    # 次选带 pss_soc_direct_action 的 C 文件
    c="$(grep -Rsl "pss_soc_direct_action" "$dir" --include='*.c' | head -n 1 || true)"
    if [ -n "$c" ]; then
        echo "$c"
        return 0
    fi

    # 最后退化为第一个 C 文件
    find "$dir" -type f -name '*.c' | head -n 1
}
```

然后：

```bash
GENERATED_C="$(find_generated_c "$PERSPEC_TARGET_DIR")"
```

### 10.4 legacy_python 分支

保留原逻辑：

```bash
if [ "$PSS_FLOW_MODE" = "legacy_python" ]; then
    echo "[run] Using legacy Python C generator flow"

    perspec generate ...

    python3 "$SCRIPT_DIR/generate_wj100_real_core_c.py" \
        --perspec-c "$PERSPEC_TARGET_DIR/perspec_sv_test.c" \
        --out "$GENERATED_C" \
        --trace-dir "$TRACE_DIR" \
        --vector-dir "$VECTOR_DIR" \
        --top-action "$TOP_ACTION"

    "$WJ100_DV_ROOT/run_vcs.sh" \
        --out-dir "$SIM_OUT_DIR" \
        --testname wj100_pss_soc_test \
        --sw-test "$GENERATED_C"
fi
```

### 10.5 参数检查

脚本应对非法 mode 报错：

```bash
case "$PSS_FLOW_MODE" in
    direct_c|legacy_python)
        ;;
    *)
        echo "[error] Unknown PSS_FLOW_MODE=$PSS_FLOW_MODE"
        echo "[error] Supported: direct_c, legacy_python"
        exit 1
        ;;
esac
```

### 10.6 Perspec 命令参数不确定性

Codex 必须先检查当前 Perspec 命令支持：

```bash
perspec generate -help
```

如果当前 `perspec generate` 默认已经生成 C，则沿用当前参数。

如果需要指定 C target，Codex 应根据 `-help` 输出添加对应选项，例如可能是：

```text
-target c
-lang C
-test_language C
-output_c
```

不要盲目写死未知参数。

---

## 11. README 修改方案

修改 `wujian_soc_pss/pss_st/README.md`。

### 11.1 需要说明新旧两种 flow

增加：

```markdown
## PSS Flow Mode

The PSS real-core flow supports two modes:

### direct_c mode

Default mode.

Perspec directly realizes PSS actions into target C code. The generated C testcase calls `runtime/pss_runtime.*` APIs, and is compiled by the existing `dv/uvm_st` software build flow.

```bash
PSS_FLOW_MODE=direct_c \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

### legacy_python mode

Fallback mode.

Perspec first generates an intermediate C file. Then `scripts/generate_wj100_real_core_c.py` parses the intermediate output and regenerates a Wujian100 bare-metal testcase.

```bash
PSS_FLOW_MODE=legacy_python \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```
```

### 11.2 需要说明新流程的分层

增加：

```markdown
In `direct_c` mode, the flow is:

```text
pss_top.pss
  -> Perspec target C generation
  -> generated C calls pss_soc_direct_action()
  -> pss_runtime.c dispatches action to real register operations
  -> E902 executes the testcase
  -> UVM monitors/checkers passively validate behavior
```

PSS remains responsible for scenario modeling and action scheduling.  
`pss_runtime.c` remains responsible for SoC register-level realization.  
UVM remains responsible for passive observation, checking, and coverage.
```

---

## 12. 验收标准

### 12.1 静态检查

#### 12.1.1 默认路径不应调用 Python generator

```bash
grep -n "generate_wj100_real_core_c.py" \
    wujian_soc_pss/pss_st/scripts/run_real_core_vcs.sh
```

允许出现在 `legacy_python` 分支，不允许出现在 `direct_c` 默认路径。

#### 12.1.2 PSS 文件应包含 direct C realization

```bash
grep -R "exec body C" -n wujian_soc_pss/pss_st/model/pss_top.pss
```

应能看到 UART、Timer、Memory、DMA、done 等 action 的 `exec body C`。

#### 12.1.3 runtime 应包含 direct API

```bash
grep -R "pss_soc_direct_action" -n wujian_soc_pss/pss_st/runtime
grep -R "pss_soc_finalize_direct" -n wujian_soc_pss/pss_st/runtime
```

### 12.2 smoke case

运行：

```bash
cd wujian_soc_pss/pss_st

PSS_FLOW_MODE=direct_c \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

通过标准：

```text
1. Perspec generate 成功；
2. 脚本能够定位到 Perspec 生成的 C testcase；
3. 生成 C 能被当前 build_sw.sh / RISC-V GCC 编译；
4. test.pat 能被 UVM base_test 装载；
5. E902 能执行；
6. UVM scoreboard/checker 不报 fatal/error；
7. sim log 中出现原有 PASS / done 标志；
8. direct_c 路径没有调用 generate_wj100_real_core_c.py。
```

### 12.3 mixed case

运行：

```bash
PSS_FLOW_MODE=direct_c \
TOP_ACTION=scenario_soc_mixed_a \
SEED=456 \
bash ./scripts/run_real_core_vcs.sh
```

通过标准：

```text
1. UART checker 不报错；
2. Timer checker 不报错；
3. DMA checker 若场景触发 DMA，不报错；
4. sw_runtime_mgr 能看到 start/stage/finalize/done；
5. regression exit code 为 0。
```

### 12.4 fallback flow

运行：

```bash
PSS_FLOW_MODE=legacy_python \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

通过标准：

```text
1. legacy Python flow 仍可运行；
2. 行为与改造前保持一致；
3. 作为 direct_c 失败时的回退路径。
```

---

## 13. 风险分析

### 13.1 Perspec 生成的 C 文件没有 `main()`

风险：

```text
Perspec direct-C 输出可能不是完整 standalone C testcase，
而是某种 wrapper 或片段。
```

应对：

```text
1. 检查 Perspec generate -help；
2. 确认 target C testcase 生成方式；
3. 如果没有 main，可增加一个很薄的 C wrapper；
4. wrapper 只调用 Perspec 生成的入口函数，不重新解析 action。
```

可接受 wrapper 示例：

```c
#include "pss_runtime.h"

extern void perspec_test_entry(void);

int main(void)
{
    perspec_test_entry();
    return 0;
}
```

注意：wrapper 可以接受；但不要回到 Python 正则解析 action 的老路。

### 13.2 Perspec 生成 C 中包含 host API

风险：

```text
生成 C 可能包含 printf / malloc / file IO / host scheduler 等裸机不支持的内容。
```

应对：

```text
1. PSS exec body C 中只写 pss_runtime API；
2. 避免生成文件 IO、malloc、pthread 等 host API；
3. 如果生成 C 中有 printf，确认当前 bare-metal libc 是否支持；
4. 如不支持，关闭或宏替换 printf。
```

### 13.3 include path 不正确

风险：

```text
generated C 找不到 pss_runtime.h。
```

应对：

```text
1. 脚本把 pss_runtime.h/c 复制到 generated C 同目录；
2. 或修改 build_sw.sh include path；
3. 第一阶段推荐复制到同目录，降低影响范围。
```

### 13.4 enum 值不一致

风险：

```text
PSS 中使用 PSS_SOC_UART_TX 等 enum；
生成 C 编译时必须能看到这些宏/枚举定义。
```

应对：

```text
1. generated C 必须 include pss_runtime.h；
2. 不要在 PSS 中手写数字 op 值；
3. 不要重复定义 enum；
4. 统一以 pss_runtime.h 为单一来源。
```

### 13.5 expected count 统计不一致

风险：

```text
legacy flow 由 Python 预先生成 expected count；
direct flow 需要 runtime 动态统计 expected count；
如果 direct_action 中统计逻辑错误，finalize 可能误报。
```

应对：

```text
1. direct_action 每执行一次 action，就更新 expected count；
2. execute_action 更新实际 stats；
3. finalize_direct 调用原 pss_soc_finalize()；
4. smoke case 先覆盖每类 action 一次；
5. mixed case 再覆盖随机组合。
```

### 13.6 boot/config/done 顺序不正确

风险：

```text
如果 PSS 顶层 scenario 中没有明确 boot/config/done 顺序，
direct-C 会真实按 PSS 求解顺序生成 C，
可能暴露原来 Python 固定插入 config 所掩盖的问题。
```

应对：

```text
1. 顶层 scenario 必须显式包含 boot/config/done；
2. activity 中明确 boot -> config -> random windows -> done；
3. 不要依赖脚本固定插入 boot/config/finalize。
```

这既是风险，也是改造价值所在：PSS 模型本身应完整表达执行顺序。

### 13.7 与 UVM sw_runtime_mgr 的 stage 同步弱化

风险：

```text
如果 direct flow 只调用 pss_soc_direct_action()，
但没有写 sw_stage mailbox，
UVM sw_runtime_mgr 可能观察不到 action stage。
```

应对：

检查 `pss_soc_execute_action()` 或 leaf runtime function 中是否已有 stage 写入。

如果没有，建议在 `pss_soc_direct_action()` 中加入轻量 stage 写入：

```c
wj100_sw_test_stage(WJ100_SW_STAGE_ACTION | ((unsigned int)op & 0xffu));
pss_soc_execute_action(&action, &g_direct_stats);
```

第一阶段至少应保持原 legacy flow 的 stage 可见性。

### 13.8 direct-C 与 legacy flow 行为不完全一致

风险：

```text
legacy flow 可能固定插入 pss_soc_uart_config() / pss_soc_timer_prepare()；
direct-C 依赖 PSS 顶层 action 显式调度 config。
```

应对：

```text
1. 确认 scenario_soc_smoke_a 和 scenario_soc_mixed_a 都显式包含 config_uart_a/config_timer_a；
2. 如果原 PSS 模型中 config action 只是空调用，需改成 exec body C；
3. 不要在脚本中再次隐式插入 config，避免语义分裂。
```

---

## 14. 回退策略

如果 direct_c flow 失败，可以立即回退：

```bash
PSS_FLOW_MODE=legacy_python \
TOP_ACTION=scenario_soc_smoke_a \
SEED=123 \
bash ./scripts/run_real_core_vcs.sh
```

要求：

```text
1. 不删除 legacy generator；
2. 不破坏 legacy run path；
3. 所有 direct-C 修改都应是增量式；
4. runtime 新增 direct API 不应改变原 pss_soc_execute_action() 行为。
```

---

## 15. 推荐实施顺序

### Step 1：检查 Perspec 命令

```bash
perspec generate -help
```

确认当前版本如何生成 target C。

### Step 2：给 runtime 增加 direct API

修改：

```text
runtime/pss_runtime.h
runtime/pss_runtime.c
```

新增：

```c
void pss_soc_direct_action(unsigned int op, unsigned int p0, unsigned int p1);
void pss_soc_finalize_direct(void);
```

先确保 legacy flow 编译不受影响。

### Step 3：改一个最小 PSS action 做实验

先只改 smoke 相关最小 action，例如：

```text
boot_soc_a
config_uart_a
config_timer_a
core_uart_tx_a
core_uart_rx_check_a
done_a
```

用 `scenario_soc_smoke_a` 跑通。

### Step 4：修改 run_real_core_vcs.sh 支持 direct_c / legacy_python

默认：

```bash
PSS_FLOW_MODE=direct_c
```

保留：

```bash
PSS_FLOW_MODE=legacy_python
```

### Step 5：跑 smoke

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

### Step 6：扩展 Timer / Memory / DMA action

在 smoke 跑通后，再扩展：

```text
timer_poll_a
soc_mem_write_a
soc_mem_check_a
dma_memcpy_a
soc_random_window_a
scenario_soc_mixed_a
scenario_soc_dma_smoke_a
```

### Step 7：跑 mixed 和 legacy fallback

```bash
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_mixed_a SEED=456 bash ./scripts/run_real_core_vcs.sh

PSS_FLOW_MODE=legacy_python TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

---

## 16. Codex 修改要求汇总

Codex 执行时必须遵守：

```text
1. 不要改 DUT RTL。
2. 不要重构 UVM env/checker。
3. 不要删除 legacy Python generator。
4. 默认 flow 改为 direct_c。
5. direct_c 中不应调用 generate_wj100_real_core_c.py。
6. PSS leaf action 使用 exec body C 生成 pss_soc_direct_action()。
7. runtime 复用 pss_soc_execute_action()，不要复制 leaf action 实现。
8. 保持 scenario 顶层组合能力。
9. 添加 README 说明。
10. 添加明确的错误信息和 fallback mode。
```

---

## 17. 最终期望结果

改造完成后，工程主流程应变为：

```text
PSS 场景建模：
    pss_top.pss 中定义 primitive action、composite action、top scenario

PSS direct-C realization：
    每个 leaf action 直接生成 pss_soc_direct_action(op,p0,p1)

Runtime 映射：
    pss_soc_direct_action()
        -> pss_soc_execute_action()
        -> UART/Timer/Memory/DMA register operation

Real-core 执行：
    RISC-V GCC 编译 generated C
    UVM 装载 test.pat
    E902 真实执行

UVM 检查：
    AHB monitor
    UART checker
    Timer checker
    DMA checker
    sw_runtime_mgr
    scoreboard
```

这会把方法论从：

```text
PSS + Python glue + C runtime + UVM
```

收敛为：

```text
PSS direct-C realization + C runtime + UVM passive checking
```

工程复杂度更低，论文表达也更清晰。

---

## 18. 可直接交给 Codex 的一句话任务

```text
请将 wujian_soc_pss/pss_st 的 PSS real-core flow 改造为 direct_c 默认流程：PSS leaf action 使用 exec body C 直接生成调用 pss_soc_direct_action(op,p0,p1) 和 pss_soc_finalize_direct() 的 target C 代码；pss_runtime.h/c 新增 direct wrapper 并复用现有 pss_soc_execute_action()/pss_soc_finalize()；run_real_core_vcs.sh 默认使用 Perspec 生成的 C testcase 进入 dv/uvm_st/run_vcs.sh --sw-test，保留 legacy_python flow 作为 fallback；不要改 DUT 和 UVM checker；更新 README；确保 scenario_soc_smoke_a 和 scenario_soc_mixed_a 的 direct_c 与 legacy_python 均可作为验收路径。
```
