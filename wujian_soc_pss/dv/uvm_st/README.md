# `wujian100_open` ST UVM 环境

## 目的

这个目录提供一个偏传统 `UVM` 组织形式的 `SoC/ST` 环境。当前主线不是让 `UVM` 代替 CPU 发总线激励，而是保留：

- `wujian100_open_top` DUT 例化
- 时钟/复位驱动
- `base_test` 回装 `test.pat` 到片上 `ISRAM`
- `derived test` 选择 case 所需 helper 和 checker
- `E902` 真实取指执行 bare-metal 程序
- `UVM monitor/checker/scoreboard` 在 SoC 外部独立检查关键行为

## 当前范围

- 验证风格：`ST`，即单测试最小 SoC 级 smoke 环境
- 总线观测点：`core_top` 对外主通道 `m2`，已支持 `read + write`
- 结束协议：沿用原仓库 `0x2000_7c50`
  - `0x2002` -> PASS
  - `0x1001` -> FAIL
- 软件装载：默认装载 `tests/minimal_pass/test.pat`
- 当前独立检查范围：
  - `UART`：基于 `TX_FIFO/RX_FIFO` 的字节流检查，加 line activity sanity
  - `Timer`：基于 `LOAD/CTRL/STAT/EOI` 的寄存器级状态机检查
  - `GPIO`：基于 `DDR/DATA/EXT_PORTA` 与 pad 观测的一致性检查
- 当前 `Memory log` 仍主要依赖软件自校验，不在 v1 外部 checker 范围内

## 目录结构

- `tb/`
  - `wj100_uvm_top.sv`：DUT 顶层、时钟复位、helper 连接、`run_test()`
- `env/`
  - `if/`：环境侧 interface
  - `agent/usi_uart/`：`USI UART` agent 和专用 interface
  - `wj100_env_pkg.sv`：transaction、bus monitor、UART/Timer/GPIO checker、coverage、env、env_cfg
- `test/`
  - `wj100_test_pkg.sv`：`base_test` 和各个派生 test
- `filelist/`
  - `dv.f`：本 UVM 环境文件列表
- `tests/minimal_pass/`
  - `test.pat`：不依赖交叉编译器的最小 PASS 程序
- `run_vcs.sh`
  - 编译并运行该 UVM 环境
- `build_sw.sh`
  - 按 README 假设的 `RISC-V` 工具链流程生成 `test.pat`

## 运行方式

在 `wujian_soc_pss` 根目录或 `uvm_st` 当前目录执行：

```bash
cd /root/Project_seu/wujian_100/wujian_soc_pss
./dv/uvm_st/run_vcs.sh
```

只编译不运行：

```bash
./dv/uvm_st/run_vcs.sh --compile-only
```

按 README 的原始方式，从 `C` testcase 构建并运行：

```bash
./dv/uvm_st/run_vcs.sh --sw-test /root/Project_seu/wujian_100/wujian100_open/case/timer/timer_test.c
```

运行 GPIO case：

```bash
./dv/uvm_st/run_vcs.sh --testname wj100_gpio_test --sw-test /root/Project_seu/wujian_100/wujian100_open/case/gpio/gpio_test.c
```

运行 USI UART case：

```bash
./dv/uvm_st/run_vcs.sh --testname wj100_usi_uart_test --sw-test /root/Project_seu/wujian_100/wujian100_open/case/usi_uart/usi_uart_test.c
```

运行 PSS 生成的 SoC case：

```bash
./dv/uvm_st/run_vcs.sh --testname wj100_pss_soc_test --sw-test /abs/path/to/wj100_pss_soc_case.c
```

指定其他 `test.pat`：

```bash
./dv/uvm_st/run_vcs.sh --test-pat /abs/path/to/test.pat
```

显式打开 `VCD` 波形：

```bash
./dv/uvm_st/run_vcs.sh --dump-vcd
```

指定波形文件名：

```bash
./dv/uvm_st/run_vcs.sh --dump-vcd --dumpfile /tmp/wj100_uvm.vcd
```

## 说明

- 这个环境默认依赖 `VCS` 自带 `UVM`，通过 `-ntb_opts uvm-1.2` 编译。
- 为了支持 `base_test` 中的 `uvm_hdl_deposit` 回装内存，`run_vcs.sh` 默认加了 `-debug_access+all`。
- 默认**不生成波形**。只有显式加 `--dump-vcd` 或仿真 plusarg `+DUMP_VCD` 才会写 `VCD`。
- v1 的 checker 是局部 reference/predictor，不是完整 SoC golden model：
  - `UART` 用 reference queue
  - `Timer` 用轻量状态机 predictor
  - `GPIO` 用 pad-state consistency check
- 软件构建流程按原仓库 README 约定组织：
  - 默认假设工具链位于 `/root/Project_seu/riscv_toolchain`
  - 使用 `riscv64-unknown-elf-*` 工具链生成 `elf/hex/test.pat`
- 这套 `/root/Project_seu/riscv_toolchain` 已经作为当前主用工具链验证通过；旧的 `/root/Project_seu/tools/xuantie/...` 不再作为默认路径
- `run_vcs.sh --sw-test` 会优先调用 `build_sw.sh`，再把生成的 `test.pat` 装入 `ISRAM`
- `usi_uart` 已经从简单 top helper 升级成受 `UVM` 管理的 agent；`gpio/pwm/i2c/spi` 暂时仍保留为 lightweight helper，其中 `gpio` 已补充独立 checker。
- `wj100_pss_soc_test` 预留给 `PSS -> bare-metal C -> SoC UVM` 这条系统级验证链。
- 原仓库常用 `case/*.v` companion 逻辑已经收敛到 `env` 或 `wj100_uvm_top.sv` 中，后续优先通过派生 test 打开对应环境组件。
- `run_vcs.sh` 仍保留同名 companion `.v` 自动探测和 `--tb-extra`，作为尚未内建 helper 的 case 兜底入口。
- 这版没有引入完整 `SoC active bus agent/virtual sequence`，因为当前 SoC 主要靠内核运行裸机程序驱动外设。当前更强调 `software-driven stimulus + UVM independent checking`。
- 如果后续你要把 `PSS` 接进来，这个环境可以直接作为外部检查层使用。
