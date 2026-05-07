# WJ100 SoC PSS C ST Example

这个实验把 `PSS` 场景求解接到 `wujian100_open` 的真实 `E902` SoC 执行链上。

## 目标

当前默认目标是把下面这条 `PSS + real-core + UVM passive checking` 链路稳定跑通：

- `PSS` 建模 `UART + Timer + Memory` 跨资源场景
- `Perspec` 随机求解 SoC 场景
- 默认直接生成调用 `runtime/pss_runtime.*` API 的 bare-metal C
- 用 `../dv/uvm_st` 装载程序并让真实 `E902` 执行
- `UVM` 保留 SoC 外部检查与 PASS/FAIL 收尾

## 当前覆盖的 SoC 资源

- `USI0/USI1 UART loopback`
  - `USI0` 作为 TX
  - `USI1` 作为 RX
  - 复用 `uvm_st` 里的 `usi_uart agent`
- `Timer1`
  - 通过 polling 等待状态位
- `Memory log`
  - 通过 bare-metal C 中的 `pss_mem_log[]` 做 write/check
- `DMA mem2mem`
  - 当前 direct-C runtime 把 DMA source/destination buffer 固定在 `DSRAM0/1/2` 地址窗内
  - 不允许把 DMA buffer 放到 `ISRAM`，因为 `test.pat` 指令镜像就在 `ISRAM` 执行
  - 如果 DMA buffer 越界到非 `DSRAM` 区域，runtime 会直接报错退出

## 场景骨架

默认顶层 action：

```text
scenario_soc_mixed_a
```

骨架结构：

```text
boot
-> uart_config
-> timer_config
-> mem_write_check_pair
-> random_window
-> uart_tx_rx_pair
-> random_window
-> mem_write_check_pair
-> done
```

随机窗口当前从以下动作中选择：

- `core_tx_rx_pair_a`
- `mem_write_check_pair_a`
- `timer_poll_a`
- `dma_memcpy_a`
- `timer_then_mem_pair_a`
- `mem_then_timer_pair_a`
- `dma_then_mem_pair_a`
- `mem_then_dma_pair_a`

## 目录内容

- `model/pss_top.pss`
  - `direct_c` 模式默认求解顶层
  - 显式实例化 `soc_ctrl / uart0 / timer0 / mem0 / dma0`
  - 在顶层完成 SoC 场景装配与跨资源组合动作
- `model/wj100_*_pkg.pss`
  - `direct_c` 模式默认使用的分包模型
  - 当前按 `lifecycle / uart / timer / mem / dma / directc_bridge` 拆分
  - 资源包定义独立可复用 `component`，bridge 包只做 direct-C realization
- `model/pss_top_legacy.pss`
  - `legacy_python` fallback 模式使用的旧 `SV import` 模型
- `model/init.psf`
  - `direct_c` 分包模型的 `Perspec` filelist 入口
- `runtime/pss_runtime.h`
- `runtime/pss_runtime.c`
  - `wujian100_open` 目标 SoC 的稳定动作映射层
  - 同时承载 legacy action-table flow 和 direct-C flow 的统一执行入口
- `scripts/generate_wj100_real_core_c.py`
  - 解析 `Perspec` 输出并生成调用 runtime API 的 testcase 主体
  - 仅用于 `legacy_python` fallback
- `scripts/run_real_core_vcs.sh`
  - 一键求解、转换、编译、仿真

## PSS Flow Mode

当前 real-core flow 支持两种模式：

### `direct_c`

默认模式。

流程如下：

```text
init.psf
  -> package-split PSS model
  -> Perspec target C generation
  -> generated C calls pss_soc_direct_action()
  -> pss_runtime.c dispatches to real register-level operations
  -> E902 executes the testcase
  -> UVM monitors/checkers passively validate behavior
```

这里：

- `PSS` 负责场景建模与 action 调度
- `pss_runtime.c` 负责把 action 映射为真实寄存器访问
- `UVM` 继续负责被动观测、检查和收尾

运行示例：

```bash
cd /root/Project_seu/wujian_100/wujian_soc_pss/pss_st
PSS_FLOW_MODE=direct_c TOP_ACTION=scenario_soc_smoke_a SEED=123 \
  bash ./scripts/run_real_core_vcs.sh
```

### `legacy_python`

回退模式。

流程如下：

```text
pss_top_legacy.pss
  -> Perspec generate
  -> generate_wj100_real_core_c.py
  -> generated bare-metal C
  -> E902 executes the testcase
  -> UVM passive checking
```

运行示例：

```bash
cd /root/Project_seu/wujian_100/wujian_soc_pss/pss_st
PSS_FLOW_MODE=legacy_python TOP_ACTION=scenario_soc_smoke_a SEED=123 \
  bash ./scripts/run_real_core_vcs.sh
```

## 运行

默认交叉工具链：

```text
/root/Project_seu/riscv_toolchain
```

`scripts/run_real_core_vcs.sh` 通过 `dv/uvm_st/build_sw.sh` 间接调用这套工具链；正常使用时不需要再额外传 `TOOL_PATH`。

```bash
cd /root/Project_seu/wujian_100/wujian_soc_pss/pss_st
SEED=random bash ./scripts/run_real_core_vcs.sh
```

固定短场景：

```bash
TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

如果必须临时切换到其他工具链，再显式覆盖：

```bash
TOOL_PATH=/abs/path/to/another/toolchain TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

默认输出目录在：

```text
./build
```

## 主要输出

- `build/perspec_generate_<time>.log`
  - `Perspec` 求解日志
- `build/test_sv_<time>/...`
  - `direct_c` 模式下的 `Perspec` 目标代码输出目录
- `build/generated_case_<time>/wj100_pss_soc_case.c`
  - `legacy_python` 模式下转换得到的 bare-metal C
- `build/trace_<time>/scenario_trace.json`
  - `legacy_python` 模式下的场景动作轨迹
- `build/vector_<time>/uart_expected.json`
  - `legacy_python` 模式下的 UART 预期统计
- `build/uvm_run_<time>/compile.log`
  - `VCS` 编译日志
- `build/uvm_run_<time>/sim.log`
  - SoC 仿真日志

## 当前限制

- 第一版主要覆盖 `UART + Timer + Memory + DMA(mem2mem)`
- `UART RX` 检查依赖 `USI0 -> USI1` loopback，不是独立外部串口字节注入
- 还没有完整 `behavioral coverage` 统计，只保留 `scenario_trace.json`
- `DMA` 已纳入 direct-C 模型，但当前只支持 runtime 预留的 `DSRAM` buffer window，不支持任意地址空间随机化
- 还没有把 `GPIO/PMU/RTC/WDT` 纳入 `PSS` 模型
- 默认文档和脚本都以 `/root/Project_seu/riscv_toolchain` 为主；旧的 `/root/Project_seu/tools/xuantie/...` 不再作为主路径
