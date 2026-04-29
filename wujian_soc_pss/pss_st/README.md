# WJ100 SoC PSS C ST Example

这个实验把 `PSS` 场景求解接到 `wujian100_open` 的真实 `E902` SoC 执行链上。

## 目标

第一版目标不是做完整 `PSS coverage` 平台，而是先把下面这条链跑通：

- `PSS` 建模 `UART + Timer + Memory` 跨资源场景
- `Perspec` 随机求解 SoC 场景
- 解析 `Perspec` 生成结果，生成调用 `runtime/pss_runtime.*` API 的 bare-metal C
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
- `timer_then_mem_pair_a`
- `mem_then_timer_pair_a`

## 目录内容

- `model/pss_top.pss`
  - `PSS` SoC 场景模型
- `model/init.psf`
  - 最小 `Perspec` 初始化文件
- `runtime/pss_runtime.h`
- `runtime/pss_runtime.c`
  - `wujian100_open` 目标 SoC 的稳定动作映射层
- `scripts/generate_wj100_real_core_c.py`
  - 解析 `Perspec` 输出并生成调用 runtime API 的 testcase 主体
- `scripts/run_real_core_vcs.sh`
  - 一键求解、转换、编译、仿真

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
- `build/generated_case_<time>/wj100_pss_soc_case.c`
  - 转换得到的 bare-metal C
- `build/trace_<time>/scenario_trace.json`
  - 场景动作轨迹
- `build/vector_<time>/uart_expected.json`
  - UART 预期统计
- `build/uvm_run_<time>/compile.log`
  - `VCS` 编译日志
- `build/uvm_run_<time>/sim.log`
  - SoC 仿真日志

## 当前限制

- 第一版只做 `UART + Timer + Memory`
- `UART RX` 检查依赖 `USI0 -> USI1` loopback，不是独立外部串口字节注入
- 还没有完整 `behavioral coverage` 统计，只保留 `scenario_trace.json`
- 还没有把 `DMA/GPIO/PMU/RTC/WDT` 纳入 `PSS` 模型
- 默认文档和脚本都以 `/root/Project_seu/riscv_toolchain` 为主；旧的 `/root/Project_seu/tools/xuantie/...` 不再作为主路径
